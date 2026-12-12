"""AI Symptom Checker (feature 1) + Patient Triage (feature 4).

Order of work for every request:
  1. Fixed safety rules look for emergency signs. If found -> emergency answer
     straight away, NO AI call, no extra questions (no delay).
  2. Otherwise the AI service is asked for a structured, validated answer.
  3. Safety post-checks: dosing advice removed; triage can only be raised by rules, never lowered.
  4. Result is saved to the user's own history.
"""
from datetime import datetime, timezone, date

from bson import ObjectId
from fastapi import APIRouter, Depends, Request, status

from app.ai.prompts import (
    REPORT_REVIEW_SYSTEM,
    SYMPTOM_PROMPT_VERSION,
    SYMPTOM_SYSTEM,
    language_rule,
    report_review_prompt,
    symptom_user_prompt,
)
from app.ai.specialist import choose_specialist
from app.ai.safety import DISCLAIMER, EMERGENCY_NUMBERS, check_red_flags, filter_otc, remove_dosing
from app.ai.service import AIService, AIUnavailableError
from app.core.config import get_settings
from app.core.errors import ApiError
from app.core.rate_limit import limit_by_user
from app.deps import get_current_user, get_repo
from app.models.assessment import (
    TRIAGE_ORDER,
    AIReportReview,
    AISymptomOutput,
    ReportReviewRequest,
    AssessmentOut,
    AssessmentSummary,
    Explanation,
    SymptomRequest,
)
from app.repositories.user_repository import UserRepository, to_object_id

SELF_HARM_WORDS = ("suicide", "kill myself", "end my life", "want to die", "self harm", "khudkushi",
                   "khud kushi", "marna chahta", "marna chahti")
# Mental-health support lines (same source as /mental/crisis-resources: TherapyRoute, checked 2026-08).
CRISIS_LINES = [
    {"name": "Rozan Counseling Helpline (toll-free, Mon–Fri 9:30–5)", "number": "0800-22-444"},
    {"name": "Taskeen helpline (Mon–Sat 11am–11pm)", "number": "+92 316 827 5336"},
]
# Shown without AI when an emergency sign is found, in the user's language.
EMERGENCY_STEPS = {
    "body": {
        "en": ["Call 1122 now, or go to the nearest hospital emergency department.",
               "Do not drive yourself. Ask someone to take you or wait for the ambulance.",
               "If you are with someone, tell them how you feel right now."],
        "ur": ["ابھی 1122 پر کال کریں یا قریبی ہسپتال کی ایمرجنسی میں جائیں۔",
               "خود گاڑی نہ چلائیں، کسی کو ساتھ لے جائیں یا ایمبولینس کا انتظار کریں۔",
               "اگر کوئی آپ کے پاس ہے تو اسے ابھی بتائیں کہ آپ کیسا محسوس کر رہے ہیں۔"],
        "roman_ur": ["Abhi 1122 par call karein ya qareebi hospital ki emergency mein jayein.",
                     "Khud gaari na chalayein, kisi ko saath le jayein ya ambulance ka intezar karein.",
                     "Agar koi aap ke paas hai to usay abhi batayein ke aap kaisa mehsoos kar rahe hain."],
    },
    "self_harm": {
        "en": ["If you might act on these thoughts now, call 1122 or go to the nearest hospital emergency department.",
               "Please reach out to someone you trust right now. You do not have to face this alone.",
               "You can talk to a counsellor: Rozan helpline 0800-22-444 (toll-free) or Taskeen +92 316 827 5336.",
               "Stay with someone, and keep away from anything you could use to hurt yourself."],
        "ur": ["اگر آپ ابھی خود کو نقصان پہنچا سکتے ہیں تو 1122 پر کال کریں یا قریبی ہسپتال کی ایمرجنسی میں جائیں۔",
               "ابھی کسی ایسے شخص سے بات کریں جس پر آپ بھروسہ کرتے ہیں۔ آپ اکیلے نہیں ہیں۔",
               "کونسلر سے بات کریں: روزن ہیلپ لائن 0800-22-444 (مفت) یا تسکین 03168275336۔",
               "کسی کے ساتھ رہیں اور ایسی چیزوں سے دور رہیں جن سے آپ خود کو نقصان پہنچا سکتے ہیں۔"],
        "roman_ur": ["Agar aap abhi khud ko nuqsan pohncha sakte hain to 1122 par call karein ya qareebi hospital ki emergency mein jayein.",
                     "Abhi kisi aisay shakhs se baat karein jis par aap bharosa karte hain. Aap akelay nahi hain.",
                     "Counsellor se baat karein: Rozan helpline 0800-22-444 (muft) ya Taskeen 0316 8275336.",
                     "Kisi ke saath rahein aur aisi cheezon se door rahein jin se aap khud ko nuqsan pohncha sakte hain."],
    },
}

