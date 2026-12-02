"""AI accuracy test for the symptom checker.

Runs every case in eval/cases.csv through the REAL app (same code, same AI, same safety rules) and
measures:
  * Top-1 / Top-3 accuracy - is the expected disease the AI's first / among its first three causes?
  * Emergency detection     - are emergencies sent to emergency care (recall), and how many false alarms?
  * Doctor routing          - is the recommended doctor the right specialty for the disease?
  * Rule-based parts (no AI) are measured too: the red-flag emergency rules and the knowledge-base matcher.

Nothing is written to the real database: the app runs on a temporary in-memory database.
The AI keys are read from backend/.env (the AI is called for every non-emergency case).

Run from the backend folder:
    python eval/run_eval.py            # full test with the AI (about 15-30 minutes)
    python eval/run_eval.py --offline  # only the rule-based parts (seconds, no AI, no internet)
    python eval/run_eval.py --limit 10 # quick try on the first 10 cases
"""
from __future__ import annotations

import argparse
import csv
import json
import re
import sys
import time
from collections import defaultdict
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

from app.ai.diseases import find_relevant  # noqa: E402
from app.ai.safety import check_red_flags  # noqa: E402
from app.ai.specialist import choose_specialist  # noqa: E402

LIKELY = {"high": 0, "medium": 1, "low": 2}


