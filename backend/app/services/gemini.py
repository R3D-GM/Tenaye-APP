import json
from dataclasses import dataclass
from typing import Any

import httpx

from app.core.config import get_settings

GEMINI_API_BASE = "https://generativelanguage.googleapis.com/v1beta"


@dataclass(frozen=True)
class GeminiExtraction:
    document_type: str
    data: dict[str, Any]


class GeminiUnavailableError(RuntimeError):
    pass


def _extract_json(text: str) -> dict[str, Any]:
    cleaned = text.strip()
    if cleaned.startswith("```"):
        lines = cleaned.splitlines()
        lines = [line for line in lines if not line.strip().startswith("```")]
        cleaned = "\n".join(lines).strip()

    parsed = json.loads(cleaned)
    if not isinstance(parsed, dict):
        raise TypeError("Gemini response must be a JSON object")
    return parsed


def extract_prescription_or_lab(raw_ocr_text: str) -> GeminiExtraction:
    settings = get_settings()
    if settings.gemini_api_key is None:
        raise GeminiUnavailableError("GEMINI_API_KEY is not configured")

    prompt = f"""
You convert OCR text from a medical document into strict JSON.
The document is either a prescription or a lab report.
Never diagnose, prescribe, calculate missing values, or invent facts.
Use null for fields that are missing or uncertain.
Preserve test names and values exactly where possible.
Return only JSON with this shape:
{{
  "document_type": "prescription|lab_report|unsupported",
  "hospital_name": null,
  "diagnosis_date": null,
  "medications": [],
  "lab_name": null,
  "sample_date": null,
  "laboratory": null,
  "test_results": []
}}
For medications, use: name, dosage, frequency, duration, instructions.
For test_results, use: test_name, value, unit, reference_range, status, uncertainty.

OCR text:
{raw_ocr_text}
"""

    url = f"{GEMINI_API_BASE}/models/{settings.gemini_model}:generateContent"
    headers = {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "x-goog-api-key": settings.gemini_api_key.get_secret_value(),
    }
    payload = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {
            "temperature": 0,
            "responseMimeType": "application/json",
        },
    }

    try:
        with httpx.Client(timeout=30.0) as client:
            response = client.post(url, headers=headers, json=payload)
    except httpx.TimeoutException as error:
        raise GeminiUnavailableError("Gemini request timed out") from error
    except httpx.HTTPError as error:
        raise GeminiUnavailableError("Gemini request failed") from error

    if response.status_code == 503:
        raise GeminiUnavailableError("Gemini is temporarily unavailable")
    if response.status_code >= 400:
        raise GeminiUnavailableError(f"Gemini returned HTTP {response.status_code}")

    try:
        body = response.json()
        content = body["candidates"][0]["content"]["parts"][0]["text"]
        parsed = _extract_json(content)
    except (KeyError, IndexError, TypeError, json.JSONDecodeError) as error:
        raise GeminiUnavailableError("Gemini returned invalid JSON") from error

    document_type = parsed.get("document_type")
    if document_type not in {"prescription", "lab_report", "unsupported"}:
        raise GeminiUnavailableError("Gemini returned an invalid document type")

    return GeminiExtraction(document_type=document_type, data=parsed)


def explain_confirmed_record(record_json: dict[str, Any], language: str) -> str:
    settings = get_settings()
    if settings.gemini_api_key is None:
        raise GeminiUnavailableError("GEMINI_API_KEY is not configured")

    if language not in {"en", "am"}:
        raise ValueError("language must be 'en' or 'am'")

    language_name = "English" if language == "en" else "simple Amharic"
    prompt = f"""
Explain this confirmed medical record in plain {language_name}.
Never diagnose, prescribe, invent missing information, or state that a result is normal or dangerous.
Clearly say uncertainty is possible and recommend consulting a qualified healthcare professional.
Keep the explanation short, respectful, and easy to read.
Return plain text only, with no markdown.

Confirmed record JSON:
{json.dumps(record_json, ensure_ascii=False)}
"""

    url = f"{GEMINI_API_BASE}/models/{settings.gemini_model}:generateContent"
    headers = {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "x-goog-api-key": settings.gemini_api_key.get_secret_value(),
    }
    payload = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"temperature": 0.2},
    }

    try:
        with httpx.Client(timeout=30.0) as client:
            response = client.post(url, headers=headers, json=payload)
    except httpx.TimeoutException as error:
        raise GeminiUnavailableError("Gemini request timed out") from error
    except httpx.HTTPError as error:
        raise GeminiUnavailableError("Gemini request failed") from error

    if response.status_code >= 400:
        raise GeminiUnavailableError(f"Gemini returned HTTP {response.status_code}")

    try:
        body = response.json()
        text = body["candidates"][0]["content"]["parts"][0]["text"]
    except (KeyError, IndexError, TypeError) as error:
        raise GeminiUnavailableError("Gemini returned an invalid response") from error

    if not isinstance(text, str) or not text.strip():
        raise GeminiUnavailableError("Gemini returned an empty explanation")
    return text.strip()