router = APIRouter(prefix="/assessments", tags=["assessments"])

LIMITATIONS = (
    "Based only on what you typed. The AI can be wrong, cannot examine you, and has not been "
    "clinically validated. Emergency rules are simple keyword checks and may miss things."
)


class _ConsentCheckedAI:
    """The AI service, but it first checks the user's "AI processing" choice.

    Opt-out: a user who never touched the switch can use AI (it is explained at sign-up);
    a user who turned it OFF in Privacy & consent gets a clear message instead of their
    health text being sent to Gemini / Groq.
    """

    def __init__(self, service: AIService, request: Request):
        self._service, self._request = service, request

    def __getattr__(self, name):
        return getattr(self._service, name)

    async def generate(self, *args, **kwargs):
        user_id = getattr(self._request.state, "user_id", None)
        if user_id is not None:
            latest = await self._request.app.state.db.consents.find_one(
                {"user_id": user_id, "category": "ai_processing"}, sort=[("created_at", -1)])
            if latest is not None and not latest.get("granted"):
                raise ApiError(status.HTTP_403_FORBIDDEN, "consent_required",
                               "You turned off 'AI processing' in Privacy & consent. "
                               "Turn it on to use the AI features.")
        return await self._service.generate(*args, **kwargs)


def get_ai_service(request: Request) -> AIService:
    # Tests put a fake service on app.state.ai.
    service = getattr(request.app.state, "ai", None)
    if service is None:
        # Built once and kept, so providers remember things like a working Groq model.
        service = request.app.state.ai = AIService.from_settings(get_settings())
    return _ConsentCheckedAI(service, request)  # type: ignore[return-value]


def _raise_to(level: str, minimum: str) -> str:
    return level if TRIAGE_ORDER[level] >= TRIAGE_ORDER[minimum] else minimum


def decide_care_path(ai_path: str, level: str, tests: list[str], specialist: str | None,
                     emergency: bool) -> tuple[str, list[str]]:
    """Safety rules on top of the AI's choice. Returns (care_path, rules applied)."""
    if emergency or level == "critical":
        return "emergency", []
    if level == "urgent" and ai_path != "see_doctor":
        return "see_doctor", ["Urgent: a doctor is needed today, so a doctor is shown"]
    if ai_path == "tests_first" and not tests:
        return ("see_doctor" if specialist else "self_care"), ["No tests were named, so the tests step was skipped"]
    return ai_path, []


def _fill_from_profile(body, profile: dict) -> None:
    if body.age is None and profile.get("date_of_birth"):
        try:
            dob = date.fromisoformat(str(profile["date_of_birth"])[:10])
            today = date.today()
            age = today.year - dob.year - ((today.month, today.day) < (dob.month, dob.day))
            if 0 <= age <= 120:
                body.age = age
        except ValueError:
            pass
    if body.sex is None and profile.get("gender") in ("male", "female"):
        body.sex = profile["gender"]


def _out(doc: dict) -> AssessmentOut:
    return AssessmentOut(id=str(doc["_id"]), **{k: v for k, v in doc.items() if k not in ("_id", "user_id")})


@router.post("/symptoms", response_model=AssessmentOut, status_code=status.HTTP_201_CREATED,
             dependencies=[limit_by_user("ai_symptoms", 20, 3600)])
