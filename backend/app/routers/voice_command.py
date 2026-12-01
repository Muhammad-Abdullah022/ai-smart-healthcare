"""Voice commands: the user speaks (Urdu / Roman Urdu / English) and the app answers from their own data.

Examples: "meri dawai kab hai?", "آج کی دوائیں", "mera BP kitna tha", "bache ka agla teeka",
"dawaiyan kholo" (opens the screen), "emergency". Simple keyword rules — fast and predictable; anything
else is passed on to the normal AI health assistant by the app.
"""
import re
from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from app.deps import get_current_user, get_db
from app.routers.medicines import todays_doses
from app.routers.vaccines import _mine as _mine_children, doses_for

router = APIRouter(prefix="/assistant", tags=["assistant"])

Lang = Literal["en", "ur", "roman_ur"]


class VoiceCommandIn(BaseModel):
    text: str = Field(min_length=1, max_length=300)
    language: Lang = "ur"
    tz_offset_minutes: int = Field(default=300, ge=-720, le=840)


def _has(t: str, *words: str) -> bool:
    return any(re.search(rf"(?<![\w]){re.escape(w)}", t) for w in words)


MED = ("dawai", "dawa", "dawaai", "dwai", "medicine", "medicines", "tablet", "goli", "golian", "دوا", "دوائی", "گولی",
       "دوائیں", "دواؤں")
WHEN = ("kab", "next", "agli", "agla", "time", "waqt", "کب", "اگلی", "اگلا", "وقت")
TODAY = ("aaj", "today", "آج")
BP = ("bp", "blood pressure", "pressure", "بلڈ پریشر", "پریشر", "بی پی")
SUGAR = ("sugar", "glucose", "شوگر", "شکر")
VACCINE = ("teeka", "tika", "vaccine", "vaccination", "ٹیکہ", "ٹیکا", "ویکسین")
DOCTOR = ("doctor", "appointment", "consultation", "ڈاکٹر", "اپائنٹمنٹ")
OPEN = ("kholo", "khol", "open", "dikhao", "show", "le chalo", "کھولو", "کھولیں", "دکھاؤ", "دکھائیں")
EMERGENCY = ("emergency", "1122", "sos", "bachao", "ایمرجنسی", "بچاؤ")
SCREENS = [
    (("report", "reports", "رپورٹ"), "/feature/6", "Reports"),
    (("lab", "labs", "test", "لیب", "ٹیسٹ"), "/feature/9", "Labs"),
    (("price", "qeemat", "keemat", "قیمت"), "/feature/29", "Medicine prices"),
    (("pharmacy", "medical store", "فارمیسی"), "/feature/28", "Pharmacies"),
    (("blood", "khoon", "donor", "خون"), "/blood", "Blood donors"),
    (("family", "ghar", "فیملی", "خاندان"), "/family", "Family"),
    (("teeka", "vaccine", "ٹیکہ", "ویکسین"), "/vaccines", "Vaccines"),
    (("mood", "mizaj", "موڈ"), "/feature/24", "Mood"),
    (("doctor", "ڈاکٹر"), "/consultations", "Consultations"),
    (("setting", "settings", "سیٹنگ"), "/settings", "Settings"),
    (MED, "/feature/33", "Medicines"),
]


def _say(lang: str, en: str, ur: str, roman: str) -> str:
    return {"en": en, "ur": ur, "roman_ur": roman}[lang]


def _clock(t: str, lang: str) -> str:
    h, m = (int(x) for x in t.split(":"))
    h12 = h % 12 or 12
    if lang == "en":
        return f"{h12}:{m:02d} {'AM' if h < 12 else 'PM'}"
    part = ("subah" if 4 <= h < 12 else "dopahar" if h < 16 else "shaam" if h < 19 else "raat") if lang == "roman_ur" \
        else ("صبح" if 4 <= h < 12 else "دوپہر" if h < 16 else "شام" if h < 19 else "رات")
    return f"{part} {h12}:{m:02d}" if m else f"{part} {h12} بجے" if lang == "ur" else f"{part} {h12} baje"