def answer_health_question(
    *,
    question: str,
    profile: dict[str, Any] | None,
    confirmed_records: list[dict[str, Any]],
    medications: list[dict[str, Any]],
    language: str = "auto",
    image_base64: str | None = None,
    image_mime_type: str | None = None,
) -> str:
    settings = get_settings()
    if settings.gemini_api_key is None:
        raise GeminiUnavailableError("GEMINI_API_KEY is not configured")

    language_instruction = (
        "Reply in simple Amharic."
        if language == "am"
        else (
            "Reply in plain English."
            if language == "en"
            else "Reply in the same language as the user's question (English or simple Amharic)."
        )
    )

    context_payload = {
        "health_profile": profile or {},
        "confirmed_medications": medications,
        "confirmed_records": confirmed_records,
    }

    prompt = f"""
You are Tenaye Assistant, a helpful, cautious health-records assistant.
{language_instruction}
Answer the user's question using ONLY the confirmed health profile, medications, confirmed records, and any attached photo below, plus general safe medication-literacy guidance.
Rules:
- Never diagnose a condition, prescribe or change dosages, or state that a lab result is normal or dangerous.
- If information is missing or unclear, say so clearly instead of guessing.
- Keep the answer clear, concise, and easy to read (plain text only, no markdown).
- Always remind the user to confirm medical decisions with a qualified doctor or pharmacist.

User's confirmed context JSON:
{json.dumps(context_payload, ensure_ascii=False)}

User question:
{question.strip()}
"""

    parts: list[dict[str, Any]] = [{"text": prompt}]
    if image_base64:
        parts.append(
            {
                "inlineData": {
                    "mimeType": image_mime_type or "image/jpeg",
                    "data": image_base64,
                }
            }
        )

    url = f"{GEMINI_API_BASE}/models/{settings.gemini_model}:generateContent"
    headers = {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "x-goog-api-key": settings.gemini_api_key.get_secret_value(),
    }
    payload = {
        "contents": [{"parts": parts}],
        "generationConfig": {"temperature": 0.2},
    }

    try:
        with httpx.Client(timeout=30.0) as client:
            response = client.post(url, headers=headers, json=payload)
    except httpx.TimeoutException as error:
        raise GeminiUnavailableError("Gemini request timed out") from error
    except httpx.HTTPError as error:
        raise GeminiUnavailableError("Gemini request failed") from error

    if response.status_code >= 400:
        raise GeminiUnavailableError(f"Gemini returned HTTP {response.status_code}")

    try:
        body = response.json()
        text = body["candidates"][0]["content"]["parts"][0]["text"]
    except (KeyError, IndexError, TypeError) as error:
        raise GeminiUnavailableError("Gemini returned an invalid response") from error

    if not isinstance(text, str) or not text.strip():
        raise GeminiUnavailableError("Gemini returned an empty answer")
    return text.strip()


def generate_health_tips(
    *,
    profile: dict[str, Any] | None,
    medications: list[dict[str, Any]],
) -> list[dict[str, str]]:
    settings = get_settings()
    if settings.gemini_api_key is None:
        raise GeminiUnavailableError("GEMINI_API_KEY is not configured")

    prompt = f"""
Create 4 short, practical, safe daily health and medication-literacy tips tailored to this user's context.
Never diagnose, prescribe, or suggest changing medication doses.
Return ONLY a JSON object with this exact shape:
{{
  "tips": [
    {{"category": "Medication Safety", "title": "Short title", "body": "1-2 sentence practical tip."}}
  ]
}}

User context:
{json.dumps({"profile": profile or {}, "medications": medications}, ensure_ascii=False)}
"""

    url = f"{GEMINI_API_BASE}/models/{settings.gemini_model}:generateContent"
    headers = {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "x-goog-api-key": settings.gemini_api_key.get_secret_value(),
    }
    payload = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {
            "temperature": 0.4,
            "responseMimeType": "application/json",
        },
    }

    try:
        with httpx.Client(timeout=20.0) as client:
            response = client.post(url, headers=headers, json=payload)
        if response.status_code >= 400:
            raise GeminiUnavailableError(f"Gemini returned HTTP {response.status_code}")
        body = response.json()
        content = body["candidates"][0]["content"]["parts"][0]["text"]
        parsed = _extract_json(content)
        raw_tips = parsed.get("tips")
        if not isinstance(raw_tips, list) or not raw_tips:
            raise ValueError("Empty tips")
        cleaned: list[dict[str, str]] = []
        for item in raw_tips[:5]:
            if not isinstance(item, dict):
                continue
            category = str(item.get("category") or "Health Tip").strip()
            title = str(item.get("title") or "Daily Care").strip()
            tip_body = str(item.get("body") or "").strip()
            if tip_body:
                cleaned.append({"category": category, "title": title, "body": tip_body})
        if not cleaned:
            raise ValueError("No valid tips")
        return cleaned
    except (httpx.HTTPError, KeyError, IndexError, TypeError, ValueError, json.JSONDecodeError) as error:
        raise GeminiUnavailableError("Could not generate tips") from error
