"""Doctor recommendations follow the disease and the user's city (nearest first)."""
from app.ai.specialist import choose_specialist
from app.doctors import specialties_for
from app.geo import distance_km, resolve_city
from tests.conftest import auth_header


def _pick(cause, ai=None, age=30):
    return choose_specialist([{"name": cause, "likelihood": "high"}], ai, age)["specialist"]


def test_specialist_follows_the_disease():
    assert _pick("Typhoid fever").startswith("General Physician")
    assert _pick("Kidney stones").startswith("Urologist")
    assert _pick("Gastroesophageal reflux disease (GERD)").startswith("Gastroenterologist")
    assert _pick("Heartburn", ai="Cardiologist").startswith("Gastroenterologist")  # not the heart
    assert _pick("Migraine").startswith("Neurologist")
    assert _pick("Eczema").startswith("Dermatologist")
    assert _pick("Conjunctivitis").startswith("Eye Specialist")
    assert _pick("Allergic rhinitis").startswith("ENT Specialist")
    assert _pick("Unstable angina").startswith("Cardiologist")
    assert _pick("Hemorrhoids").startswith("General Surgeon")
    assert _pick("PCOS").startswith("Gynecologist")
    assert _pick("Viral fever", age=5).startswith("Pediatrician")  # children -> Pediatrician
    assert _pick("Something unusual", ai="Pulmonologist").startswith("Pulmonologist")
    assert _pick("Something unusual") == "General Physician"
    # The most likely cause decides, not the first one listed
    causes = [{"name": "Common cold", "likelihood": "low"}, {"name": "Pneumonia", "likelihood": "high"}]
    assert choose_specialist(causes, None)["specialist"].startswith("Pulmonologist")


def test_specialty_words_are_not_confused():
    assert specialties_for("heartburn") == []
    assert specialties_for("Orthopaedic surgeon") == ["Orthopedic Surgeon"]
    assert specialties_for("children specialist") == ["Pediatrician"]
    assert specialties_for("Paediatric surgeon") == ["Pediatric Surgeon"]


def test_city_spellings_and_distance():
    assert resolve_city("lhr") == "Lahore"
    assert resolve_city("Lahore, Pakistan") == "Lahore"
    assert resolve_city("Model Town, Lahore") == "Lahore"
    assert resolve_city("pindi") == "Rawalpindi"
    assert resolve_city("فیصل آباد") == "Faisalabad"
    assert resolve_city("Faislabad") == "Faisalabad"  # small spelling mistake
    assert resolve_city("") is None
    assert 10 < distance_km("Islamabad", "Rawalpindi") < 20
    assert 90 < distance_km("Okara", "Lahore") < 130
    assert distance_km("Lahore", "Atlantis") is None


def test_recommended_doctors_nearest_first(registered):
    client, tokens = registered
    h = auth_header(tokens)
    # Okara has no cardiologist in the list: the nearest cities come first, with distances,
    # and a General Physician in Okara itself if there is one.
    r = client.get("/doctors/recommended?specialty=Cardiologist&city=okara&limit=5", headers=h).json()
    assert r["city"] == "Okara" and r["specialty"] == "Cardiologist"
    kms = [d["distance_km"] for d in r["doctors"]]
    assert all(d["specialty"] == "Cardiologist" for d in r["doctors"])
    assert kms == sorted(kms) and kms[0] is not None and kms[0] > 0
    assert all(d["other_city"] for d in r["doctors"])
    # Lahore has many: all from Lahore itself
    r = client.get("/doctors/recommended?specialty=Cardiologist&city=Lahore&limit=3", headers=h).json()
    assert r["total_in_city"] >= 3 and all(d["city"] == "Lahore" and d["distance_km"] == 0 for d in r["doctors"])
    # Exact order from the app is kept: GP first for gastroenteritis
    r = client.get("/doctors/recommended?specialty=General Physician / Gastroenterologist&city=Lahore",
                   headers=h).json()
    assert r["specialty"] == "General Physician"
    # City taken from the profile when not given (and cleaned up when saved)
    client.patch("/profile", headers=h, json={"city": "lhr"})
    assert client.get("/profile", headers=h).json()["city"] == "Lahore"
    r = client.get("/doctors/recommended?specialty=Pediatrician", headers=h).json()
    assert r["city"] == "Lahore" and r["doctors"][0]["city"] == "Lahore"


def test_doctor_list_nearby(registered):
    client, tokens = registered
    h = auth_header(tokens)
    r = client.get("/doctors?city=Okara&specialty=Cardiologist&nearby=true", headers=h).json()
    kms = [d["distance_km"] for d in r["doctors"]]
    assert r["doctors"] and kms == sorted(kms)
    only_city = client.get("/doctors?city=Okara&specialty=Cardiologist", headers=h).json()
    assert only_city["doctors"] == []
