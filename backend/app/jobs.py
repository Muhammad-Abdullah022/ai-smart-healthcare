"""Background reminders that run by themselves while the backend is on.

* Refill alert: tablets at home will last 3 days or less, or a course ends in 2 days.
* Vaccination: a child's EPI vaccine is due in the next 3 days or is overdue (once per vaccine).
* Weekly health summary: every Sunday — medicine taken %, BP / sugar readings, mood.

Each reminder is sent once (reminder_log has a unique key per reminder).
Also: GET /summary/weekly shows the same summary inside the app any time.
"""
import asyncio
from datetime import date, datetime, timedelta, timezone

from fastapi import APIRouter, Depends

from app.deps import get_current_user, get_db
from app.routers.medicines import stock_days
from app.routers.notifications import notify
from app.routers.vaccines import doses_for

PK = timedelta(hours=5)
router = APIRouter(tags=["summary"])


def pk_now() -> datetime:
    return datetime.now(timezone.utc) + PK


async def _once(db, key: str) -> bool:
    """True the first time a reminder key is seen (then it is stored)."""
    if await db.reminder_log.find_one({"_id": key}):
        return False
    await db.reminder_log.insert_one({"_id": key, "at": datetime.now(timezone.utc)})
    return True


async def refill_alerts(db, today: date) -> int:
    sent = 0
    async for m in db.medicine_records.find({"active": True}):
        days = stock_days(m)
        if days is not None and days <= 3:
            if await _once(db, f"refill:{m['_id']}:{m.get('stock')}"):
                left = "no tablets left" if days == 0 else f"tablets for about {days} day{'s' if days != 1 else ''}"
                await notify(db, m["user_id"], "refill", f"Refill {m['name']}",
                             f"You have {left}. Buy more before they run out (if your doctor wants you to continue).",
                             "/feature/33")
                sent += 1
        end = m.get("end_date")
        if end:
            end = date.fromisoformat(end) if isinstance(end, str) else end
            if 0 <= (end - today).days <= 2 and await _once(db, f"course_end:{m['_id']}:{end}"):
                await notify(db, m["user_id"], "refill", f"{m['name']}: course ends {end.strftime('%d %b')}",
                             "If your doctor said to continue it, get a refill. Otherwise finish the course.",
                             "/feature/33")
                sent += 1
    return sent


async def vaccine_alerts(db, today: date) -> int:
    sent = 0
    async for c in db.children.find({}):
        for d in doses_for(c, today):
            if d["status"] == "given":
                continue
            due = date.fromisoformat(d["due_date"])
            if 0 <= (due - today).days <= 3 and await _once(db, f"vaccine:{c['_id']}:{d['key']}:soon"):
                await notify(db, c["user_id"], "vaccine", f"{c['name']}: {d['vaccine']} due {due.strftime('%d %b')}",
                             f"Protects against {d['protects_against']}. Free at your government EPI centre.",
                             "/vaccines")
                sent += 1
            elif d["status"] == "overdue" and await _once(db, f"vaccine:{c['_id']}:{d['key']}:overdue"):
                await notify(db, c["user_id"], "vaccine", f"{c['name']}: {d['vaccine']} is overdue",
                             "It is not too late — visit your EPI centre or Lady Health Worker.", "/vaccines")
                sent += 1
    return sent


def _bp_text(v: dict) -> str:
    s, d = v["value"], v.get("value2") or 0
    if s >= 140 or d >= 90:
        return "high"
    if s >= 130 or d >= 80:
        return "a little high"
    return "normal"


def _sugar_text(v: dict) -> str:
    x = v["value"]
    if v["kind"] == "sugar_fasting":
        return "high" if x >= 126 else "borderline" if x >= 100 else "normal"
    return "high" if x >= 200 else "normal"


