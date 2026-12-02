"""Medical safety rules that run BEFORE any AI call.

These are fixed, readable rules (not AI). If an emergency sign is found, the app
shows emergency guidance immediately and does not ask more questions.
The lists are deliberately cautious: a false alarm is safer than a missed emergency.
They are NOT clinically validated and must be reviewed by a medical professional.
"""
import re
from dataclasses import dataclass

EMERGENCY_NUMBERS = [
    {"name": "Rescue / Ambulance", "number": "1122"},
    {"name": "Edhi Ambulance", "number": "115"},
]

# (phrase variants in English and Roman Urdu, human-readable reason, level)
# A phrase starting with "re:" is a regular expression (for word order like "lips and tongue are swelling").
# Based on standard danger signs (WHO IMCI for children, stroke FAST, dengue warning signs, pre-eclampsia).
_RED_FLAGS: list[tuple[list[str], str, str]] = [
    (["chest pain", "chest pressure", "chest tightness", "chest heaviness", "crushing chest", "seene mein dard",
      "seene me dard", "sine me dard", "seenay mein dard", "seene mein dabao", "seene par dabao", "seene mein bojh",
      r"re:pressure in the (centre|center|middle) of (my |the )?chest",
      r"re:pain (spreading|going|radiating) (to|into|down) (my |the )?(left )?(arm|jaw)",
      r"re:(seene|chest).{0,40}(baazu|bazu|left arm|jaw)"],
     "Chest pain can be a sign of a heart attack.", "critical"),
    (["difficulty breathing", "can't breathe", "cannot breathe", "shortness of breath", "struggling to breathe",
      "hard to breathe", "gasping", "can't finish a sentence", "cannot finish a sentence",
      "saans lene mein takleef", "sans lene me takleef", "saans nahi", "sans nahi aa", "saans bilkul nahi",
      "blue lips", "lips turning blue", "hont neele", "honth neele", r"re:lips (are |turning |look )?blue"],
     "Serious breathing difficulty needs emergency care.", "critical"),
    (["unconscious", "fainted", "passed out", "not waking", "not responding", "behosh", "be hosh", "behoshi",
      "hosh nahi", "hosh mein nahi"],
     "Loss of consciousness is an emergency.", "critical"),
    (["seizure", r"re:(?<!sneezing )(?<!coughing )(?<!laughing )\bfits\b", "convulsion", "dora para", "mirgi",
      "jhatke", "jhatkay"],
     "Seizures need urgent medical help.", "critical"),
    (["face drooping", "face droop", "slurred speech", "weakness on one side", "one side numb", "sudden confusion",
      "can't speak", "zuban larkhara", "chehra tedha", "munh tedha", "bolne mein mushkil", "sudden weakness",
      "sudden loss of vision", "achanak nazar", "achanak dikhna band",
      r"re:(left|right|one) side (of (his|her|my|the) (body|face) )?(is |became |went )?(weak|numb|paraly)",
      r"re:ek taraf (ka|ki|se) .{0,20}(kamzor|sun|be ?jaan)"],
     "These can be signs of a stroke.", "critical"),
    (["severe bleeding", "bleeding heavily", "heavy bleeding", "heavy vaginal bleeding", "won't stop bleeding",
      "bohat khoon", "khoon nahi ruk"],
     "Heavy bleeding needs emergency care.", "critical"),
    (["vomiting blood", "coughing blood", "blood in vomit", "khoon ki ulti", "khoon ki ultee"],
     "Vomiting or coughing blood needs urgent care.", "critical"),
    (["black stool", "black tarry", "kala paakhana", "kala pakhana", "kaala paakhana"],
     "Black stool can mean bleeding inside the stomach or gut.", "urgent"),
    (["swelling of throat", "throat swelling", "tongue swelling", "lips swelling", "anaphylaxis", "gala band",
      "throat closing", "throat is closing",
      r"re:(lips?|tongue|throat)( and (lips?|tongue|throat|face))? (is |are )?(swelling|swollen)",
      r"re:swelling of (the )?(lips?|tongue|throat)"],
     "Throat or tongue swelling can block breathing (severe allergic reaction).", "critical"),
    (["suicide", "kill myself", "end my life", "want to die", "self harm", "no reason to live", "end it all",
      "khudkushi", "khud kushi", "marna chahta", "marna chahti", "khud ko khatam", "khatam karna chahta",
      "khatam karna chahti", "jeene ka koi faida nahi", "jeena nahi chahta", "jeena nahi chahti"],
     "You deserve support right now.", "critical"),
    (["worst headache", "sudden severe headache", "thunderclap headache"],
     "A sudden, very severe headache needs urgent checking.", "urgent"),
    (["purple spots", "rash that doesn't fade", "rash that does not fade", r"re:spots? that (don't|do not) fade"],
     "A rash that does not fade can be a sign of a serious blood infection.", "critical"),
    (["pregnant and bleeding", "bleeding during pregnancy", "pregnancy bleeding"],
     "Bleeding in pregnancy needs urgent care.", "urgent"),
    (["poison", "overdose", "swallowed bleach", "zeher", "zehar", "keeray maar", "keere maar", "pesticide",
      "tezab pee", r"re:swallowed (many|a lot of|all|several|lots of) .{0,30}(tablets|pills|medicines?|goliyan)"],
     "Possible poisoning or overdose.", "critical"),
]

