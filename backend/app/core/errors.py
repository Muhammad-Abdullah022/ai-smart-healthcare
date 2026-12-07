"""One consistent error format for the whole API.

Every error response looks like:
    {"error": {"code": "invalid_credentials", "message": "Email or password is incorrect."}}
"""
from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse


class ApiError(Exception):
    def __init__(self, status_code: int, code: str, message: str):
        self.status_code = status_code
        self.code = code
        self.message = message


def _body(code: str, message: str, details=None) -> dict:
    error = {"code": code, "message": message}
    if details is not None:
        error["details"] = details
    return {"error": error}


def _label(loc) -> str:
    """("emergency_contacts", 0, "phone") -> "Emergency contact phone"."""
    words = [str(p) for p in loc if not isinstance(p, int)]
    if not words:
        return ""
    if len(words) > 1:
        words = [words[0].rstrip("s"), words[-1]]
    text = " ".join(w.replace("_", " ") for w in words).replace(" pkr", " (Rs)").replace(" cm", " (cm)")
    return text[:1].upper() + text[1:]


def _friendly(err: dict) -> str:
    """Turn pydantic's wording into short plain English for the app."""
    msg, ctx = err.get("msg", ""), err.get("ctx") or {}
    kind = err.get("type", "")
    if msg.startswith("Value error, "):
        return msg[len("Value error, "):]
    if kind == "missing":
        return "This is required."
    if kind == "string_too_short":
        return "This cannot be empty." if ctx.get("min_length", 1) <= 1 else f"Too short (at least {ctx['min_length']} characters)."
    if kind == "string_too_long":
        return f"Too long (at most {ctx.get('max_length')} characters)."
    if kind in ("greater_than_equal", "greater_than"):
        return f"Must be at least {ctx.get('ge', ctx.get('gt'))}."
    if kind in ("less_than_equal", "less_than"):
        return f"Must be at most {ctx.get('le', ctx.get('lt'))}."
    if kind == "string_pattern_mismatch":
        return "This doesn't look right. Please check it."
    if kind == "too_short":
        return "Please add at least one."
    if kind == "too_long":
        return f"Too many items (at most {ctx.get('max_length')})."
    if kind.startswith("date") or kind.startswith("datetime"):
        return "Please pick a valid date."
    return msg


def register_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def handle_api_error(_: Request, exc: ApiError):
        return JSONResponse(status_code=exc.status_code, content=_body(exc.code, exc.message))

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(_: Request, exc: RequestValidationError):
        details = [
            {"field": ".".join(str(p) for p in err["loc"][1:]), "label": _label(err["loc"][1:]),
             "message": _friendly(err)}
            for err in exc.errors()
        ]
        first = details[0] if details else None
        message = f"{first['label']}: {first['message']}" if first and first["label"] else "Some fields are invalid."
        return JSONResponse(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            content=_body("validation_error", message, details),
        )

    @app.exception_handler(Exception)
    async def handle_unexpected(request: Request, exc: Exception):
        # Full details go to the backend window and backend/logs/errors.log (never to the user).
        import traceback
        from datetime import datetime
        from pathlib import Path

        text = "".join(traceback.format_exception(type(exc), exc, exc.__traceback__))
        try:
            print(f"[ERROR] {request.method} {request.url.path}\n{text}")
        except UnicodeEncodeError:
            print(f"[ERROR] {request.method} {request.url.path} (see logs/errors.log)")
        try:
            log = Path(__file__).resolve().parents[2] / "logs" / "errors.log"
            log.parent.mkdir(exist_ok=True)
            with log.open("a", encoding="utf-8") as f:
                f.write(f"--- {datetime.now().isoformat()} {request.method} {request.url.path}\n{text}\n")
        except OSError:
            pass
        # Never leak internal details (or health data) in error messages.
        return JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content=_body("server_error", "Something went wrong. Please try again."),
        )