async def weekly_summary(db, user_id, today: date) -> dict:
    since = today - timedelta(days=6)
    counts = {"taken": 0, "skipped": 0, "missed": 0}
    async for log in db.medication_intake.find({"user_id": user_id, "day": {"$gte": since.isoformat()}}):
        if log.get("status") in counts:
            counts[log["status"]] += 1
    total = sum(counts.values())
    since_dt = datetime.combine(since, datetime.min.time(), tzinfo=timezone.utc) - PK
    vitals = {}
    async for v in db.vitals.find({"user_id": user_id, "at": {"$gte": since_dt},
                                   "kind": {"$in": ["bp", "sugar_fasting", "sugar_random", "weight"]}}).sort("at", 1):
        vitals.setdefault(v["kind"], []).append(v)
    moods = [m["mood"] async for m in db.mood_entries.find({"user_id": user_id, "day": {"$gte": since.isoformat()}})]
    lines = []
    if total:
        pct = round(100 * counts["taken"] / total)
        lines.append(f"Medicines: {pct}% taken ({counts['taken']} of {total} doses)")
    if vitals.get("bp"):
        last = vitals["bp"][-1]
        lines.append(f"BP: {len(vitals['bp'])} readings, last {last['value']:.0f}/{(last.get('value2') or 0):.0f} "
                     f"({_bp_text(last)})")
    for k, label in (("sugar_fasting", "Fasting sugar"), ("sugar_random", "Sugar")):
        if vitals.get(k):
            last = vitals[k][-1]
            last["kind"] = k
            lines.append(f"{label}: last {last['value']:.0f} mg/dL ({_sugar_text(last)})")
    if vitals.get("weight") and len(vitals["weight"]) > 1:
        diff = vitals["weight"][-1]["value"] - vitals["weight"][0]["value"]
        lines.append(f"Weight: {'+' if diff >= 0 else ''}{diff:.1f} kg this week")
    if moods:
        avg = sum(moods) / len(moods)
        lines.append(f"Mood: average {avg:.1f} / 5 over {len(moods)} day{'s' if len(moods) != 1 else ''}")
    return {"from": since.isoformat(), "to": today.isoformat(), "medicines": {**counts, "total": total,
            "percent_taken": round(100 * counts["taken"] / total) if total else None},
            "lines": lines, "has_data": bool(lines)}


async def weekly_summaries(db, today: date) -> int:
    sent = 0
    week = today.isocalendar()
    async for u in db.users.find({"roles": "patient", "disabled": {"$ne": True}}, {"_id": 1}):
        s = await weekly_summary(db, u["_id"], today)
        if s["has_data"] and await _once(db, f"weekly:{u['_id']}:{week[0]}-{week[1]}"):
            await notify(db, u["_id"], "weekly_summary", "Your week in health", " · ".join(s["lines"])[:400],
                         "/summary")
            sent += 1
    return sent


async def run_due_jobs(db, now: datetime | None = None) -> dict:
    """Daily jobs after 9 am (Pakistan time); the weekly summary on Sunday after 10 am."""
    now = now or pk_now()
    today = now.date()
    done = {}
    meta = await db.meta.find_one({"_id": "jobs"}) or {}
    if now.hour >= 9 and meta.get("daily") != today.isoformat():
        done["refill"] = await refill_alerts(db, today)
        done["vaccines"] = await vaccine_alerts(db, today)
        await db.meta.update_one({"_id": "jobs"}, {"$set": {"daily": today.isoformat()}}, upsert=True)
    if today.weekday() == 6 and now.hour >= 10 and meta.get("weekly") != today.isoformat():
        done["weekly"] = await weekly_summaries(db, today)
        await db.meta.update_one({"_id": "jobs"}, {"$set": {"weekly": today.isoformat()}}, upsert=True)
    return done


async def job_loop(db) -> None:
    while True:
        try:
            await run_due_jobs(db)
        except Exception as exc:  # never stop the loop
            print(f"[jobs] {exc!r}")
        await asyncio.sleep(30 * 60)


@router.get("/summary/weekly")
async def my_weekly_summary(user: dict = Depends(get_current_user), db=Depends(get_db)):
    return await weekly_summary(db, user["_id"], pk_now().date())
