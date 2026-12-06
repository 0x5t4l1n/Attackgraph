"""Same-origin, single-user ASGI entry point for the browser image."""

import os
from pathlib import Path

from fastapi import Request
from starlette.exceptions import HTTPException
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles

from backend.api.main import app

STATIC_DIR = Path(os.environ.get("ATTACKGRAPH_STATIC_DIR", "/app/frontend"))
LOCAL_HOSTS = {"localhost:8000", "127.0.0.1:8000"}
SAFE_METHODS = {"GET", "HEAD"}


@app.middleware("http")
async def enforce_local_browser(request: Request, call_next):
    host = request.headers.get("host", "").lower()
    if host not in LOCAL_HOSTS:
        return JSONResponse({"detail": "Invalid Host header"}, status_code=400)
    origin = request.headers.get("origin")
    if origin is not None and origin != f"http://{host}":
        return JSONResponse({"detail": "Cross-origin requests are blocked"}, status_code=403)
    if request.method not in SAFE_METHODS and request.headers.get("x-attackgraph-local") != "1":
        return JSONResponse({"detail": "Local request header required"}, status_code=403)
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Content-Security-Policy"] = (
        "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
        "img-src 'self' data: blob:; object-src 'none'; base-uri 'none'; "
        "frame-ancestors 'self'; form-action 'self'"
    )
    return response


class BrowserFiles(StaticFiles):
    async def get_response(self, path, scope):
        try:
            return await super().get_response(path, scope)
        except HTTPException as exc:
            if (
                exc.status_code != 404
                or path == "api"
                or path.startswith(("api/", "assets/"))
                or "text/html" not in Request(scope).headers.get("accept", "")
            ):
                raise
            return await super().get_response("index.html", scope)


app.mount("/", BrowserFiles(directory=STATIC_DIR, html=True), name="browser")