@router.post("/voice-command")
async def voice_command(body: VoiceCommandIn, user: dict = Depends(get_current_user), db=Depends(get_db)):
    t = " " + body.text.lower().strip() + " "
    lang = body.language

    if _has(t, *EMERGENCY):
        return {"intent": "emergency", "route": "/feature/12", "reply": _say(
            lang, "Opening emergency help. If it is serious, call 1122 now.",
            "ایمرجنسی مدد کھول رہا ہوں۔ اگر حالت سنگین ہے تو ابھی 1122 پر کال کریں۔",
            "Emergency madad khol raha hoon. Agar halat sangeen hai to abhi 1122 par call karein.")}

    if _has(t, *OPEN):
        for words, route, name in SCREENS:
            if _has(t, *words):
                return {"intent": "open", "route": route, "reply": _say(
                    lang, f"Opening {name}.", f"{name} کھول رہا ہوں۔", f"{name} khol raha hoon.")}

    if _has(t, *MED):
        doses = await todays_doses(tz_offset_minutes=body.tz_offset_minutes, user=user, db=db)
        if not doses:
            return {"intent": "medicines", "route": "/feature/33", "reply": _say(
                lang, "You have no medicine scheduled today.", "آج آپ کی کوئی دوا شیڈول نہیں۔",
                "Aaj aap ki koi dawai schedule nahi.")}
        pending = [d for d in doses if d.status in ("due", "upcoming", "missed")]
        if _has(t, *TODAY) and not _has(t, *WHEN[:4]):
            names = ", ".join(f"{d.name} {_clock(d.time, lang)}" for d in doses)
            taken = sum(d.status == "taken" for d in doses)
            return {"intent": "today_medicines", "route": "/feature/33", "reply": _say(
                lang, f"Today: {names}. You have taken {taken} of {len(doses)}.",
                f"آج کی دوائیں: {names}۔ آپ {len(doses)} میں سے {taken} لے چکے ہیں۔",
                f"Aaj ki dawaiyan: {names}. Aap {len(doses)} mein se {taken} le chuke hain.")}
        due = next((d for d in pending if d.status == "due"), None)
        missed = [d for d in pending if d.status == "missed"]
        nxt = due or next((d for d in pending if d.status == "upcoming"), None)
        if nxt is None:
            extra = (_say(lang, f" You missed {len(missed)} dose(s) today.", f" آج آپ کی {len(missed)} خوراک رہ گئی۔",
                          f" Aaj aap ki {len(missed)} khurak reh gayi.") if missed else "")
            return {"intent": "next_medicine", "route": "/feature/33", "reply": _say(
                lang, "No more medicine today." + extra, "آج اور کوئی دوا نہیں۔" + extra,
                "Aaj aur koi dawai nahi." + extra)}
        what = f"{nxt.name} {nxt.strength}".strip()
        if nxt.status == "due":
            return {"intent": "next_medicine", "route": "/feature/33", "reply": _say(
                lang, f"It is time for {what} now ({_clock(nxt.time, lang)}).",
                f"ابھی {what} کا وقت ہے ({_clock(nxt.time, lang)})۔",
                f"Abhi {what} ka waqt hai ({_clock(nxt.time, lang)}).")}
        return {"intent": "next_medicine", "route": "/feature/33", "reply": _say(
            lang, f"Your next medicine is {what} at {_clock(nxt.time, lang)}.",
            f"آپ کی اگلی دوا {what} ہے، {_clock(nxt.time, lang)}۔",
            f"Aap ki agli dawai {what} hai, {_clock(nxt.time, lang)}.")}

    if _has(t, *BP) or _has(t, *SUGAR):
        kinds = ["bp"] if _has(t, *BP) else ["sugar_fasting", "sugar_random"]
        v = await db.vitals.find_one({"user_id": user["_id"], "kind": {"$in": kinds}}, sort=[("at", -1)])
        label = _say(lang, "blood pressure" if kinds == ["bp"] else "sugar",
                     "بلڈ پریشر" if kinds == ["bp"] else "شوگر", "BP" if kinds == ["bp"] else "sugar")
        if not v:
            return {"intent": "reading", "route": "/feature/41", "reply": _say(
                lang, f"No {label} reading saved yet.", f"ابھی کوئی {label} ریڈنگ محفوظ نہیں۔",
                f"Abhi koi {label} reading save nahi.")}
        val = f"{v['value']:.0f}/{(v.get('value2') or 0):.0f}" if v["kind"] == "bp" else f"{v['value']:.0f} mg/dL"
        day = v["at"].date().strftime("%d %b")
        return {"intent": "reading", "route": "/feature/41", "reply": _say(
            lang, f"Your last {label} was {val} on {day}.", f"آپ کا پچھلا {label} {val} تھا ({day})۔",
            f"Aap ka pichla {label} {val} tha ({day}).")}

    if _has(t, *VACCINE):
        kids = [c async for c in db.children.find(_mine_children(user))]
        if not kids:
            return {"intent": "vaccine", "route": "/vaccines", "reply": _say(
                lang, "No child is added yet.", "ابھی کوئی بچہ شامل نہیں۔", "Abhi koi bacha shamil nahi.")}
        parts = []
        for c in kids:
            nxt = next((d for d in doses_for(c, date.today()) if d["status"] != "given"), None)
            if nxt:
                parts.append(f"{c['name']}: {nxt['vaccine']} ({date.fromisoformat(nxt['due_date']).strftime('%d %b')})")
        txt = "; ".join(parts) or _say(lang, "all vaccines done", "تمام ٹیکے مکمل", "tamam teeke mukammal")
        return {"intent": "vaccine", "route": "/vaccines", "reply": _say(
            lang, f"Next vaccine — {txt}.", f"اگلا ٹیکہ — {txt}۔", f"Agla teeka — {txt}.")}

    if _has(t, *DOCTOR):
        c = await db.consultations.find_one({"user_id": user["_id"]}, sort=[("updated_at", -1)])
        if not c:
            return {"intent": "doctor", "route": "/consultations", "reply": _say(
                lang, "You have no consultation yet.", "ابھی آپ کی کوئی مشاورت نہیں۔", "Abhi aap ki koi consultation nahi.")}
        return {"intent": "doctor", "route": f"/consultation/{c['_id']}", "reply": _say(
            lang, f"Your latest consultation is with {c['doctor_name']}: {c['status'].replace('_', ' ')}.",
            f"آپ کی تازہ مشاورت {c['doctor_name']} کے ساتھ ہے: {c['status'].replace('_', ' ')}۔",
            f"Aap ki taaza consultation {c['doctor_name']} ke saath hai: {c['status'].replace('_', ' ')}.")}

    return {"intent": "unknown", "route": None, "reply": None}
