from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1.assistant import router as assistant_router
from app.api.v1.auth import router as auth_router
from app.api.v1.documents import router as documents_router
from app.api.v1.medications import router as medications_router
from app.api.v1.profile import router as profile_router
from app.api.v1.records import router as records_router
from app.api.v1.sync import router as sync_router
from app.core.config import get_settings

app = FastAPI(title="Tenaye Health Records API", version="0.1.0")
settings = get_settings()

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_allowed_origins,
    allow_origin_regex=settings.cors_allow_origin_regex,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)

app.include_router(auth_router, prefix="/api/v1")
app.include_router(profile_router, prefix="/api/v1")
app.include_router(documents_router, prefix="/api/v1")
app.include_router(records_router, prefix="/api/v1")
app.include_router(medications_router, prefix="/api/v1")
app.include_router(sync_router, prefix="/api/v1")
app.include_router(assistant_router, prefix="/api/v1")


@app.get("/health", tags=["health"])
def health_check() -> dict[str, str]:
    return {"status": "ok"}