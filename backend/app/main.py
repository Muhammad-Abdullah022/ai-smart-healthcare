"""Entry point of the backend.

Run locally with:
    uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
Then open http://localhost:8000/docs to try the API.
"""
from pathlib import Path
import asyncio
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware

from app.core.config import get_settings
from app.core.errors import register_error_handlers
from app.db.mongo import create_client, ensure_indexes
from app.labs.loader import ensure_lab_data
from app.doctors import ensure_doctor_data
from app.pharmacy import ensure_pharmacy_data
from app.core.rate_limit import RateLimiter
from app import realtime
from app import jobs
from app.routers import donors, family, vaccines, voice_command
from app.routers import admin, assessments, assistant, auth, companion, consents, consultations, doctors, issues, voice, entries, labs, drugs, health_record, medicines, mental, notifications, prescriptions, profile, reports, sos


async def _import_data(db) -> None:
    from app.doctor_logins import run_doctor_login_job

    from app.medicine_prices import ensure_price_data

    for step in (ensure_lab_data, ensure_doctor_data, ensure_pharmacy_data, ensure_price_data, run_doctor_login_job):
        try:
            await step(db)
        except Exception as exc:  # keep the server running; the import is retried at the next start
            print(f"[data import] {step.__name__} failed: {exc!r}")


@asynccontextmanager
async def lifespan(app: FastAPI):
    settings = get_settings()
    client = None
    # Tests put a fake database on app.state before starting, so we skip connecting.
    testing = hasattr(app.state, "db")
    if not testing:
        if settings.use_memory_db:
            # Development only: an in-memory database, emptied on every restart.
            from mongomock_motor import AsyncMongoMockClient

            print("WARNING: USE_MEMORY_DB=true -> data is NOT saved. Use MongoDB Atlas for real data.")
            app.state.db = AsyncMongoMockClient(tz_aware=True)[settings.mongodb_db]
        elif not settings.mongodb_uri:
            raise RuntimeError("Set MONGODB_URI in backend/.env, or USE_MEMORY_DB=true for a quick local test.")
        else:
            client = create_client(settings.mongodb_uri)
            app.state.db = client[settings.mongodb_db]
    await ensure_indexes(app.state.db)
    if testing:
        await ensure_lab_data(app.state.db)
        await ensure_doctor_data(app.state.db)
        await ensure_pharmacy_data(app.state.db)
    else:
        # Importing lab/doctor data can take a minute on a slow connection (only when the CSV files
        # change), so it runs in the background and the server answers right away.
        app.state.import_task = asyncio.create_task(_import_data(app.state.db))
        # Refill alerts, vaccination reminders and the Sunday health summary.
        app.state.job_task = asyncio.create_task(jobs.job_loop(app.state.db))
    yield
    if client is not None:
        client.close()


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(title=settings.app_name, version="0.1.0", lifespan=lifespan)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origin_list,
        allow_origin_regex=settings.cors_origin_regex or None,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    # Compress answers bigger than 1 KB (lab and doctor lists shrink ~5x): much faster on mobile data.
    app.add_middleware(GZipMiddleware, minimum_size=1024)
    app.state.rate_limiter = RateLimiter()
    register_error_handlers(app)
    app.include_router(auth.router)
    app.include_router(profile.router)
    app.include_router(assessments.router)
    app.include_router(consents.router)
    app.include_router(notifications.router)
    app.include_router(admin.router)
    app.include_router(mental.router)
    app.include_router(medicines.router)
    app.include_router(sos.router)
    app.include_router(entries.router)
    app.include_router(reports.router)
    app.include_router(assistant.router)
    app.include_router(labs.router)
    app.include_router(companion.router)
    app.include_router(doctors.router)
    app.include_router(voice.router)
    app.include_router(prescriptions.router)
    app.include_router(drugs.router)
    app.include_router(health_record.router)
    app.include_router(consultations.router)
    app.include_router(issues.router)
    app.include_router(vaccines.router)
    app.include_router(donors.router)
    app.include_router(family.router)
    app.include_router(jobs.router)
    app.include_router(voice_command.router)
    app.include_router(realtime.router)

    @app.get("/health", tags=["system"])
    async def health():
        return {"status": "ok", "version": "2026-11-27a"}

    # Local testing only: if the web app was built (START_FRONTEND option 3 or
    # `flutter build web`), serve it at http://localhost:8000/ so the app and the
    # API share one address. The cloud server has no build folder, so nothing changes there.
    web_dir = Path(__file__).resolve().parents[2] / "frontend" / "build" / "web"
    if (web_dir / "index.html").exists() and (web_dir / "main.dart.js").exists():
        from fastapi.staticfiles import StaticFiles
        app.mount("/", StaticFiles(directory=web_dir, html=True), name="web")

    return app


app = create_app()