async def assess_symptoms(
    body: SymptomRequest,
    user: dict = Depends(get_current_user),
    repo: UserRepository = Depends(get_repo),
    ai: AIService = Depends(get_ai_service),
):
    profile = await repo.get_profile(user["_id"]) or {}
    _fill_from_profile(body, profile)  # don't ask age / sex again when the profile has them
    all_text = " ".join([body.symptoms] + [a.answer for a in body.answers])
    inputs_used = ["symptoms"] + [n for n, v in (("duration", body.duration != "not given"), ("severity", body.severity)) if v] + [
        name for name, value in (("age", body.age), ("sex", body.sex)) if value is not None
    ]
    if profile.get("conditions"):
        inputs_used.append("known conditions (profile)")
    if profile.get("allergies"):
        inputs_used.append("allergies (profile)")
    if body.answers:
        inputs_used.append("follow-up answers")

    red_flag = check_red_flags(all_text)
    doc: dict = {
        "user_id": user["_id"],
        "created_at": datetime.now(timezone.utc),
        "symptoms": body.symptoms,
        "answers": [a.model_dump() for a in body.answers],
        "disclaimer": DISCLAIMER,
    }

    if red_flag:
        # 1. Emergency: answer immediately, without AI.
        self_harm = any(word in red_flag.matched for word in SELF_HARM_WORDS)
        steps = list(EMERGENCY_STEPS["self_harm" if self_harm else "body"][body.language])
        numbers = EMERGENCY_NUMBERS + (CRISIS_LINES if self_harm else [])
        doc.update(
            emergency=True,
            care_path="emergency",
            triage_level=red_flag.level,
            triage_reason=" ".join(red_flag.reasons),
            emergency_numbers=numbers,
            next_steps=steps,
            explanation=Explanation(
                method="Emergency safety rules (no AI used)",
                inputs_used=inputs_used,
                rules_triggered=[f'Emergency sign: "{m}"' for m in red_flag.matched],
                ai_provider=None,
                prompt_version=None,
                limitations=LIMITATIONS,
            ).model_dump(),
        )
    else:
        # 2. Ask the AI for a structured answer.
        prompt = symptom_user_prompt(
            body.symptoms, body.age, body.sex, body.duration, body.severity,
            (profile.get("conditions") or []), (profile.get("allergies") or []),
            [a.model_dump() for a in body.answers],
        )
        try:
            result = await ai.generate(AISymptomOutput, SYMPTOM_SYSTEM + language_rule(body.language), prompt)
        except AIUnavailableError as exc:
            raise ApiError(status.HTTP_503_SERVICE_UNAVAILABLE, "ai_unavailable", exc.message)
        output: AISymptomOutput = result.data

        # 3. Safety post-checks.
        rules = []
        level = output.triage_level
        if (body.severity or 0) >= 8 and TRIAGE_ORDER[level] < TRIAGE_ORDER["moderate"]:
            level = _raise_to(level, "moderate")
            rules.append("Severity 8 or more: triage raised to at least 'moderate'")
        next_steps = remove_dosing(output.next_steps) or ["Please see a doctor to discuss these symptoms."]
        if len(next_steps) < len(output.next_steps):
            rules.append("Removed AI text that mentioned a medicine or a dose")

        # Still interviewing? (The AI decides; after 8 answers it must finish.)
        ready = output.ready or not output.follow_up_questions or len(body.answers) >= 8
        otc = filter_otc([o.model_dump() for o in output.otc_options], level, body.age,
                         (profile.get("allergies") or []), (profile.get("conditions") or []), all_text) if ready else []
        if len(otc) < len(output.otc_options) and ready:
            rules.append("Over-the-counter suggestions limited by safety rules")

        tests = remove_dosing(output.tests_to_discuss, medicines=False)
        care_path, path_rules = decide_care_path(output.care_path, level, tests, output.specialist_type,
                                                 level == "critical")
        rules += path_rules
        # The doctor comes from the likely disease (checked knowledge base) first, then the AI's choice.
        pick = choose_specialist([c.model_dump() for c in output.possible_causes], output.specialist_type, body.age)
        specialist = pick["specialist"]
        if care_path == "see_doctor":
            rules.append(f"Doctor type chosen from the {pick['source']}")
        # Show only what fits the path: medicines for self-care, tests for tests-first, a doctor when needed.
        if care_path == "tests_first":
            otc, tests_out, show_specialist = [], tests, None
        elif care_path == "self_care":
            tests_out, show_specialist = [], None
        else:
            tests_out, show_specialist = tests, specialist
        doc.update(
            emergency=level == "critical",
            ready=ready,
            care_path=care_path if ready else "see_doctor",
            planned_specialist=specialist,
            otc_options=otc,
            triage_level=level,
            triage_reason=output.triage_reason,
            emergency_numbers=EMERGENCY_NUMBERS if level in ("critical", "urgent") else [],
            possible_causes=[c.model_dump() for c in output.possible_causes],
            next_steps=next_steps,
            follow_up_questions=[] if ready else output.follow_up_questions,
            tests_to_discuss=tests_out,
            specialist_type=show_specialist,
            warning_signs=remove_dosing(output.warning_signs),
            explanation=Explanation(
                method="AI assessment with safety rules",
                inputs_used=inputs_used,
                rules_triggered=rules or ["No emergency signs found by the safety rules"],
                ai_provider=result.provider,
                prompt_version=SYMPTOM_PROMPT_VERSION,
                limitations=LIMITATIONS,
            ).model_dump(),
        )

    # 4. Save to the user's history.
    inserted = await repo.db.symptom_assessments.insert_one(doc)
    doc["_id"] = inserted.inserted_id
    await repo.audit(user["_id"], "assessment.create",
                     {"triage_level": doc["triage_level"], "emergency": doc["emergency"]})
    return _out(doc)


@router.get("/symptoms", response_model=list[AssessmentSummary])
async def list_assessments(user: dict = Depends(get_current_user), repo: UserRepository = Depends(get_repo)):
    cursor = repo.db.symptom_assessments.find({"user_id": user["_id"]}).sort("created_at", -1).limit(50)
    return [
        AssessmentSummary(id=str(d["_id"]), created_at=d["created_at"], symptoms=d["symptoms"],
                          triage_level=d["triage_level"], emergency=d["emergency"])
        async for d in cursor
    ]


