"""Child vaccination: every case of adding a child and marking vaccines (A to Z)."""
from datetime import date, timedelta

from tests.conftest import auth_header


def _add(client, h, **kw):
    body = {"name": "Ayaan", "date_of_birth": (date.today() - timedelta(days=100)).isoformat(), **kw}
    return client.post("/children", headers=h, json=body)


def test_add_child_all_valid_inputs(registered):
    client, tokens = registered
    h = auth_header(tokens)
    for g in ("male", "female", "other", ""):
        r = _add(client, h, name=f"Kid {g or 'none'}", gender=g)
        assert r.status_code == 201, r.text
        assert r.json()["gender"] == g and r.json()["total"] == 19
    # Born today, and gender left out entirely
    r = client.post("/children", headers=h, json={"name": "Newborn", "date_of_birth": date.today().isoformat()})
    assert r.status_code == 201, r.text
    assert r.json()["overdue"] == 0 and r.json()["next"]["key"] == "bcg"
    # 17 years old is still allowed
    r = _add(client, h, name="Teen", date_of_birth=(date.today() - timedelta(days=365 * 17)).isoformat())
    assert r.status_code == 201
    kids = client.get("/children", headers=h).json()
    assert len(kids) == 6
    assert kids[0]["name"] == "Newborn"  # youngest first


def test_add_child_invalid_inputs(registered):
    client, tokens = registered
    h = auth_header(tokens)
    assert _add(client, h, name="").status_code == 422
    assert _add(client, h, name="    ").status_code == 422
    assert _add(client, h, name="x" * 61).status_code == 422
    assert _add(client, h, gender="boy").status_code == 422
    assert _add(client, h, date_of_birth="2099-01-01").status_code == 422
    assert _add(client, h, date_of_birth=(date.today() - timedelta(days=365 * 19)).isoformat()).status_code == 422
    assert _add(client, h, date_of_birth="not-a-date").status_code == 422
    assert client.post("/children", headers=h, json={"name": "No dob"}).status_code == 422
    assert client.post("/children", json={"name": "A", "date_of_birth": "2025-01-01"}).status_code == 401
    assert client.get("/children", headers=h).json() == []


def test_name_is_cleaned_and_double_tap_is_blocked(registered):
    client, tokens = registered
    h = auth_header(tokens)
    r = _add(client, h, name="  Ali   Khan ")
    assert r.status_code == 201 and r.json()["name"] == "Ali Khan"
    again = _add(client, h, name="ali khan")
    assert again.status_code == 409 and "already added" in again.json()["error"]["message"]
    # Twins: same birthday, different names
    assert _add(client, h, name="Sara Khan").status_code == 201
    # Same name, different birthday is fine too
    assert _add(client, h, name="Ali Khan", date_of_birth=date.today().isoformat()).status_code == 201
    # Regex characters in a name are treated as plain text
    assert _add(client, h, name="A.*").status_code == 201
    assert _add(client, h, name="AB").status_code == 201


def test_limit_of_12_children(registered):
    client, tokens = registered
    h = auth_header(tokens)
    for i in range(12):
        assert _add(client, h, name=f"Child {i}").status_code == 201
    r = _add(client, h, name="Child 13")
    assert r.status_code == 409 and r.json()["error"]["code"] == "too_many"


def test_mark_and_unmark_vaccines(registered):
    client, tokens = registered
    h = auth_header(tokens)
    dob = date.today() - timedelta(days=100)
    c = _add(client, h, date_of_birth=dob.isoformat()).json()
    cid = c["id"]
    assert c["overdue"] == 11  # birth, 6 and 10 week doses
    r = client.post(f"/children/{cid}/vaccines/bcg", headers=h, json={"given_on": dob.isoformat()})
    assert r.status_code == 200 and r.json()["given"] == 1
    bcg = next(d for d in r.json()["doses"] if d["key"] == "bcg")
    assert bcg["status"] == "given" and bcg["given_on"] == dob.isoformat()
    # Given today (no date sent) and given "tomorrow" (phone ahead of server time zone)
    assert client.post(f"/children/{cid}/vaccines/opv0", headers=h, json={}).json()["given"] == 2
    tomorrow = (date.today() + timedelta(days=1)).isoformat()
    assert client.post(f"/children/{cid}/vaccines/hepb0", headers=h, json={"given_on": tomorrow}).status_code == 200
    # Invalid dates
    future = (date.today() + timedelta(days=5)).isoformat()
    assert client.post(f"/children/{cid}/vaccines/penta1", headers=h, json={"given_on": future}).status_code == 422
    before = (dob - timedelta(days=1)).isoformat()
    r = client.post(f"/children/{cid}/vaccines/penta1", headers=h, json={"given_on": before})
    assert r.status_code == 422 and r.json()["error"]["code"] == "before_birth"
    # Unknown vaccine / child
    assert client.post(f"/children/{cid}/vaccines/xyz", headers=h, json={}).status_code == 404
    assert client.delete(f"/children/{cid}/vaccines/xyz", headers=h).status_code == 404
    assert client.post("/children/000000000000000000000000/vaccines/bcg", headers=h, json={}).status_code == 404
    assert client.post("/children/bad-id/vaccines/bcg", headers=h, json={}).status_code == 404
    # Undo
    r = client.delete(f"/children/{cid}/vaccines/bcg", headers=h)
    assert r.status_code == 200 and r.json()["given"] == 2
    listed = client.get("/children", headers=h).json()[0]
    assert listed["given"] == 2


