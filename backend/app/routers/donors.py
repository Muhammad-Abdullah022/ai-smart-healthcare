"""Blood donor finder.

* Donors opt in (blood group, city, phone, last donation). They can switch it off any time.
* Anyone can search donors whose blood suits a patient (by blood group compatibility and city).
  The search never shows a donor's phone number.
* A blood request is sent to matching donors as an in-app notification. Only when a donor taps
  "I can donate" is their name and phone shared with the person who asked (the donor agrees to it).
"""
from datetime import date, datetime, timedelta, timezone
from typing import Literal

from fastapi import APIRouter, Depends, Query, status
from pydantic import BaseModel, Field, field_validator, ConfigDict

from app.core.errors import ApiError
from app.core.rate_limit import limit_by_user
from app.deps import get_current_user, get_db
from app.pharmacy import key
from app.repositories.user_repository import to_object_id
from app.routers.notifications import notify

router = APIRouter(tags=["blood donors"])

Group = Literal["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"]
# Who can give red cells to whom: patient group -> donor groups that are safe.
CAN_RECEIVE_FROM = {
    "O-": ["O-"], "O+": ["O+", "O-"], "A-": ["A-", "O-"], "A+": ["A+", "A-", "O+", "O-"],
    "B-": ["B-", "O-"], "B+": ["B+", "B-", "O+", "O-"], "AB-": ["AB-", "A-", "B-", "O-"],
    "AB+": ["AB+", "AB-", "A+", "A-", "B+", "B-", "O+", "O-"],
}
GAP_DAYS = 90  # whole blood: about 3 months between donations
_PHONE = r"^[0-9+\-\s]{10,16}$"


