"""Which doctor to show for a symptom check: decided from the likely disease, not only from the AI's words.

Order of trust:
  1. The most likely cause is a disease in the app's checked knowledge base -> that disease's specialist
     (e.g. Typhoid -> General Physician, Kidney stones -> Urologist, Acid reflux -> Gastroenterologist).
  2. Otherwise a checked condition word in the cause name ("heartburn" -> Gastroenterologist).
  3. Otherwise the doctor type the AI named, if it is a specialty in the doctor directory.
  4. Otherwise a General Physician.
Children (under 13) are sent to a Pediatrician instead of a General Physician.

The result is written with directory names, main doctor first, e.g. "Gastroenterologist / General Physician",
so /doctors/recommended keeps exactly that order.
"""
import re

from app.ai.diseases import DISEASES, Disease
from app.doctors import specialties_for

_LIKELY = {"high": 0, "medium": 1, "low": 2}

# Condition words -> specialty, for causes that are not in the knowledge base.
CONDITION_WORDS: dict[str, list[str]] = {
    "Gastroenterologist": ["gastritis", "reflux", "heartburn", "acidity", "peptic", "ulcer", "irritable bowel",
                           "hepatitis", "jaundice", "fatty liver", "cirrhosis", "pancreatitis", "colitis", "crohn",
                           "dyspepsia", "indigestion"],
    "Cardiologist": ["angina", "heart attack", "myocardial", "arrhythmia", "palpitation", "heart failure",
                     "coronary", "cardiac"],
    "Pulmonologist": ["asthma", "copd", "pneumonia", "tuberculosis", "bronchitis", "bronchiectasis", "emphysema"],
    "Neurologist": ["migraine", "epilepsy", "seizure", "stroke", "parkinson", "neuropathy", "bell's palsy",
                    "multiple sclerosis"],
    "Dermatologist": ["eczema", "psoriasis", "acne", "scabies", "fungal", "ringworm", "urticaria", "hives",
                      "dermatitis", "vitiligo", "tinea", "impetigo"],
    "ENT Specialist": ["sinusitis", "tonsillitis", "otitis", "ear infection", "pharyngitis", "laryngitis",
                       "vertigo", "rhinitis", "earwax"],
    "Eye Specialist": ["conjunctivitis", "cataract", "glaucoma", "pink eye", "stye", "uveitis"],
    "Urologist": ["kidney stone", "renal colic", "prostate", "urinary retention"],
    "Nephrologist": ["kidney disease", "renal failure", "kidney failure", "nephritis", "nephrotic"],
    "Endocrinologist": ["thyroid", "hypothyroid", "hyperthyroid", "diabetes"],
    "Gynecologist": ["pregnan", "pcos", "polycystic", "menstrual", "vaginal", "ovarian", "uterine",
                     "endometriosis", "miscarriage"],
    "Orthopedic Surgeon": ["fracture", "sprain", "osteoarthritis", "back pain", "sciatica", "slipped disc", "ligament",
                           "tendon", "frozen shoulder"],
    "Rheumatologist": ["rheumatoid", "lupus", "gout", "ankylosing"],
    "Psychiatrist": ["depression", "anxiety", "bipolar", "schizophren", "insomnia", "panic", "ocd", "ptsd"],
    "General Surgeon": ["appendicitis", "hernia", "piles", "haemorrhoid", "hemorrhoid", "fissure", "abscess",
                        "gallstone", "cholecystitis"],
    "Dentist": ["tooth", "dental", "gum disease", "gingivitis"],
    "Oncologist": ["cancer", "tumour", "tumor", "lymphoma", "leukaemia", "leukemia"],
}


def _has(word: str, text: str) -> bool:
    return re.search(r"(?<![a-z])" + re.escape(word), text) is not None


def disease_for_cause(cause: str) -> Disease | None:
    """The knowledge-base disease a cause name refers to ("Viral gastroenteritis" -> Gastroenteritis)."""
    low = " ".join(cause.lower().split())
    best: tuple[int, Disease] | None = None
    for d in DISEASES:
        # "Heart attack / Angina (coronary artery disease)" -> "heart attack", "angina", "coronary artery disease"
        parts = re.split(r"[/()]", d.name.lower())
        for n in {p.strip() for p in (*parts, *[x.lower() for x in d.names]) if len(p.strip()) >= 2}:
            # Whole words only ("gastro" must not match "gastroesophageal"); a plural "s" is fine.
            if re.search(r"(?<![a-z])" + re.escape(n) + r"(?:s|es)?(?![a-z])", low):
                if best is None or len(n) > best[0]:
                    best = (len(n), d)
    return best[1] if best else None


def _by_condition(cause: str) -> str | None:
    low = cause.lower()
    for spec, words in CONDITION_WORDS.items():
        if any(_has(w, low) for w in words):
            return spec
    return None


def choose_specialist(causes: list[dict], ai_specialist: str | None, age: int | None = None) -> dict:
    """Returns {"specialist": "Main / Backup", "source": why, "disease": matched knowledge-base disease}."""
    ordered = sorted(enumerate(causes), key=lambda x: (_LIKELY.get(x[1].get("likelihood", "low"), 3), x[0]))
    top = ordered[0][1].get("name", "") if ordered else ""
    specs: list[str] = []
    source, disease = "", None

    d = disease_for_cause(top) if top else None
    if d is not None:
        # Keep the knowledge base's own order ("General physician / Gastroenterologist" -> GP first).
        for part in d.specialist.split("/"):
            for s in specialties_for(part):
                if s not in specs:
                    specs.append(s)
        source, disease = f"knowledge base: {d.name}", d.name
    if not specs and top:
        s = _by_condition(top)
        if s:
            specs, source = [s], "condition name"
    if not specs and ai_specialist:
        specs = specialties_for(ai_specialist)
        source = "AI doctor type" if specs else ""
    if not specs:
        specs, source = ["General Physician"], "default"

    if age is not None and age < 13:
        if specs[0] == "General Physician":
            specs = ["Pediatrician"] + [s for s in specs if s != "Pediatrician"]
            source += "; child -> Pediatrician"
    if specs[0] != "General Physician" and "General Physician" not in specs:
        specs.append("General Physician")  # local backup when no specialist is near
    return {"specialist": " / ".join(specs[:3]), "source": source, "disease": disease}
