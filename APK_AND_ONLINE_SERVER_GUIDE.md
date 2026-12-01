# Make the APK (app + online backend)

The phone app (APK) talks to the backend **online** on Render.com (free). Your secret keys stay on
Render, never inside the APK. MongoDB Atlas stays your database.

## Part 1 — Put the backend online (one time, ~15 minutes)

1. **MongoDB Atlas → Network Access → Add IP Address → "Allow access from anywhere" (0.0.0.0/0).**
   Render's address changes, so Atlas must accept any address (your password still protects it).
2. Double-click **`RUN\SAVE_AND_PUSH.bat`**. It saves every change and uploads the code to
   GitHub (`.env` and the Excel login files are never uploaded).
3. Open **https://render.com** → sign up with your **GitHub** account.
4. **New → Blueprint** → choose the repo `ai-smart-healthcare` → Render reads `render.yaml`.
5. It asks for the secret values. Copy each one from `backend\.env`:
   `MONGODB_URI`, `MONGODB_DB`, `GEMINI_API_KEY`, `GROQ_API_KEY`, `XAI_API_KEY`, `UPLIFTAI_API_KEY`,
   `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM` (leave empty the ones you don't use).
6. Click **Apply**. Wait for **"Live"** (5–10 min). Your address looks like
   `https://ai-smart-healthcare-api.onrender.com`.
7. Check it: open `<your address>/health` in Chrome → it shows `{"status":"ok", ...}`.

## Part 2 — Build the APK

1. Double-click **`RUN\BUILD_APK.bat`**. The first time it asks for the Render address — paste it.
2. Wait 3–8 minutes. The APK is saved as **`AI_Smart_Healthcare.apk`** in the project folder.
   (If a phone is connected by USB with USB debugging on, it is installed directly.)
3. Send the APK to any phone (WhatsApp, USB, Google Drive) → open → allow "Install unknown apps".

## Good to know

- **Free server sleeps** after 15 minutes with no use. The first open after that takes ~30–60 seconds
  (the app waits for it). To keep it awake for your viva, make a free monitor at
  **https://uptimerobot.com** that opens `<your address>/health` every 5 minutes.
  While asleep, the server's own timers (refill / vaccine reminders) don't run; the phone's medicine
  alarms still ring because they are on the phone.
- **Users log in again once** — the online server has its own new login secret.
- **Update the online backend later:** run `RUN\SAVE_AND_PUSH.bat` — Render updates itself.
- **Update the app later:** run `RUN\BUILD_APK.bat` again and reinstall (data stays — it's online).
- **Still want to use the laptop backend?** In the app: login screen → "Server address" →
  type the laptop's address. Clear it to go back to the online server.
- The APK is signed with the debug key — fine for installing and the viva, not for the Play Store.
