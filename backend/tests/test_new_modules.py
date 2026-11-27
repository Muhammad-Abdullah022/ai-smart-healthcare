from datetime import date, datetime, timedelta, timezone

from app.jobs import run_due_jobs, weekly_summary
from tests.conftest import auth_header


def _user(client, email, name="Ali Raza"):
    t = client.post("/auth/register", json={"full_name": name, "email": email, "password": "Secure123",
                                            "accepted_terms": True}).json()
    return auth_header(t)


def test_vaccination_schedule_and_reminder(registered):
    client, tokens = registered
    h = auth_header(tokens)
    dob = (date.today() - timedelta(days=41)).isoformat()  # 6-week vaccines due tomorrow
    child = client.post("/children", headers=h, json={"name": "Ayaan", "date_of_birth": dob}).json()
    assert child["total"] == 19 and child["overdue"] == 3  # birth doses not marked yet
    child = client.post(f"/children/{child['id']}/vaccines/bcg", headers=h, json={}).json()
    assert child["given"] == 1
    assert client.post("/children", headers=h, json={"name": "X", "date_of_birth": "2099-01-01"}).status_code == 422

    async def run():
        now = datetime.combine(date.today(), datetime.min.time()).replace(hour=10)
        return await run_due_jobs(client.app.state.db, now)
    done = client.portal.call(run)
    assert done["vaccines"] >= 3  # penta1/pcv1/opv1/rota1 soon + overdue birth doses
    titles = [n["title"] for n in client.get("/notifications", headers=h).json()]
    assert any("Pentavalent-1 due" in t for t in titles) and any("OPV-0" in t and "overdue" in t for t in titles)
    # Runs once a day only
    assert client.portal.call(run) == {}


def test_refill_alert_and_stock(registered):
    client, tokens = registered
    h = auth_header(tokens)
    m = client.post("/medicines", headers=h, json={"name": "Glucophage", "form": "tablet", "times": ["08:00", "20:00"],
                                                   "stock": 8}).json()
    assert m["stock"] == 8 and m["days_left"] == 4
    client.post(f"/medicines/{m['id']}/intake", headers=h, json={"time": "08:00", "status": "taken"})
    client.post(f"/medicines/{m['id']}/intake", headers=h, json={"time": "08:00", "status": "taken"})  # same dose again
    m = client.get("/medicines", headers=h).json()[0]
    assert m["stock"] == 7 and m["days_left"] == 3

    async def run():
        now = datetime.combine(date.today(), datetime.min.time()).replace(hour=9, minute=30)
        return await run_due_jobs(client.app.state.db, now)
    assert client.portal.call(run)["refill"] == 1
    assert any(n["type"] == "refill" for n in client.get("/notifications", headers=h).json())


def test_weekly_summary(registered):
    client, tokens = registered
    h = auth_header(tokens)
    client.post("/vitals", headers=h, json={"kind": "bp", "value": 145, "value2": 92})
    s = client.get("/summary/weekly", headers=h).json()
    assert s["has_data"] and any("BP" in line and "high" in line for line in s["lines"])


def test_blood_donor_finder(registered):
    client, tokens = registered
    patient = auth_header(tokens)
    donor = _user(client, "donor@example.com", "Bilal Ahmed")
    other = _user(client, "a-pos@example.com", "Hina Khan")
    client.put("/donors/me", headers=donor, json={"blood_group": "O-", "city": "Okara", "phone": "0300-1112223"})
    client.put("/donors/me", headers=other, json={"blood_group": "A+", "city": "Okara", "phone": "0300-4445556"})
    r = client.get("/donors/search", headers=patient, params={"blood_group": "B+", "city": "okara"}).json()
    assert [d["blood_group"] for d in r["donors"]] == ["O-"]  # A+ cannot give to B+
    assert "phone" not in r["donors"][0] and r["donors"][0]["name"] == "Bilal A."
    req = client.post("/blood-requests", headers=patient, json={
        "blood_group": "B+", "city": "Okara", "hospital": "DHQ Okara", "contact_phone": "0301-0000000"}).json()
    assert req["sent_to"] == 1
    got = client.get("/blood-requests", headers=donor).json()[0]
    assert got["my_answer"] is None and got["contact_phone"] == "0301-0000000"
    client.post(f"/blood-requests/{req['id']}/respond", headers=donor, json={"accept": True})
    mine = client.get("/blood-requests", headers=patient).json()[0]
    assert mine["responses"][0]["phone"] == "0300-1112223"
    assert client.post(f"/blood-requests/{req['id']}/respond", headers=other, json={"accept": True}).status_code == 404