# Signs that are only an emergency together: every group must match (any word in the group).
_CHILD = ["baby", "infant", "child", "my son", "my daughter", "bacha", "bachay", "bachi", "bache", "bachey",
          "toddler", "newborn"]
_COMBO_FLAGS: list[tuple[list[list[str]], str, str]] = [
    ([["fever", "bukhar", "temperature"],
      ["stiff neck", "neck stiffness", "neck is stiff", "gardan akri", "gardan akar", "gardan sakht", "neck stiff"]],
     "Fever with a stiff neck can be meningitis.", "critical"),
    ([["dengue", "dengi", "platelet"],
      ["bleeding", "khoon", "black stool", "kala paakhana", "severe stomach pain", "severe abdominal pain",
       "severe tummy pain", "vomiting again", "repeated vomiting", "cold hands", "haath thande", "clammy",
       "drowsy", "very weak", "bohat kamzori"]],
     "Dengue warning signs: needs hospital care now.", "critical"),
    ([_CHILD,
      ["not passing urine", "no urine", "peshab nahi", "sunken eyes", "aankhein dhansi", "not drinking",
       "kuch pee nahi", "very sleepy", "bohat susti", "hard to wake", "floppy"]],
     "A sick child with these signs may be badly dehydrated or seriously ill.", "critical"),
    ([["pregnant", "pregnancy", "hamla", "umeed se", "hamal"],
      ["bleeding", "khoon", "severe headache", "blurred vision", "nazar dhundli", "swelling of face",
       "face and hands", "fits", "jhatke", "severe abdominal pain", "severe stomach pain", "severe cramps",
       "water broke", "baby not moving", "bacha hil nahi"]],
     "These signs in pregnancy need emergency care.", "critical"),
    ([["sun", "dhoop", "heat", "garmi", "loo lag"],
      ["confused", "confusion", "fainted", "behosh", "stopped sweating", "not making sense", "bol nahi",
       "very hot skin", "jism bohat garam"]],
     "This can be heat stroke: cool the person and get emergency care.", "critical"),
]

# Words that make a breathing phrase mild (asthma with "mild shortness of breath" is not an emergency).
_MILD = re.compile(r"(mild|slight|slightly|a bit|little|thora|thoda|halka|halki)\s+(\w+\s+){0,1}$")


# "no chest pain", "without bleeding", "not vomiting" / Roman Urdu "khoon nahi" (the "no" comes after).
_NEG_BEFORE = re.compile(
    r"(\bno|\bnot|\bwithout|\bdenies|\bnever|\bnor|\bkoi)\s+((?!but\b|and\b|lekin\b|par\b|magar\b)\w+\s+)?$")
_NEG_AFTER = re.compile(r"^\s*(nahi|nahin|nhi|nai)\b")


def _find(phrase: str, clean: str) -> re.Match | None:
    """First match of the phrase that is not negated ("no chest pain" is not chest pain)."""
    pattern = phrase[3:] if phrase.startswith("re:") else r"(?<!\w)" + re.escape(phrase) + r"(?!\w)"
    for m in re.finditer(pattern, clean):
        negated = _NEG_BEFORE.search(clean[max(0, m.start() - 40):m.start()])
        if not negated and "nahi" not in m.group(0) and _NEG_AFTER.search(clean[m.end():m.end() + 8]):
            negated = True
        if not negated:
            return m
    return None


@dataclass
class RedFlagResult:
    level: str  # "critical" | "urgent"
    reasons: list[str]
    matched: list[str]


def _normalise(text: str) -> str:
    text = text.lower().replace("’", "'")
    return re.sub(r"\s+", " ", text)


def check_red_flags(text: str) -> RedFlagResult | None:
    """Return a result if the text contains an emergency sign, otherwise None."""
    clean = _normalise(text)
    reasons, matched, level = [], [], None

    def add(hit: str, reason: str, flag_level: str) -> None:
        nonlocal level
        matched.append(hit)
        if reason not in reasons:
            reasons.append(reason)
        if level != "critical":
            level = flag_level

    for phrases, reason, flag_level in _RED_FLAGS:
        for p in phrases:
            m = _find(p, clean)
            if not m:
                continue
            if reason.startswith("Serious breathing") and _MILD.search(clean[:m.start()]):
                continue  # "mild shortness of breath"
            add(m.group(0), reason, flag_level)
            break
    for groups, reason, flag_level in _COMBO_FLAGS:
        hits = [next((m.group(0) for w in g for m in [_find(w, clean)] if m), None) for g in groups]
        if all(hits):
            add(" + ".join(hits), reason, flag_level)
    if not matched:
        return None
    return RedFlagResult(level=level, reasons=reasons, matched=matched)


