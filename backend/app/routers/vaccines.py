"""Child vaccination (Pakistan EPI schedule).

Parents add a child with the date of birth; the app lists every routine EPI vaccine with its due date,
the parent marks each one as given, and a reminder comes when a vaccine is due (see app/jobs.py).

Schedule: Federal EPI Pakistan routine schedule (birth, 6, 10, 14 weeks, 9 and 15 months). The app tells
parents to confirm dates with their EPI centre / Lady Health Worker; it never replaces their advice.
"""
import re
from datetime import date, datetime, timedelta, timezone
from typing import Literal

from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, Field, field_validator

from app.core.errors import ApiError
from app.deps import get_current_user, get_db
from app.repositories.user_repository import to_object_id

router = APIRouter(tags=["vaccines"])

SOURCE = "Federal EPI Pakistan routine immunization schedule. Vaccines are free at government EPI centres."
# (key, vaccine, protects against, age in days, age label)
SCHEDULE = [
    ("bcg", "BCG", "Tuberculosis (TB)", 0, "At birth"),
    ("opv0", "OPV-0 (polio drops)", "Polio", 0, "At birth"),
    ("hepb0", "Hepatitis B (birth dose)", "Hepatitis B", 0, "At birth"),
    ("penta1", "Pentavalent-1", "Diphtheria, whooping cough, tetanus, hepatitis B, Hib", 42, "6 weeks"),
    ("pcv1", "PCV-1 (pneumococcal)", "Pneumonia, meningitis", 42, "6 weeks"),
    ("opv1", "OPV-1 (polio drops)", "Polio", 42, "6 weeks"),
    ("rota1", "Rotavirus-1", "Severe diarrhoea", 42, "6 weeks"),
    ("penta2", "Pentavalent-2", "Diphtheria, whooping cough, tetanus, hepatitis B, Hib", 70, "10 weeks"),
    ("pcv2", "PCV-2 (pneumococcal)", "Pneumonia, meningitis", 70, "10 weeks"),
    ("opv2", "OPV-2 (polio drops)", "Polio", 70, "10 weeks"),
    ("rota2", "Rotavirus-2", "Severe diarrhoea", 70, "10 weeks"),
    ("penta3", "Pentavalent-3", "Diphtheria, whooping cough, tetanus, hepatitis B, Hib", 98, "14 weeks"),
    ("pcv3", "PCV-3 (pneumococcal)", "Pneumonia, meningitis", 98, "14 weeks"),
    ("opv3", "OPV-3 (polio drops)", "Polio", 98, "14 weeks"),
    ("ipv1", "IPV-1 (polio injection)", "Polio", 98, "14 weeks"),
    ("mr1", "MR-1 (measles-rubella)", "Measles, rubella", 274, "9 months"),
    ("tcv", "TCV (typhoid)", "Typhoid", 274, "9 months"),
    ("ipv2", "IPV-2 (polio injection)", "Polio", 274, "9 months"),
    ("mr2", "MR-2 (measles-rubella)", "Measles, rubella", 456, "15 months"),
]
KEYS = {s[0] for s in SCHEDULE}
GRACE_DAYS = 4  # a dose given up to 4 days before its due date still counts


class ChildIn(BaseModel):
    name: str = Field(min_length=1, max_length=60)
    date_of_birth: date
    gender: Literal["male", "female", "other", ""] = ""

    @field_validator("name")
    @classmethod
    def clean_name(cls, v: str) -> str:
        v = " ".join(v.split())
        if not v:
            raise ValueError("Please enter the child's name.")
        return v

    @field_validator("date_of_birth")
    @classmethod
    def not_future(cls, v: date) -> date:
        # +1 day: the phone may already be on "tomorrow" (Pakistan is UTC+5) while the server is on UTC.
        if v > date.today() + timedelta(days=1):
            raise ValueError("Date of birth cannot be in the future.")
        if v < date.today() - timedelta(days=365 * 18):
            raise ValueError("This schedule is for children.")
        return v


class GivenIn(BaseModel):
    given_on: date | None = None


def doses_for(child: dict, today: date | None = None) -> list[dict]:
    today = today or date.today()
    dob = child["date_of_birth"]
    dob = date.fromisoformat(dob) if isinstance(dob, str) else dob
    given = child.get("given") or {}
    out = []
    for key, name, protects, days, age in SCHEDULE:
        due = dob + timedelta(days=days)
        g = given.get(key)
        if g:
            state = "given"
        elif due < today - timedelta(days=7):
            state = "overdue"
        elif due <= today + timedelta(days=7):
            state = "due"
        else:
            state = "upcoming"
        out.append({"key": key, "vaccine": name, "protects_against": protects, "age": age,
                    "due_date": due.isoformat(), "status": state, "given_on": g})
    return out