def test_family_profiles(registered):
    client, tokens = registered
    owner = auth_header(tokens)
    m = client.post("/family", headers=owner, json={"full_name": "Shazia Begum", "relation": "mother",
                                                    "date_of_birth": "1965-04-01", "gender": "female"}).json()
    fam = client.get("/family", headers=owner).json()
    assert [x["relation"] for x in fam["members"]] == ["me", "mother"] and fam["can_manage"]
    t = client.post(f"/family/{m['id']}/switch", headers=owner).json()
    ammi = auth_header(t)
    assert client.get("/auth/me", headers=ammi).json()["full_name"] == "Shazia Begum"
    # Ammi's medicines are separate, and her reminders also reach the main account.
    client.post("/medicines", headers=ammi, json={"name": "Concor", "times": ["09:00"], "stock": 2})
    assert client.get("/medicines", headers=owner).json() == []
    assert client.get("/family", headers=ammi).json()["can_manage"] is False
    assert client.post("/family", headers=ammi, json={"full_name": "X Y", "relation": "son"}).status_code == 403

    async def run():
        now = datetime.combine(date.today(), datetime.min.time()).replace(hour=11)
        return await run_due_jobs(client.app.state.db, now)
    client.portal.call(run)
    assert any(n["title"].startswith("Shazia: Refill") for n in client.get("/notifications", headers=owner).json())
    # Switch back, and a stranger cannot switch into the family.
    back = client.post(f"/family/{fam['members'][0]['id']}/switch", headers=ammi)
    assert back.status_code == 200
    stranger = _user(client, "s@example.com")
    assert client.post(f"/family/{m['id']}/switch", headers=stranger).status_code == 404
    # A family member cannot log in with a password.
    assert client.post("/auth/login", json={"email": "anything@family.example.com", "password": "x"}).status_code in (401, 422)


def test_password_reset_with_code(registered, capsys):
    client, tokens = registered
    email = "ayesha@example.com"
    r = client.post("/auth/forgot-password", json={"email": email})
    assert r.status_code == 200 and r.json()["email_configured"] is False
    # Same answer for an unknown email (no account enumeration).
    assert client.post("/auth/forgot-password", json={"email": "nobody@example.com"}).json()["message"] == r.json()["message"]
    code = capsys.readouterr().out.split("Code for ayesha@example.com: ")[1][:6]
    bad = client.post("/auth/reset-password", json={"email": email, "code": "000000", "new_password": "Newpass123"})
    assert bad.status_code == 400 or code == "000000"
    ok = client.post("/auth/reset-password", json={"email": email, "code": code, "new_password": "Newpass123"})
    assert ok.status_code == 200, ok.text
    # Old refresh token no longer works; new password does; the code cannot be used twice.
    assert client.post("/auth/refresh", json={"refresh_token": tokens["refresh_token"]}).status_code == 401
    assert client.post("/auth/login", json={"email": email, "password": "Newpass123"}).status_code == 200
    again = client.post("/auth/reset-password", json={"email": email, "code": code, "new_password": "Other1234"})
    assert again.status_code == 400


def test_voice_commands(registered):
    client, tokens = registered
    h = auth_header(tokens)
    client.post("/medicines", headers=h, json={"name": "Panadol", "strength": "500 mg", "times": ["23:59"]})
    r = client.post("/assistant/voice-command", headers=h, json={"text": "meri dawai kab hai?", "language": "roman_ur"}).json()
    assert r["intent"] == "next_medicine" and "Panadol" in r["reply"] and r["route"] == "/feature/33"
    r = client.post("/assistant/voice-command", headers=h, json={"text": "میری دوا کب ہے", "language": "ur"}).json()
    assert r["intent"] == "next_medicine" and "Panadol" in r["reply"]
    r = client.post("/assistant/voice-command", headers=h, json={"text": "blood donors kholo", "language": "en"}).json()
    assert r["route"] == "/blood"
    r = client.post("/assistant/voice-command", headers=h, json={"text": "mera bp kitna tha", "language": "roman_ur"}).json()
    assert r["intent"] == "reading" and "nahi" in r["reply"]
    r = client.post("/assistant/voice-command", headers=h, json={"text": "what is dengue", "language": "en"}).json()
    assert r["intent"] == "unknown" and r["reply"] is None