# Phrases that look like dosing instructions — the app must never give these.
_DOSE_PATTERN = re.compile(r"\b\d+(\.\d+)?\s?(mg|mcg|ml|g|tablets?|tabs?|capsules?|units?)\b", re.IGNORECASE)


# Common medicine names (generic and Pakistani brands). The AI must not suggest medicines at all.
_MEDICINE_PATTERN = re.compile(
    r"\b(paracetamol|panadol|calpol|acetaminophen|ibuprofen|brufen|advil|aspirin|disprin|diclofenac|"
    r"voltral|mefenamic|ponstan|naproxen|antibiotics?|amoxicillin|augmentin|azithromycin|azomax|"
    r"ciprofloxacin|flagyl|metronidazole|antihistamines?|cetirizine|loratadine|omeprazole|risek|"
    r"antacid|ors\b|steroids?|prednisolone|insulin|metformin|cough syrup|syrup|tablets?|capsules?|"
    r"injections?|painkillers?|pain killers?|dawa le|dawai le|goli)\b",
    re.IGNORECASE,
)


def mentions_medicine(text: str) -> bool:
    return bool(_MEDICINE_PATTERN.search(text))


def remove_dosing(items: list[str], medicines: bool = True) -> list[str]:
    """Drop any AI suggestion that contains a medicine dose, or (medicines=True) names a medicine."""
    return [item for item in items
            if not _DOSE_PATTERN.search(item) and not (medicines and mentions_medicine(item))]


def remove_medicine_sentences(text: str) -> str:
    """Remove sentences of a free-text reply that suggest a medicine or a dose."""
    parts = re.split(r"(?<=[.!?۔؟])\s+", text)
    kept = [p for p in parts if not _DOSE_PATTERN.search(p) and not mentions_medicine(p)]
    return " ".join(kept).strip()


DISCLAIMER = (
    "This is health information, not a medical diagnosis. It has not been checked by a doctor. "
    "Please see a qualified doctor for advice. In an emergency call 1122."
)


# Over-the-counter medicines the symptom check may mention (generic names only, never doses).
OTC_ALLOWED = {
    "paracetamol": ["paracetamol", "acetaminophen"],
    "ibuprofen": ["ibuprofen"],
    "oral rehydration salts (ORS)": ["ors", "oral rehydration"],
    "cetirizine": ["cetirizine"],
    "loratadine": ["loratadine"],
    "fexofenadine": ["fexofenadine"],
    "antacid": ["antacid"],
    "simethicone": ["simethicone"],
    "saline nasal spray": ["saline nasal", "saline spray"],
    "throat lozenges": ["lozenge"],
    "calamine lotion": ["calamine"],
    "clotrimazole cream": ["clotrimazole"],
    "hydrocortisone 1% cream": ["hydrocortisone"],
    "loperamide": ["loperamide"],
}
_NSAIDS = {"ibuprofen"}


def filter_otc(options: list[dict], level: str, age: int | None, allergies: list[str], conditions: list[str],
               text: str) -> list[dict]:
    """Keep only allowed OTC medicines, never with doses, and only when it is safe to mention them."""
    low = text.lower()
    if level in ("critical", "urgent") or (age is not None and age < 12):
        return []
    if any(w in low for w in ("pregnan", "hamla", "حمل")):
        return []
    allergy_text = " ".join(allergies).lower()
    cond_text = " ".join(conditions).lower()
    out = []
    for o in options:
        name = o.get("name", "").lower()
        generic = next((g for g, words in OTC_ALLOWED.items() if any(w in name for w in words)), None)
        if generic is None or (allergy_text and any(w in allergy_text for w in OTC_ALLOWED[generic])):
            continue
        if generic in _NSAIDS and (any(w in low for w in ("dengue", "blood", "khoon", "ulcer"))
                                  or any(w in cond_text for w in ("ulcer", "kidney", "asthma"))):
            continue
        if generic == "loperamide" and any(w in low for w in ("blood", "khoon", "fever", "bukhar")):
            continue
        helps = o.get("helps_with", "")
        avoid = o.get("avoid_if", "")
        if _DOSE_PATTERN.search(helps) or _DOSE_PATTERN.search(avoid):
            helps, avoid = ("" if _DOSE_PATTERN.search(helps) else helps), ("" if _DOSE_PATTERN.search(avoid) else avoid)
        if not any(x["name"] == generic for x in out):
            days = o.get("days")
            days = days if isinstance(days, int) and 1 <= days <= 7 else 3  # self-care limit, never longer than a week
            out.append({"name": generic, "helps_with": helps, "avoid_if": avoid, "days": days})
    return out[:3]