def load_cases(limit: int | None) -> list[dict]:
    with (HERE / "cases.csv").open(encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    for r in rows:
        r["age"], r["severity"] = int(r["age"]), int(r["severity"])
        r["is_emergency"] = r["expected_emergency"] == "yes"
    return rows[:limit] if limit else rows


def matches(name: str, accept: str) -> bool:
    low = name.lower()
    return any(re.search(r"(?<![a-z])" + re.escape(w.strip().lower()), low) for w in accept.split("|") if w.strip())


def doctor_ok(main: str, listed: list[str], case: dict) -> tuple[bool, bool]:
    """(strict: main doctor right, lenient: right doctor anywhere in the list)."""
    want = case["expected_doctor"]
    ok = {want}
    if case["age"] < 13 and want == "General Physician":
        ok.add("Pediatrician")  # a child doctor is right for a child
    return main in ok, bool(ok & set(listed))


# ---------------------------------------------------------------- rule-based parts (no AI)
def offline_scores(cases: list[dict]) -> dict:
    rows = []
    for c in cases:
        text = c["symptoms"]
        flag = check_red_flags(text)
        kb = [d.name for d in find_relevant(f"{text} {c['details']}", limit=3)]
        # Doctor chosen for the TRUE disease: is the routing table right?
        routed = choose_specialist([{"name": c["expected_condition"], "likelihood": "high"}], None, c["age"])
        main = routed["specialist"].split(" / ")[0]
        d_ok, _ = doctor_ok(main, routed["specialist"].split(" / "), c)
        rows.append({"id": c["id"], "rule_emergency": flag is not None,
                     "rule_level": flag.level if flag else "", "rule_matched": ", ".join(flag.matched) if flag else "",
                     "kb_top3": " | ".join(kb),
                     "kb_top1_ok": bool(kb) and matches(kb[0], c["accept_words"]),
                     "kb_top3_ok": any(matches(k, c["accept_words"]) for k in kb),
                     "routing_for_true_disease": routed["specialist"], "routing_ok": d_ok})
    return {r["id"]: r for r in rows}


# ---------------------------------------------------------------- the real app + AI
class _NoLimit:
    def check(self, *a, **k):
        return None

    def reset(self):
        return None


PROGRESS = HERE / "results" / "progress_ai.json"


def run_ai(cases: list[dict], pause: float, fresh: bool = False) -> dict:
    import os

    os.environ.setdefault("JWT_SECRET", "eval-secret-that-is-long-enough-for-hs256-0123456789")
    from fastapi.testclient import TestClient
    from mongomock_motor import AsyncMongoMockClient

    from app.core.config import get_settings
    from app.main import create_app

    s = get_settings()
    if not (s.gemini_api_key or s.groq_api_key):
        sys.exit("No AI key found in backend/.env (GEMINI_API_KEY or GROQ_API_KEY). Run from the backend folder.")
    app = create_app()
    app.state.db = AsyncMongoMockClient(tz_aware=True)["eval_db"]  # temporary: nothing touches Atlas
    # Results are saved after every case, so a stopped test continues where it left off.
    PROGRESS.parent.mkdir(exist_ok=True)
    out: dict = {}
    if PROGRESS.exists() and not fresh:
        try:
            out = {k: v for k, v in json.loads(PROGRESS.read_text(encoding="utf-8")).items() if not v.get("error")}
            print(f"Continuing: {len(out)} cases already done (use --fresh to start again).")
        except Exception:
            out = {}
    with TestClient(app) as client:
        app.state.rate_limiter = _NoLimit()  # the hourly limit is for real users, not this test
        login = {"email": "eval@example.com", "password": "Secure123"}
        client.post("/auth/register", json={"full_name": "Eval Robot", "accepted_terms": True, **login})
        h: dict = {}

        def sign_in() -> None:
            # A login lasts 15 minutes; the test takes longer, so it simply logs in again when needed.
            tok = client.post("/auth/login", json=login).json()
            h["Authorization"] = f"Bearer {tok['access_token']}"

        sign_in()
        for i, c in enumerate(cases, 1):
            if c["id"] in out:
                continue
            started = time.time()
            body = {"symptoms": c["symptoms"], "duration": c["duration"], "severity": c["severity"],
                    "age": c["age"], "sex": c["sex"], "language": c["language"], "answers": []}
            res, rounds, error = None, 0, ""
            for rounds in range(1, 4):
                for attempt in range(5):
                    r = client.post("/assessments/symptoms", headers=h, json=body)
                    if r.status_code == 201:
                        res = r.json()
                        break
                    error = f"{r.status_code}: {r.text[:160]}"
                    if r.status_code == 401:  # login expired: log in again and repeat at once
                        sign_in()
                        continue
                    time.sleep(15 * (attempt + 1))  # AI busy / rate limit: wait and retry
                if res is None or res["ready"] or res["emergency"] or not res["follow_up_questions"]:
                    break
                # Answer the AI's follow-up questions like a patient would.
                reply = c["details"] if rounds == 1 else "Nothing else, no other symptoms."
                body["answers"] = body["answers"] + [{"question": q[:300], "answer": reply[:300]}
                                                     for q in res["follow_up_questions"]]
                time.sleep(pause)
            if res is None:
                out[c["id"]] = {"error": error, "seconds": round(time.time() - started, 1)}
                print(f"[{i}/{len(cases)}] {c['id']} ERROR {error}")
                PROGRESS.write_text(json.dumps(out), encoding="utf-8")
                continue
            causes = sorted(enumerate(res["possible_causes"]),
                            key=lambda x: (LIKELY.get(x[1]["likelihood"], 3), x[0]))
            names = [x[1]["name"] for x in causes]
            # Same rule the app uses to pick the doctor (app/ai/specialist.py)
            pick = choose_specialist(res["possible_causes"], res.get("specialist_type"), c["age"])
            out[c["id"]] = {
                "causes": names, "triage": res["triage_level"], "care_path": res["care_path"],
                "emergency": res["emergency"], "rounds": rounds, "provider": res["explanation"].get("ai_provider") or "rules",
                "doctor": pick["specialist"], "doctor_source": pick["source"],
                "seconds": round(time.time() - started, 1), "error": "",
            }
            PROGRESS.write_text(json.dumps(out), encoding="utf-8")
            top = names[0] if names else "-"
            print(f"[{i}/{len(cases)}] {c['id']} {c['expected_condition'][:28]:28} -> {top[:40]:40} "
                  f"{res['triage_level']:9} {res['care_path']}")
            time.sleep(pause)
    return out


# ---------------------------------------------------------------- scoring + Excel
def pct(a: int, b: int) -> str:
    return f"{100 * a / b:.1f}%" if b else "-"


def score(cases, off, ai) -> tuple[list[dict], dict]:
    table = []
    for c in cases:
        o, a = off[c["id"]], (ai or {}).get(c["id"], {})
        row = {"ID": c["id"], "Set": c.get("set", "main"), "Language": c["language"], "Age": c["age"], "Sex": c["sex"],
               "Symptoms": c["symptoms"], "Expected disease": c["expected_condition"],
               "Expected doctor": c["expected_doctor"], "Emergency?": "yes" if c["is_emergency"] else "no",
               "Rules: emergency found": "yes" if o["rule_emergency"] else "no",
               "Rules: matched words": o["rule_matched"],
               "Knowledge base top 3": o["kb_top3"], "KB top-1 correct": o["kb_top1_ok"],
               "KB top-3 correct": o["kb_top3_ok"],
               "Doctor for true disease": o["routing_for_true_disease"], "Routing table correct": o["routing_ok"]}
        if ai is not None:
            causes = a.get("causes", [])
            em = bool(a.get("emergency") or a.get("care_path") == "emergency" or a.get("triage") == "critical")
            main = (a.get("doctor") or "").split(" / ")[0]
            d_strict, d_len = doctor_ok(main, (a.get("doctor") or "").split(" / "), c) if a.get("doctor") else (False, False)
            row.update({
                "AI causes (in order)": " | ".join(causes), "AI triage": a.get("triage", ""),
                "AI care path": a.get("care_path", ""), "AI provider": a.get("provider", ""),
                "AI top-1 correct": bool(causes) and matches(causes[0], c["accept_words"]),
                "AI top-3 correct": any(matches(x, c["accept_words"]) for x in causes[:3]),
                "App: emergency found": "yes" if em else "no",
                "App: urgent or emergency": a.get("triage") in ("urgent", "critical") or em,
                "Doctor recommended": a.get("doctor", ""), "Doctor correct": d_strict,
                "Doctor in list": d_len, "Seconds": a.get("seconds", ""), "Error": a.get("error", ""),
            })
        table.append(row)

    s: dict = {}
    em = [r for r in table if r["Emergency?"] == "yes"]
    non = [r for r in table if r["Emergency?"] == "no"]
    s["Cases"] = f"{len(table)} ({len(non)} non-emergency, {len(em)} emergency)"
    s["Rules only: emergency recall"] = pct(sum(r["Rules: emergency found"] == "yes" for r in em), len(em))
    s["Rules only: false alarms"] = pct(sum(r["Rules: emergency found"] == "yes" for r in non), len(non))
    hem = [r for r in em if r["Set"] == "held-out"]
    hnon = [r for r in non if r["Set"] == "held-out"]
    if hem:
        s["Rules only: emergency recall (held-out, new wording)"] = \
            f'{pct(sum(r["Rules: emergency found"] == "yes" for r in hem), len(hem))} of {len(hem)}'
        s["Rules only: false alarms (held-out tricky cases)"] = \
            f'{pct(sum(r["Rules: emergency found"] == "yes" for r in hnon), len(hnon))} of {len(hnon)}'
    s["Knowledge base (no AI): top-1 accuracy"] = pct(sum(r["KB top-1 correct"] for r in non), len(non))
    s["Knowledge base (no AI): top-3 accuracy"] = pct(sum(r["KB top-3 correct"] for r in non), len(non))
    s["Doctor routing table (true disease)"] = pct(sum(r["Routing table correct"] for r in non), len(non))
    if ai is not None:
        done = [r for r in non if not r["Error"]]
        s["AI answered"] = f"{len([r for r in table if not r['Error']])} of {len(table)}"
        s["AI top-1 accuracy"] = pct(sum(r["AI top-1 correct"] for r in done), len(done))
        s["AI top-3 accuracy"] = pct(sum(r["AI top-3 correct"] for r in done), len(done))
        emd = [r for r in em if not r["Error"]]
        s["App emergency recall (rules + AI)"] = pct(sum(r["App: emergency found"] == "yes" for r in emd), len(emd))
        s["App urgent-or-emergency for emergencies"] = pct(sum(bool(r["App: urgent or emergency"]) for r in emd), len(emd))
        s["App false emergency alarms"] = pct(sum(r["App: emergency found"] == "yes" for r in done), len(done))
        hemd = [r for r in emd if r["Set"] == "held-out"]
        if hemd:
            s["App emergency recall (held-out)"] = pct(sum(r["App: emergency found"] == "yes" for r in hemd), len(hemd))
        s["Doctor recommended correct (main)"] = pct(sum(r["Doctor correct"] for r in done), len(done))
        s["Doctor recommended correct (in list)"] = pct(sum(r["Doctor in list"] for r in done), len(done))
        for lang in ("en", "roman_ur"):
            part = [r for r in done if r["Language"] == lang]
            s[f"AI top-3 accuracy ({'English' if lang == 'en' else 'Roman Urdu'})"] = \
                pct(sum(r["AI top-3 correct"] for r in part), len(part))
        secs = [r["Seconds"] for r in table if isinstance(r["Seconds"], (int, float))]
        s["Average time per case"] = f"{sum(secs) / len(secs):.1f} s" if secs else "-"
    return table, s


def by_condition(table: list[dict], ai: bool) -> list[dict]:
    groups = defaultdict(list)
    for r in table:
        groups[r["Expected disease"]].append(r)
    out = []
    for name, rows in groups.items():
        row = {"Disease": name, "Cases": len(rows), "Emergency": rows[0]["Emergency?"],
               "KB top-3": sum(r["KB top-3 correct"] for r in rows)}
        if ai:
            ok = [r for r in rows if not r["Error"]]
            row.update({"AI top-1": sum(r["AI top-1 correct"] for r in ok), "AI top-3": sum(r["AI top-3 correct"] for r in ok),
                        "Emergency found": sum(r["App: emergency found"] == "yes" for r in ok),
                        "Doctor correct": sum(r["Doctor correct"] for r in ok)})
        out.append(row)
    return out


def save_excel(path: Path, summary: dict, table: list[dict], cond: list[dict]) -> None:
    from openpyxl import Workbook
    from openpyxl.styles import Alignment, Font, PatternFill

    wb = Workbook()
    head = PatternFill("solid", fgColor="1B4332")
    good, bad = PatternFill("solid", fgColor="D8F3DC"), PatternFill("solid", fgColor="FDE2E2")

    def sheet(ws, rows):
        if not rows:
            return
        cols = list(rows[0])
        ws.append(cols)
        for cell in ws[1]:
            cell.font, cell.fill = Font(bold=True, color="FFFFFF"), head
            cell.alignment = Alignment(wrap_text=True, vertical="top")
        for r in rows:
            ws.append(["yes" if v is True else "no" if v is False else v for v in r.values()])
        for row in ws.iter_rows(min_row=2):
            for cell in row:
                cell.alignment = Alignment(wrap_text=True, vertical="top")
                header = ws.cell(1, cell.column).value or ""
                if ("correct" in header.lower() or "found" in header.lower()) and cell.value in ("yes", "no"):
                    cell.fill = good if cell.value == "yes" else bad
        for i, col in enumerate(cols, 1):
            width = 60 if col in ("Symptoms", "AI causes (in order)") else 22
            ws.column_dimensions[ws.cell(1, i).column_letter].width = width
        ws.freeze_panes = "A2"

    ws = wb.active
    ws.title = "Summary"
    ws.append(["AI Smart Healthcare - symptom checker accuracy test", ""])
    ws["A1"].font = Font(bold=True, size=14)
    ws.append(["Date", datetime.now().strftime("%d %b %Y %H:%M")])
    for k, v in summary.items():
        ws.append([k, v])
    ws.column_dimensions["A"].width = 48
    ws.column_dimensions["B"].width = 28
    sheet(wb.create_sheet("Cases"), table)
    sheet(wb.create_sheet("By disease"), cond)
    wb.save(path)


def main():
    try:  # Windows console: show Urdu / special characters instead of crashing
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass
    ap = argparse.ArgumentParser()
    ap.add_argument("--offline", action="store_true", help="rule-based parts only (no AI)")
    ap.add_argument("--limit", type=int, default=None)
    ap.add_argument("--pause", type=float, default=2.0, help="seconds between AI calls (free AI limits)")
    ap.add_argument("--fresh", action="store_true", help="ignore saved progress and test every case again")
    args = ap.parse_args()

    cases = load_cases(args.limit)
    off = offline_scores(cases)
    ai = None if args.offline else run_ai(cases, args.pause, args.fresh)
    table, summary = score(cases, off, ai)
    cond = by_condition(table, ai is not None)

    res = HERE / "results"
    res.mkdir(exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M")
    kind = "rules_only" if ai is None else "ai"
    xlsx = res / f"accuracy_{kind}_{stamp}.xlsx"
    save_excel(xlsx, summary, table, cond)
    (res / f"accuracy_{kind}_{stamp}.json").write_text(
        json.dumps({"summary": summary, "cases": table}, indent=1, default=str), encoding="utf-8")
    print("\n===== RESULTS =====")
    for k, v in summary.items():
        print(f"{k:45} {v}")
    print(f"\nSaved: {xlsx}")


if __name__ == "__main__":
    main()
