"""Text embeddings for the RAG retrieval pipeline.

Uses Gemini's embedding model (text-embedding-004), which is on the
same free tier as the Gemini API key already configured for the rest
of the app — no new API key, no new paid service, no extra Python
dependency.
"""

import math
from typing import Any

import httpx

from app.core.config import get_settings
from app.services.gemini import GeminiUnavailableError

_EMBEDDING_MODEL = "text-embedding-004"
_EMBEDDING_API_BASE = "https://generativelanguage.googleapis.com/v1beta"


def embed_text(text: str, *, task_type: str = "RETRIEVAL_DOCUMENT") -> list[float]:
    """Embed a piece of text. task_type is 'RETRIEVAL_DOCUMENT' when
    embedding something to be stored, or 'RETRIEVAL_QUERY' when
    embedding a user's question at search time."""
    settings = get_settings()
    if settings.gemini_api_key is None:
        raise GeminiUnavailableError("GEMINI_API_KEY is not configured")

    url = f"{_EMBEDDING_API_BASE}/models/{_EMBEDDING_MODEL}:embedContent"
    headers = {
        "Content-Type": "application/json",
        "x-goog-api-key": settings.gemini_api_key.get_secret_value(),
    }
    payload: dict[str, Any] = {
        "model": f"models/{_EMBEDDING_MODEL}",
        "content": {"parts": [{"text": text}]},
        "taskType": task_type,
    }

    try:
        with httpx.Client(timeout=15.0) as client:
            response = client.post(url, headers=headers, json=payload)
    except httpx.HTTPError as error:
        raise GeminiUnavailableError("Embedding request failed") from error

    if response.status_code >= 400:
        raise GeminiUnavailableError(f"Embedding API returned HTTP {response.status_code}")

    try:
        body = response.json()
        values = body["embedding"]["values"]
    except (KeyError, TypeError) as error:
        raise GeminiUnavailableError("Embedding API returned an invalid response") from error

    if not isinstance(values, list) or not values:
        raise GeminiUnavailableError("Embedding API returned an empty vector")
    return [float(v) for v in values]


def cosine_similarity(a: list[float], b: list[float]) -> float:
    """Plain-Python cosine similarity — no numpy needed for the small
    number of records a single user will have."""
    if len(a) != len(b) or not a:
        return 0.0
    dot = sum(x * y for x, y in zip(a, b))
    norm_a = math.sqrt(sum(x * x for x in a))
    norm_b = math.sqrt(sum(y * y for y in b))
    if norm_a == 0 or norm_b == 0:
        return 0.0
    return dot / (norm_a * norm_b)