class DonorIn(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    available: bool = True
    blood_group: Group
    city: str = Field(min_length=2, max_length=60)
    phone: str = Field(pattern=_PHONE)
    last_donated: date | None = None

    @field_validator("last_donated")
    @classmethod
    def not_future(cls, v):
        if v and v > date.today():
            raise ValueError("The date cannot be in the future.")
        return v


class BloodRequestIn(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    blood_group: Group
    city: str = Field(min_length=2, max_length=60)
    hospital: str = Field(min_length=2, max_length=120)
    units: int = Field(default=1, ge=1, le=10)
    needed_by: str = Field(default="", max_length=40, description='e.g. "today 6 pm"')
    contact_phone: str = Field(pattern=_PHONE)
    note: str = Field(default="", max_length=300)


class RespondIn(BaseModel):
    accept: bool


def _eligible(d: dict) -> bool:
    last = d.get("last_donated")
    if not last:
        return True
    last = date.fromisoformat(last) if isinstance(last, str) else last
    return (date.today() - last).days >= GAP_DAYS


def _first_name(name: str) -> str:
    parts = (name or "Donor").split()
    return parts[0] + (f" {parts[1][0]}." if len(parts) > 1 else "")


def _donor_out(d: dict, mine: bool = False) -> dict:
    out = {"id": str(d["_id"]), "name": _first_name(d.get("name", "")), "blood_group": d["blood_group"],
           "city": d["city"], "available": d.get("available", True), "eligible": _eligible(d),
           "last_donated": d.get("last_donated")}
    if mine:
        out.update(phone=d.get("phone", ""), full_name=d.get("name", ""))
    return out


@router.get("/donors/me")
async def my_donor(user: dict = Depends(get_current_user), db=Depends(get_db)):
    d = await db.blood_donors.find_one({"user_id": user["_id"]})
    return _donor_out(d, mine=True) if d else None


@router.put("/donors/me")
async def save_donor(body: DonorIn, user: dict = Depends(get_current_user), db=Depends(get_db)):
    profile = await db.profiles.find_one({"user_id": user["_id"]}) or {}
    doc = {"user_id": user["_id"], "name": profile.get("full_name") or user.get("full_name", ""),
           "blood_group": body.blood_group, "city": body.city.strip(), "city_key": key(body.city),
           "phone": body.phone.strip(), "available": body.available,
           "last_donated": body.last_donated.isoformat() if body.last_donated else None,
           "updated_at": datetime.now(timezone.utc)}
    await db.blood_donors.update_one({"user_id": user["_id"]}, {"$set": doc}, upsert=True)
    return _donor_out(await db.blood_donors.find_one({"user_id": user["_id"]}), mine=True)


@router.delete("/donors/me", status_code=status.HTTP_204_NO_CONTENT)
async def leave_donors(user: dict = Depends(get_current_user), db=Depends(get_db)):
    await db.blood_donors.delete_one({"user_id": user["_id"]})


@router.get("/donors/search")
async def search(blood_group: Group, city: str = Query(min_length=2, max_length=60),
                 user: dict = Depends(get_current_user), db=Depends(get_db)):
    groups = CAN_RECEIVE_FROM[blood_group]
    flt = {"blood_group": {"$in": groups}, "city_key": key(city), "available": True, "user_id": {"$ne": user["_id"]}}
    donors = [d async for d in db.blood_donors.find(flt).limit(200)]
    donors.sort(key=lambda d: (not _eligible(d), d["blood_group"] != blood_group, d.get("name", "")))
    return {"blood_group": blood_group, "city": city, "compatible_groups": groups,
            "donors": [_donor_out(d) for d in donors],
            "note": "Phone numbers are shared only when a donor accepts your request."}


@router.post("/blood-requests", status_code=status.HTTP_201_CREATED,
             dependencies=[limit_by_user("blood_request", 5, 24 * 3600)])
async def create_request(body: BloodRequestIn, user: dict = Depends(get_current_user), db=Depends(get_db)):
    groups = CAN_RECEIVE_FROM[body.blood_group]
    flt = {"blood_group": {"$in": groups}, "city_key": key(body.city), "available": True, "user_id": {"$ne": user["_id"]}}
    donors = [d async for d in db.blood_donors.find(flt).limit(200) if _eligible(d)][:40]
    profile = await db.profiles.find_one({"user_id": user["_id"]}) or {}
    now = datetime.now(timezone.utc)
    req = {"user_id": user["_id"], "requester_name": profile.get("full_name") or user.get("full_name", ""),
           **body.model_dump(), "city_key": key(body.city), "sent_to": [d["user_id"] for d in donors],
           "responses": [], "status": "open", "created_at": now}
    req["_id"] = (await db.blood_requests.insert_one(req)).inserted_id
    for d in donors:
        await notify(db, d["user_id"], "blood_request", f"Blood needed: {body.blood_group} in {body.city}",
                     f"{body.units} unit(s) at {body.hospital}{' · ' + body.needed_by if body.needed_by else ''}. "
                     "Open to say if you can donate.", f"/blood/request/{req['_id']}")
    return {"id": str(req["_id"]), "sent_to": len(donors)}


def _req_out(r: dict, viewer) -> dict:
    mine = r["user_id"] == viewer
    out = {"id": str(r["_id"]), "mine": mine, "blood_group": r["blood_group"], "city": r["city"],
           "hospital": r["hospital"], "units": r["units"], "needed_by": r.get("needed_by", ""),
           "note": r.get("note", ""), "status": r["status"], "requester_name": r.get("requester_name", ""),
           "contact_phone": r["contact_phone"], "created_at": r["created_at"], "sent_to": len(r.get("sent_to", []))}
    if mine:
        out["responses"] = [x for x in r.get("responses", []) if x.get("accept")]
    else:
        me = next((x for x in r.get("responses", []) if x["user_id"] == str(viewer)), None)
        out["my_answer"] = None if me is None else me["accept"]
    return out


@router.get("/blood-requests")
async def list_requests(user: dict = Depends(get_current_user), db=Depends(get_db)):
    since = datetime.now(timezone.utc) - timedelta(days=30)
    flt = {"$or": [{"user_id": user["_id"]}, {"sent_to": user["_id"]}], "created_at": {"$gte": since}}
    return [_req_out(r, user["_id"]) async for r in db.blood_requests.find(flt).sort("created_at", -1).limit(50)]


@router.post("/blood-requests/{rid}/respond")
async def respond(rid: str, body: RespondIn, user: dict = Depends(get_current_user), db=Depends(get_db)):
    oid = to_object_id(rid)
    r = await db.blood_requests.find_one({"_id": oid, "sent_to": user["_id"]}) if oid else None
    if r is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Request not found.")
    if r["status"] != "open":
        raise ApiError(status.HTTP_409_CONFLICT, "closed", "This request is already closed.")
    donor = await db.blood_donors.find_one({"user_id": user["_id"]}) or {}
    answer = {"user_id": str(user["_id"]), "accept": body.accept, "at": datetime.now(timezone.utc),
              "name": donor.get("name", ""), "phone": donor.get("phone", "") if body.accept else "",
              "blood_group": donor.get("blood_group", "")}
    await db.blood_requests.update_one({"_id": r["_id"]}, {"$pull": {"responses": {"user_id": str(user["_id"])}}})
    await db.blood_requests.update_one({"_id": r["_id"]}, {"$push": {"responses": answer}})
    if body.accept:
        await notify(db, r["user_id"], "blood_request", "A donor can help",
                     f"{donor.get('name', 'A donor')} ({donor.get('blood_group', '')}) can donate. "
                     f"Call {donor.get('phone', '')}.", f"/blood/request/{r['_id']}")
    r = await db.blood_requests.find_one({"_id": r["_id"]})
    return _req_out(r, user["_id"])


@router.post("/blood-requests/{rid}/close")
async def close_request(rid: str, user: dict = Depends(get_current_user), db=Depends(get_db)):
    oid = to_object_id(rid)
    r = await db.blood_requests.find_one({"_id": oid, "user_id": user["_id"]}) if oid else None
    if r is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Request not found.")
    await db.blood_requests.update_one({"_id": r["_id"]}, {"$set": {"status": "closed"}})
    r["status"] = "closed"
    return _req_out(r, user["_id"])