def test_delete_child_and_privacy(registered):
    client, tokens = registered
    h = auth_header(tokens)
    cid = _add(client, h).json()["id"]
    other = client.post("/auth/register", json={"full_name": "Other Parent", "email": "other@example.com",
                                                "password": "Secure123", "accepted_terms": True}).json()
    h2 = auth_header(other)
    assert client.get("/children", headers=h2).json() == []
    assert client.post(f"/children/{cid}/vaccines/bcg", headers=h2, json={}).status_code == 404
    assert client.delete(f"/children/{cid}", headers=h2).status_code == 404
    assert client.delete(f"/children/{cid}", headers=h).status_code == 204
    assert client.get("/children", headers=h).json() == []
    assert client.delete(f"/children/{cid}", headers=h).status_code == 404


def test_children_shared_across_family_profiles(registered):
    client, tokens = registered
    h = auth_header(tokens)
    member = client.post("/family", headers=h, json={"full_name": "Ammi Jan", "relation": "mother"}).json()
    switched = client.post(f"/family/{member['id']}/switch", headers=h).json()
    hm = auth_header(switched)
    # Added while on the mother's profile -> visible on the main profile too, and the reverse
    assert _add(client, hm, name="From Ammi").status_code == 201
    assert _add(client, h, name="From Main").status_code == 201
    names_main = {c["name"] for c in client.get("/children", headers=h).json()}
    names_member = {c["name"] for c in client.get("/children", headers=hm).json()}
    assert names_main == names_member == {"From Ammi", "From Main"}
    cid = next(c["id"] for c in client.get("/children", headers=h).json() if c["name"] == "From Ammi")
    assert client.post(f"/children/{cid}/vaccines/bcg", headers=h, json={}).status_code == 200


def test_voice_command_sees_children(registered):
    client, tokens = registered
    h = auth_header(tokens)
    _add(client, h, name="Zara")
    r = client.post("/assistant/voice-command", headers=h, json={"text": "next vaccine", "language": "en"})
    assert r.status_code == 200, r.text
    assert "Zara" in r.json()["reply"]


def test_vaccine_cannot_be_marked_before_its_time(registered):
    client, tokens = registered
    h = auth_header(tokens)
    born = date.today()
    cid = _add(client, h, name="Newborn", date_of_birth=born.isoformat()).json()["id"]
    # Birth doses: fine today
    assert client.post(f"/children/{cid}/vaccines/bcg", headers=h, json={}).status_code == 200
    # 6-week dose for a baby born today: refused
    r = client.post(f"/children/{cid}/vaccines/penta1", headers=h, json={})
    assert r.status_code == 422 and r.json()["error"]["code"] == "too_early"
    # Older child: a dose 3 days before its due date is fine (grace), 5 days before is not
    dob = date.today() - timedelta(days=60)
    cid2 = _add(client, h, name="Older", date_of_birth=dob.isoformat()).json()["id"]
    ok = (dob + timedelta(days=42 - 3)).isoformat()
    early = (dob + timedelta(days=42 - 5)).isoformat()
    assert client.post(f"/children/{cid2}/vaccines/opv1", headers=h, json={"given_on": ok}).status_code == 200
    r = client.post(f"/children/{cid2}/vaccines/pcv1", headers=h, json={"given_on": early})
    assert r.status_code == 422 and r.json()["error"]["code"] == "too_early"
