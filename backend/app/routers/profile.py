"""The logged-in user's own profile. A user can only ever read or edit their own."""
from fastapi import APIRouter, Depends

from app.deps import get_current_user, get_repo
from app.models.user import ProfileOut, ProfileUpdate
from app.repositories.user_repository import UserRepository
from app.geo import resolve_city

router = APIRouter(prefix="/profile", tags=["profile"])

_EMPTY = {"allergies": [], "conditions": [], "emergency_contacts": [], "blood_group": "Unknown", "language": "en"}


def _profile_out(user: dict, profile: dict | None) -> ProfileOut:
    profile = profile or {}
    return ProfileOut(
        user_id=str(user["_id"]),
        full_name=user["full_name"],
        email=user["email"],
        date_of_birth=profile.get("date_of_birth"),
        gender=profile.get("gender"),
        phone=profile.get("phone"),
        blood_group=profile.get("blood_group") or "Unknown",
        allergies=profile.get("allergies") or [],
        conditions=profile.get("conditions") or [],
        emergency_contacts=profile.get("emergency_contacts") or [],
        language=profile.get("language") or "en",
        city=profile.get("city"),
        notification_prefs=profile.get("notification_prefs") or {},
    )


@router.get("", response_model=ProfileOut)
async def get_profile(user: dict = Depends(get_current_user), repo: UserRepository = Depends(get_repo)):
    return _profile_out(user, await repo.get_profile(user["_id"]))


@router.patch("", response_model=ProfileOut)
async def update_profile(
    body: ProfileUpdate,
    user: dict = Depends(get_current_user),
    repo: UserRepository = Depends(get_repo),
):
    changes = body.model_dump(exclude_unset=True, mode="json")  # dates become "YYYY-MM-DD"
    # A null sent for a list/choice field means "clear it" - store the empty value,
    # never None (other features loop over these lists).
    for key, empty in _EMPTY.items():
        if key in changes and changes[key] is None:
            changes[key] = empty
    if "notification_prefs" in changes and changes["notification_prefs"] is None:
        changes.pop("notification_prefs")
    if changes.get("city"):
        changes["city"] = resolve_city(changes["city"])  # "lhr", "Lahore, Pakistan" -> "Lahore"
    full_name = changes.pop("full_name", None)
    if full_name:
        await repo.update_name(user["_id"], full_name.strip())
        user["full_name"] = full_name.strip()
    if changes:
        await repo.update_profile(user["_id"], changes)
    await repo.audit(user["_id"], "profile.update", {"fields": sorted(body.model_fields_set)})
    return _profile_out(user, await repo.get_profile(user["_id"]))


@router.get("/activity")
async def my_activity(user: dict = Depends(get_current_user), repo: UserRepository = Depends(get_repo)):
    """Feature 49: the user's own audit trail (what happened in their account, and when)."""
    cursor = repo.db.audit_events.find({"user_id": user["_id"]}).sort("created_at", -1).limit(100)
    return [{"action": d["action"], "details": d.get("details", {}), "created_at": d["created_at"]}
            async for d in cursor]
