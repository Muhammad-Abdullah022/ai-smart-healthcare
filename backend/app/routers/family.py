"""Family profiles: one person looks after the health of parents and children from one login.

Each family member is a separate account (so their medicines, reports, reminders and records stay
apart) that is "managed by" the main account. A member has no password and cannot log in on its own;
the main account switches to it ("Switch to Ammi") and back. Only the main account can add or remove
members, and switching is written to the audit log.
"""
import secrets
from datetime import date, datetime, timezone
from typing import Literal

from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, Field, ConfigDict

from app.core.errors import ApiError
from app.core.security import hash_password
from app.deps import get_current_user, get_db, get_repo
from app.health.record import age_of
from app.repositories.user_repository import UserRepository, to_object_id
from app.routers.auth import _issue_tokens

router = APIRouter(prefix="/family", tags=["family"])

Relation = Literal["mother", "father", "son", "daughter", "wife", "husband", "brother", "sister",
                   "grandmother", "grandfather", "other"]
MAX_MEMBERS = 10


class MemberIn(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    full_name: str = Field(min_length=2, max_length=80)
    relation: Relation
    date_of_birth: date | None = None
    gender: Literal["male", "female", "other", ""] = ""
    blood_group: Literal["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-", "Unknown"] = "Unknown"


def _owner_id(user: dict):
    return user.get("managed_by") or user["_id"]


async def _member_out(db, u: dict, me) -> dict:
    p = await db.profiles.find_one({"user_id": u["_id"]}) or {}
    return {"id": str(u["_id"]), "full_name": p.get("full_name") or u["full_name"],
            "relation": u.get("relation", "me" if not u.get("managed_by") else "other"),
            "age": age_of(p.get("date_of_birth")), "gender": p.get("gender") or "",
            "blood_group": p.get("blood_group", "Unknown"), "is_main": not u.get("managed_by"),
            "is_current": u["_id"] == me}


@router.get("")
async def family(user: dict = Depends(get_current_user), db=Depends(get_db)):
    owner = await db.users.find_one({"_id": _owner_id(user)})
    members = [owner] + [m async for m in db.users.find({"managed_by": owner["_id"], "disabled": {"$ne": True}})
                         .sort("created_at", 1)]
    return {"members": [await _member_out(db, m, user["_id"]) for m in members if m],
            "can_manage": not user.get("managed_by")}


@router.post("", status_code=status.HTTP_201_CREATED)
async def add_member(body: MemberIn, user: dict = Depends(get_current_user), db=Depends(get_db),
                     repo: UserRepository = Depends(get_repo)):
    if user.get("managed_by"):
        raise ApiError(status.HTTP_403_FORBIDDEN, "main_account_only", "Switch back to the main account to add family.")
    if "patient" not in user.get("roles", []):
        raise ApiError(status.HTTP_403_FORBIDDEN, "patients_only", "Family profiles are for patient accounts.")
    if await db.users.count_documents({"managed_by": user["_id"], "disabled": {"$ne": True}}) >= MAX_MEMBERS:
        raise ApiError(status.HTTP_409_CONFLICT, "too_many", f"You can add up to {MAX_MEMBERS} family members.")
    # A placeholder email that can never receive mail, and a random password nobody knows: no own login.
    email = f"family-{secrets.token_hex(6)}@family.example.com"
    member = await repo.create_user(email, hash_password(secrets.token_urlsafe(24)), body.full_name.strip())
    now = datetime.now(timezone.utc)
    await db.users.update_one({"_id": member["_id"]}, {"$set": {"managed_by": user["_id"], "relation": body.relation}})
    await db.profiles.update_one({"user_id": member["_id"]}, {"$set": {
        "full_name": body.full_name.strip(), "gender": body.gender, "blood_group": body.blood_group,
        "date_of_birth": body.date_of_birth.isoformat() if body.date_of_birth else None, "updated_at": now}})
    await db.audit_events.insert_one({"user_id": user["_id"], "action": "family.add",
                                      "details": {"member_id": str(member["_id"])}, "created_at": now})
    member = await db.users.find_one({"_id": member["_id"]})
    return await _member_out(db, member, user["_id"])


@router.post("/{member_id}/switch")
async def switch(member_id: str, user: dict = Depends(get_current_user), db=Depends(get_db),
                 repo: UserRepository = Depends(get_repo)):
    """New login tokens for another profile of the same family."""
    oid = to_object_id(member_id)
    target = await db.users.find_one({"_id": oid}) if oid else None
    owner = _owner_id(user)
    same_family = target is not None and (target["_id"] == owner or target.get("managed_by") == owner)
    if not same_family or target.get("disabled"):
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Family member not found.")
    await db.audit_events.insert_one({"user_id": owner, "action": "family.switch",
                                      "details": {"from": str(user["_id"]), "to": str(target["_id"])},
                                      "created_at": datetime.now(timezone.utc)})
    return await _issue_tokens(repo, target)


@router.delete("/{member_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_member(member_id: str, user: dict = Depends(get_current_user), db=Depends(get_db)):
    """Removes the member from the family list. Their health records are kept (not deleted)."""
    oid = to_object_id(member_id)
    target = await db.users.find_one({"_id": oid, "managed_by": user["_id"]}) if oid else None
    if target is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Family member not found.")
    await db.users.update_one({"_id": target["_id"]}, {"$set": {"disabled": True}})
    await db.audit_events.insert_one({"user_id": user["_id"], "action": "family.remove",
                                      "details": {"member_id": member_id}, "created_at": datetime.now(timezone.utc)})