def _child_out(c: dict) -> dict:
    doses = doses_for(c)
    nxt = next((d for d in doses if d["status"] != "given"), None)
    return {"id": str(c["_id"]), "name": c["name"], "gender": c.get("gender", ""),
            "date_of_birth": c["date_of_birth"], "doses": doses,
            "given": sum(d["status"] == "given" for d in doses), "total": len(doses),
            "overdue": sum(d["status"] == "overdue" for d in doses), "next": nxt, "source": SOURCE}


def _owner_id(user: dict):
    """Children belong to the family's main account, so they show on every family profile."""
    return user.get("managed_by") or user["_id"]


def _mine(user: dict) -> dict:
    ids = list({_owner_id(user), user["_id"]})
    return {"user_id": {"$in": ids}}


async def _child(db, user, cid: str) -> dict:
    oid = to_object_id(cid)
    c = await db.children.find_one({"_id": oid, **_mine(user)}) if oid else None
    if c is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Child not found.")
    return c


@router.get("/vaccines/schedule")
async def schedule(user: dict = Depends(get_current_user)):
    return {"source": SOURCE, "schedule": [
        {"key": k, "vaccine": n, "protects_against": p, "age_days": d, "age": a} for k, n, p, d, a in SCHEDULE]}


@router.get("/children")
async def list_children(user: dict = Depends(get_current_user), db=Depends(get_db)):
    return [_child_out(c) async for c in db.children.find(_mine(user)).sort([("date_of_birth", -1), ("_id", 1)])]


@router.post("/children", status_code=status.HTTP_201_CREATED)
async def add_child(body: ChildIn, user: dict = Depends(get_current_user), db=Depends(get_db)):
    if await db.children.count_documents(_mine(user)) >= 12:
        raise ApiError(status.HTTP_409_CONFLICT, "too_many", "You can add up to 12 children.")
    dob = body.date_of_birth.isoformat()
    same = await db.children.find_one({**_mine(user), "date_of_birth": dob,
                                       "name": {"$regex": f"^{re.escape(body.name)}$", "$options": "i"}})
    if same is not None:  # e.g. the "Add" button was tapped twice
        raise ApiError(status.HTTP_409_CONFLICT, "already_added", f"{same['name']} is already added.")
    c = {"user_id": _owner_id(user), "name": body.name, "gender": body.gender,
         "date_of_birth": dob, "given": {}, "created_at": datetime.now(timezone.utc)}
    c["_id"] = (await db.children.insert_one(c)).inserted_id
    return _child_out(c)


@router.delete("/children/{cid}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_child(cid: str, user: dict = Depends(get_current_user), db=Depends(get_db)):
    c = await _child(db, user, cid)
    await db.children.delete_one({"_id": c["_id"]})


@router.post("/children/{cid}/vaccines/{key}")
async def mark_given(cid: str, key: str, body: GivenIn, user: dict = Depends(get_current_user), db=Depends(get_db)):
    if key not in KEYS:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Unknown vaccine.")
    c = await _child(db, user, cid)
    on = body.given_on or date.today()
    if on > date.today() + timedelta(days=1):  # +1 day: phone time zone ahead of the server's
        raise ApiError(status.HTTP_422_UNPROCESSABLE_ENTITY, "future_date", "The date cannot be in the future.")
    dob = c["date_of_birth"]
    dob = date.fromisoformat(dob) if isinstance(dob, str) else dob
    if on < dob:
        raise ApiError(status.HTTP_422_UNPROCESSABLE_ENTITY, "before_birth", "The date cannot be before the date of birth.")
    # A dose counts only from its due date (with the usual 4-day grace): earlier is not valid.
    name, days, age = next((n, d, a) for k, n, _, d, a in SCHEDULE if k == key)
    earliest = dob + timedelta(days=days - GRACE_DAYS)
    if on < earliest:
        raise ApiError(status.HTTP_422_UNPROCESSABLE_ENTITY, "too_early",
                       f"{name} is given at {age.lower()} (from {(dob + timedelta(days=days)).isoformat()}). "
                       f"It cannot be marked as given on {on.isoformat()}.")
    await db.children.update_one({"_id": c["_id"]}, {"$set": {f"given.{key}": on.isoformat()}})
    c.setdefault("given", {})[key] = on.isoformat()
    return _child_out(c)


@router.delete("/children/{cid}/vaccines/{key}")
async def unmark_given(cid: str, key: str, user: dict = Depends(get_current_user), db=Depends(get_db)):
    if key not in KEYS:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Unknown vaccine.")
    c = await _child(db, user, cid)
    await db.children.update_one({"_id": c["_id"]}, {"$unset": {f"given.{key}": ""}})
    (c.get("given") or {}).pop(key, None)
    return _child_out(c)
