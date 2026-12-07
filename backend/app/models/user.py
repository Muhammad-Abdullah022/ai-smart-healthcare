"""Request and response shapes for users, auth and profiles."""
import re
from datetime import date
from typing import Literal

from pydantic import BaseModel, EmailStr, Field, field_validator

from app.models.doctor import DoctorJoin

def clean_phone(value: str | None) -> str | None:
    """Phone numbers: digits with optional + - ( ) and spaces, 7-15 digits."""
    if value is None or not value.strip():
        return None if value is None else ""
    value = value.strip()
    if not re.fullmatch(r"[+\d][\d\s\-()]*", value) or not 7 <= len(re.sub(r"\D", "", value)) <= 15:
        raise ValueError("Enter a valid phone number, e.g. 0300-1234567")
    return value


def clean_person_name(value: str | None) -> str | None:
    if value is None:
        return None
    value = " ".join(value.split())
    if len(value) < 2:
        raise ValueError("Name must have at least 2 letters")
    return value


def check_birth_date(value: date | None) -> date | None:
    if value is not None:
        if value > date.today():
            raise ValueError("This date can't be in the future.")
        if value.year < date.today().year - 120:
            raise ValueError("Please check the year.")
    return value


def clean_list(values: list[str] | None) -> list[str] | None:
    """Trim, drop blanks and case-insensitive duplicates: ["Dust", "dust", " "] -> ["Dust"]."""
    if values is None:
        return None
    out, seen = [], set()
    for v in values:
        v = " ".join(str(v).split())[:80]
        if v and v.lower() not in seen:
            seen.add(v.lower())
            out.append(v)
    return out


BloodGroup = Literal["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-", "Unknown"]


class RegisterRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=80)
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    accepted_terms: bool

    @field_validator("password")
    @classmethod
    def strong_password(cls, value: str) -> str:
        if not re.search(r"[A-Za-z]", value) or not re.search(r"\d", value):
            raise ValueError("Password must contain at least one letter and one number")
        return value

    @field_validator("accepted_terms")
    @classmethod
    def must_accept(cls, value: bool) -> bool:
        if not value:
            raise ValueError("You must accept the terms and privacy policy")
        return value

    @field_validator("full_name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        return clean_person_name(value)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class UserOut(BaseModel):
    id: str
    email: EmailStr
    full_name: str
    roles: list[str]
    email_verified: bool
    must_change_password: bool = False
    family_member: bool = False  # a family profile managed by another account


class EmergencyContact(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    phone: str = Field(min_length=5, max_length=20)
    relation: str = Field(default="", max_length=40)

    @field_validator("name")
    @classmethod
    def _name(cls, value: str) -> str:
        return clean_person_name(value)

    @field_validator("phone")
    @classmethod
    def _phone(cls, value: str) -> str:
        return clean_phone(value)


class NotificationPrefs(BaseModel):
    medicine_reminders: bool = True
    appointments: bool = True
    health_tips: bool = False


class ProfileUpdate(BaseModel):
    """All fields are optional so the app can update one field at a time."""
    full_name: str | None = Field(default=None, min_length=2, max_length=80)
    date_of_birth: date | None = None
    gender: Literal["male", "female", "other", "prefer_not_to_say"] | None = None
    phone: str | None = Field(default=None, max_length=20)
    blood_group: BloodGroup | None = None
    allergies: list[str] | None = Field(default=None, max_length=50)
    conditions: list[str] | None = Field(default=None, max_length=50)
    emergency_contacts: list[EmergencyContact] | None = Field(default=None, max_length=5)
    language: Literal["en", "ur", "roman_ur"] | None = None
    city: str | None = Field(default=None, max_length=60)
    notification_prefs: NotificationPrefs | None = None

    _name = field_validator("full_name")(classmethod(lambda cls, v: clean_person_name(v)))
    _dob = field_validator("date_of_birth")(classmethod(lambda cls, v: check_birth_date(v)))
    _phone = field_validator("phone")(classmethod(lambda cls, v: clean_phone(v)))
    _lists = field_validator("allergies", "conditions")(classmethod(lambda cls, v: clean_list(v)))


class ProfileOut(BaseModel):
    user_id: str
    full_name: str
    email: EmailStr
    date_of_birth: date | None = None
    gender: str | None = None
    phone: str | None = None
    blood_group: str = "Unknown"
    allergies: list[str] = []
    conditions: list[str] = []
    emergency_contacts: list[EmergencyContact] = []
    language: str = "en"
    city: str | None = None
    notification_prefs: NotificationPrefs = NotificationPrefs()


class ChangePasswordRequest(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def strong_password(cls, value: str) -> str:
        if not re.search(r"[A-Za-z]", value) or not re.search(r"\d", value):
            raise ValueError("Password must contain at least one letter and one number")
        return value


class DoctorRegisterRequest(RegisterRequest):
    """Doctor sign-up: login details + doctor profile. Needs admin approval before login."""
    doctor: DoctorJoin


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^\d{6}$")
    new_password: str = Field(min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def strong_password(cls, value: str) -> str:
        if not re.search(r"[A-Za-z]", value) or not re.search(r"\d", value):
            raise ValueError("Password must contain at least one letter and one number")
        return value
