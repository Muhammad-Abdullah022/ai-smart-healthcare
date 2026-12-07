"""Registration, login, token refresh and logout."""
import jwt
from fastapi import APIRouter, Depends, status

from app.core.errors import ApiError
from app.core.rate_limit import limit_by_ip
from app.core.security import (
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    hash_token_id,
    verify_password,
)
from app.deps import get_current_user, get_repo
from app.models.user import ChangePasswordRequest, DoctorRegisterRequest, ForgotPasswordRequest, ResetPasswordRequest, LoginRequest, RefreshRequest, RegisterRequest, TokenResponse, UserOut
from app.repositories.user_repository import UserRepository

router = APIRouter(prefix="/auth", tags=["auth"])

# Used so a login for an unknown email takes about as long as a wrong password.
_DUMMY_HASH = hash_password("dummy-password-1")


def user_out(user: dict) -> UserOut:
    return UserOut(
        id=str(user["_id"]),
        email=user["email"],
        full_name=user["full_name"],
        roles=user["roles"],
        email_verified=user["email_verified"],
        must_change_password=bool(user.get("must_change_password")),
        family_member=bool(user.get("managed_by")),
    )


async def _issue_tokens(repo: UserRepository, user: dict) -> TokenResponse:
    access = create_access_token(str(user["_id"]), user["roles"])
    refresh, token_id, expires_at = create_refresh_token(str(user["_id"]))
    await repo.save_refresh_token(user["_id"], hash_token_id(token_id), expires_at)
    return TokenResponse(access_token=access, refresh_token=refresh)


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED,
             dependencies=[limit_by_ip("register", 5, 600)])
async def register(body: RegisterRequest, repo: UserRepository = Depends(get_repo)):
    user = await repo.create_user(body.email, hash_password(body.password), body.full_name)
    if user is None:
        raise ApiError(status.HTTP_409_CONFLICT, "email_taken", "An account with this email already exists.")
    await repo.audit(user["_id"], "user.register")
    return await _issue_tokens(repo, user)


@router.post("/login", response_model=TokenResponse, dependencies=[limit_by_ip("login", 10, 300)])
async def login(body: LoginRequest, repo: UserRepository = Depends(get_repo)):
    user = await repo.find_by_email(body.email)
    password_hash = user["password_hash"] if user else _DUMMY_HASH
    if not verify_password(body.password, password_hash) or user is None:
        await repo.audit(user["_id"] if user else None, "user.login_failed")
        # Same message for unknown email and wrong password (no account enumeration).
        raise ApiError(status.HTTP_401_UNAUTHORIZED, "invalid_credentials", "Email or password is incorrect.")
    if user.get("approval") == "pending":
        raise ApiError(status.HTTP_403_FORBIDDEN, "pending_approval",
                       "Your doctor account is waiting for the administrator's approval. "
                       "You can log in after it is approved.")
    if user.get("approval") == "rejected":
        reason = user.get("rejection_reason") or "Please contact the administrator."
        raise ApiError(status.HTTP_403_FORBIDDEN, "rejected", f"Your doctor account was not approved. {reason}")
    if user.get("disabled"):
        raise ApiError(status.HTTP_403_FORBIDDEN, "account_disabled",
                       "This account has been disabled. Please contact the administrator.")
    await repo.mark_login(user["_id"])
    await repo.audit(user["_id"], "user.login")
    return await _issue_tokens(repo, user)


@router.post("/refresh", response_model=TokenResponse)
async def refresh(body: RefreshRequest, repo: UserRepository = Depends(get_repo)):
    invalid = ApiError(status.HTTP_401_UNAUTHORIZED, "invalid_token", "Please log in again.")
    try:
        payload = decode_token(body.refresh_token, expected_type="refresh")
    except jwt.InvalidTokenError:
        raise invalid
    token_hash = hash_token_id(payload["jti"])
    stored = await repo.find_active_refresh_token(token_hash)
    user = await repo.find_by_id(payload["sub"])
    if stored is None or user is None or user.get("disabled"):
        raise invalid
    # Rotate: the old refresh token can only be used once.
    await repo.revoke_refresh_token(token_hash)
    return await _issue_tokens(repo, user)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(body: RefreshRequest, repo: UserRepository = Depends(get_repo)):
    try:
        payload = decode_token(body.refresh_token, expected_type="refresh")
        await repo.revoke_refresh_token(hash_token_id(payload["jti"]))
        user = await repo.find_by_id(payload["sub"])
        await repo.audit(user["_id"] if user else None, "user.logout")
    except jwt.InvalidTokenError:
        pass  # Logging out with a bad token is harmless.


@router.get("/me", response_model=UserOut)
async def me(user: dict = Depends(get_current_user)):
    return user_out(user)


@router.post("/change-password", status_code=status.HTTP_204_NO_CONTENT)
async def change_password(body: ChangePasswordRequest, user: dict = Depends(get_current_user),
                          repo: UserRepository = Depends(get_repo)):
    """Change the password (doctors must do this after the admin gives them a temporary one)."""
    if not verify_password(body.current_password, user["password_hash"]):
        raise ApiError(status.HTTP_403_FORBIDDEN, "wrong_password", "Your current password is not correct.")
    if body.new_password == body.current_password:
        raise ApiError(status.HTTP_422_UNPROCESSABLE_ENTITY, "same_password", "The new password must be different from the old one.")
    await repo.db.users.update_one({"_id": user["_id"]}, {"$set": {
        "password_hash": hash_password(body.new_password), "must_change_password": False}})
    await repo.audit(user["_id"], "user.change_password")


