# Symptom checker accuracy test

- `cases.csv` — 189 test patients (made by `make_cases.py`): 145 ordinary illnesses across 45 diseases
  and 44 emergencies, in English and Roman Urdu. 25 of them (IDs starting with H) are a **held-out** set,
  written after the emergency rules were improved and never used to tune them.
- `run_eval.py` — runs every case through the real app (same code, same AI, same safety rules) on a
  temporary in-memory database, answers the AI's follow-up questions like a patient, and scores:
  Top-1 / Top-3 accuracy, emergency recall and false alarms, and whether the right doctor is recommended.
- `results/` — Excel + JSON for each run.

Run: double-click `RUN\AI_ACCURACY_TEST.bat` (needs internet and the AI keys in `backend\.env`),
or `python eval/run_eval.py --offline` for the rule-based parts only.

The cases were written by the developer, not taken from real patient records, so the numbers show how the
system behaves on typical descriptions; they are not a clinical validation.