@router.get("/symptoms/{assessment_id}", response_model=AssessmentOut)
async def get_assessment(assessment_id: str, user: dict = Depends(get_current_user),
                         repo: UserRepository = Depends(get_repo)):
    oid: ObjectId | None = to_object_id(assessment_id)
    # Filter by owner too: another user's id simply returns "not found".
    doc = await repo.db.symptom_assessments.find_one({"_id": oid, "user_id": user["_id"]}) if oid else None
    if doc is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Assessment not found.")
    return _out(doc)


@router.post("/symptoms/{assessment_id}/report-review", response_model=AssessmentOut,
             dependencies=[limit_by_user("ai_symptoms", 20, 3600)])
async def review_report(assessment_id: str, body: ReportReviewRequest, user: dict = Depends(get_current_user),
                        repo: UserRepository = Depends(get_repo), ai: AIService = Depends(get_ai_service)):
    """After "tests_first": the patient uploads the report; the AI reads it together with the symptoms and
    decides self-care (medicines) or a doctor (booking)."""
    oid = to_object_id(assessment_id)
    doc = await repo.db.symptom_assessments.find_one({"_id": oid, "user_id": user["_id"]}) if oid else None
    if doc is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Assessment not found.")
    roid = to_object_id(body.report_id)
    report = await repo.db.medical_reports.find_one({"_id": roid, "user_id": user["_id"]}) if roid else None
    if report is None:
        raise ApiError(status.HTTP_404_NOT_FOUND, "not_found", "Report not found.")
    analysis = report.get("analysis")
    if not analysis:
        raise ApiError(status.HTTP_422_UNPROCESSABLE_ENTITY, "report_unreadable",
                       report.get("error") or "The report could not be read. Please upload a clearer photo.")
    profile = await repo.get_profile(user["_id"]) or {}
    prompt = report_review_prompt(doc["symptoms"], doc.get("answers", []),
                                  [c.get("name", "") for c in doc.get("possible_causes", [])],
                                  doc.get("tests_to_discuss", []), analysis)
    try:
        result = await ai.generate(AIReportReview, REPORT_REVIEW_SYSTEM, prompt)
    except AIUnavailableError as exc:
        raise ApiError(status.HTTP_503_SERVICE_UNAVAILABLE, "ai_unavailable", exc.message)
    review: AIReportReview = result.data

    rules = []
    level = review.triage_level
    critical_values = [v["name"] for v in analysis.get("values", []) if v.get("critical")]
    abnormal = [v for v in analysis.get("values", []) if v.get("flag") in ("low", "high")]
    path = review.care_path
    if critical_values or analysis.get("urgency") == "urgent":
        level = _raise_to(level, "urgent")
        rules.append(f"Very abnormal result ({', '.join(critical_values[:3]) or 'report marked urgent'}): doctor today")
    if level in ("urgent", "critical") and path != "see_doctor":
        path = "see_doctor"
        rules.append("Urgent result: a doctor is shown instead of self-care")
    specialist = review.specialist_type or doc.get("planned_specialist") or analysis.get("doctor_type") \
        or "General physician"
    all_text = " ".join([doc["symptoms"]] + [a["answer"] for a in doc.get("answers", [])])
    otc = filter_otc([o.model_dump() for o in review.otc_options], level, None, (profile.get("allergies") or []),
                     (profile.get("conditions") or []), all_text) if path == "self_care" else []
    now = datetime.now(timezone.utc)
    changes = {
        "care_path": path,
        "triage_level": _raise_to(level, doc["triage_level"]) if path == "see_doctor" else level,
        "otc_options": otc,
        "specialist_type": specialist if path == "see_doctor" else None,
        "next_steps": remove_dosing(review.next_steps) or doc.get("next_steps", []),
        "warning_signs": remove_dosing(review.warning_signs) or doc.get("warning_signs", []),
        "emergency": level == "critical",
        "emergency_numbers": EMERGENCY_NUMBERS if level in ("critical", "urgent") else [],
        "report_review": {
            "report_id": str(report["_id"]), "report_type": analysis.get("report_type", ""), "at": now,
            "summary": review.summary, "findings": remove_dosing(review.findings, medicines=False),
            "likely_cause": review.likely_cause,
            "abnormal": [{"name": v["name"], "value": v.get("value"), "unit": v.get("unit", ""), "flag": v["flag"],
                          "critical": v.get("critical", False)} for v in abnormal][:10],
            "rules": rules, "ai_provider": result.provider,
        },
    }
    await repo.db.symptom_assessments.update_one({"_id": doc["_id"]}, {"$set": changes})
    await repo.audit(user["_id"], "assessment.report_review", {"care_path": path})
    return _out({**doc, **changes})