@router.post("/register-doctor", status_code=status.HTTP_202_ACCEPTED,
             dependencies=[limit_by_ip("register", 5, 600)])
async def register_doctor(body: DoctorRegisterRequest, repo: UserRepository = Depends(get_repo)):
    """A doctor signs up. The account stays 'pending' (cannot log in) until an admin approves it."""
    from app.routers.consultations import save_doctor_profile
    from app.routers.notifications import notify

    db = repo.db
    if await db.doctors.find_one({"pmdc_number": body.doctor.pmdc_number.strip(), "user_id": {"$exists": True}}):
        raise ApiError(status.HTTP_409_CONFLICT, "pmdc_taken", "A doctor with this PMDC number is already registered.")
    user = await repo.create_user(body.email, hash_password(body.password), body.full_name)
    if user is None:
        raise ApiError(status.HTTP_409_CONFLICT, "email_taken", "An account with this email already exists.")
    await db.users.update_one({"_id": user["_id"]}, {"$set": {"roles": ["doctor"], "approval": "pending"}})
    profile = body.doctor.model_copy(update={"available": False})
    await save_doctor_profile(db, user["_id"], profile)
    await db.doctors.update_one({"user_id": user["_id"]}, {"$set": {"approved": False}})
    await repo.audit(user["_id"], "doctor.register")
    async for admin in db.users.find({"roles": "admin"}, {"_id": 1}):
        await notify(db, admin["_id"], "doctor_signup", "New doctor waiting for approval",
                     f"{body.doctor.name} ({body.doctor.specialty}, {body.doctor.city}) — PMDC {body.doctor.pmdc_number}",
                     link="/admin")
    return {"pending": True,
            "message": "Thank you! Your doctor account was sent to the administrator. "
                       "You can log in after it is approved."}


# ---------------------------------------------------------------- password reset with an email code

RESET_MINUTES = 10
RESET_TRIES = 5
_RESET_SENT = ("If this email has an account, a 6-digit code has been sent to it. "
               "The code works for 10 minutes.")


def _code_hash(user_id, code: str) -> str:
    import hashlib

    return hashlib.sha256(f"{user_id}:{code}".encode()).hexdigest()


@router.post("/forgot-password", dependencies=[limit_by_ip("forgot_password", 5, 600)])
async def forgot_password(body: ForgotPasswordRequest, repo: UserRepository = Depends(get_repo)):
    """Send a 6-digit code to the email. The answer is the same whether or not the account exists."""
    import secrets
    from datetime import datetime, timedelta, timezone

    from app.core.config import get_settings
    from app.core.mailer import MailNotConfigured, send_mail

    settings = get_settings()
    email_ready = bool(settings.smtp_host and settings.smtp_user and settings.smtp_password)
    user = await repo.find_by_email(body.email)
    if user and not user.get("disabled") and not user.get("managed_by") and user.get("approval") != "pending":
        code = f"{secrets.randbelow(1_000_000):06d}"
        now = datetime.now(timezone.utc)
        await repo.db.password_resets.delete_many({"user_id": user["_id"]})
        await repo.db.password_resets.insert_one({"user_id": user["_id"], "code_hash": _code_hash(user["_id"], code),
                                                  "expires_at": now + timedelta(minutes=RESET_MINUTES),
                                                  "tries": 0, "created_at": now})
        text = (f"Your AI Smart Healthcare password reset code is: {code}\n\n"
                f"It works for {RESET_MINUTES} minutes. If you did not ask for this, ignore this email — "
                "your password stays the same.")
        try:
            await send_mail(settings, user["email"], "Your password reset code", text)
        except MailNotConfigured:
            # Development only: no email account set up in backend/.env -> show the code in the server window.
            print(f"[password reset] email is not set up. Code for {user['email']}: {code}")
        except Exception as exc:  # SMTP down: the user can ask again
            print(f"[password reset] could not send email: {exc!r}")
        await repo.audit(user["_id"], "user.password_reset_requested")
    return {"message": _RESET_SENT, "email_configured": email_ready}


@router.post("/reset-password", dependencies=[limit_by_ip("reset_password", 10, 600)])
async def reset_password(body: ResetPasswordRequest, repo: UserRepository = Depends(get_repo)):
    from datetime import datetime, timezone

    invalid = ApiError(status.HTTP_400_BAD_REQUEST, "invalid_code", "The code is wrong or has expired. Ask for a new code.")
    user = await repo.find_by_email(body.email)
    if user is None:
        raise invalid
    reset = await repo.db.password_resets.find_one({"user_id": user["_id"]})
    if reset is None:
        raise invalid
    expires = reset["expires_at"]
    if expires.tzinfo is None:
        expires = expires.replace(tzinfo=timezone.utc)
    if expires < datetime.now(timezone.utc) or reset.get("tries", 0) >= RESET_TRIES:
        await repo.db.password_resets.delete_one({"_id": reset["_id"]})
        raise invalid
    if reset["code_hash"] != _code_hash(user["_id"], body.code):
        await repo.db.password_resets.update_one({"_id": reset["_id"]}, {"$inc": {"tries": 1}})
        raise invalid
    await repo.db.users.update_one({"_id": user["_id"]}, {"$set": {
        "password_hash": hash_password(body.new_password), "must_change_password": False}})
    await repo.db.password_resets.delete_many({"user_id": user["_id"]})
    # Log out every device that used the old password.
    await repo.db.refresh_tokens.delete_many({"user_id": user["_id"]})
    await repo.audit(user["_id"], "user.password_reset")
    return {"message": "Password changed. Please log in with your new password."}
