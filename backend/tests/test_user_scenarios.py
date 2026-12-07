"""Edge cases found by testing the app as a real user would (Dec 2026)."""
from datetime import date, timedelta

from tests.conftest import auth_header

TOMORROW = str(date.today() + timedelta(days=1))


def test_profile_rejects_bad_values_and_cleans_lists(registered):
    client, tokens = registered
    h = auth_header(tokens)
    for bad in ({"date_of_birth": TOMORROW}, {"date_of_birth": "1800-01-01"}, {"phone": "abcdefgh"},
                {"full_name": "   "}, {"emergency_contacts": [{"name": "Mom", "phone": "xx"}]}):
        assert client.patch("/profile", headers=h, json=bad).status_code == 422, bad
    r = client.patch("/profile", headers=h, json={"allergies": ["Dust", "dust", " "], "conditions": None})
    assert r.json()["allergies"] == ["Dust"] and r.json()["conditions"] == []
    # null lists must not break features that read the profile
    assert client.post("/sos", headers=h, json={}).status_code == 201
    assert client.get("/health-risk", headers=h).status_code == 200


def test_blank_text_is_rejected_everywhere(registered):
    client, tokens = registered
    h = auth_header(tokens)
    blank = "     "
    assert client.post("/medicines", headers=h, json={"name": blank, "times": ["08:00"]}).status_code == 422
    assert client.post("/issues", headers=h, json={"subject": blank, "message": "hello there"}).status_code == 422
    assert client.post("/family", headers=h, json={"full_name": blank, "relation": "mother"}).status_code == 422
    assert client.put("/donors/me", headers=h, json={"blood_group": "A+", "city": blank,
                                                      "phone": "03001234567"}).status_code == 422
    assert client.post("/blood-requests", headers=h, json={"blood_group": "A+", "city": "Lahore", "hospital": blank,
                                                          "contact_phone": "03001234567"}).status_code == 422


def test_vitals_and_doses_cannot_be_in_the_future(registered):
    client, tokens = registered
    h = auth_header(tokens)
    assert client.post("/vitals", headers=h, json={"kind": "bp", "value": 80, "value2": 120}).status_code == 422
    assert client.post("/vitals", headers=h, json={"kind": "weight", "value": 70,
                                                   "at": "2099-01-01T00:00:00Z"}).status_code == 422
    med = client.post("/medicines", headers=h, json={"name": "Panadol", "times": ["08:00"]}).json()
    r = client.post(f"/medicines/{med['id']}/intake", headers=h,
                    json={"time": "08:00", "status": "taken", "day": str(date.today() + timedelta(days=3))})
    assert r.status_code == 422


def test_new_password_must_differ(registered):
    client, tokens = registered
    h = auth_header(tokens)
    r = client.post("/auth/change-password", headers=h,
                    json={"current_password": "Secure123", "new_password": "Secure123"})
    assert r.status_code == 422
