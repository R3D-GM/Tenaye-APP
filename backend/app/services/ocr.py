import os
from dataclasses import dataclass
from uuid import UUID

os.environ.setdefault("FLAGS_enable_mkldnn", "false")

from paddleocr import PaddleOCR


@dataclass(frozen=True)
class OcrResult:
    text: str
    document_type: str


_ocr: PaddleOCR | None = None


def _get_ocr() -> PaddleOCR:
    global _ocr
    if _ocr is None:
        _ocr = PaddleOCR(lang="en", enable_mkldnn=False)
    return _ocr


def extract_text(file_path: str) -> str:
    result = _get_ocr().predict(file_path)
    lines: list[str] = []

    for item in result:
        if isinstance(item, dict):
            rec_texts = item.get("rec_texts")
            if isinstance(rec_texts, list):
                lines.extend(str(text) for text in rec_texts)
                continue

        if isinstance(item, list):
            for line in item:
                if (
                    isinstance(line, list)
                    and len(line) >= 2
                    and isinstance(line[1], list)
                    and line[1]
                ):
                    lines.append(str(line[1][0]))

    return "\n".join(lines).strip()


def classify_document(text: str) -> str:
    normalized = text.lower()

    lab_markers = (
        "reference range",
        "test name",
        "lab report",
        "hemoglobin",
        "haemoglobin",
        "cbc",
        "glucose",
        "cholesterol",
        "unit",
        "result",
        "specimen",
        "biochemistry",
    )
    prescription_markers = (
        "prescription",
        "rx",
        "tablet",
        "capsule",
        "mg",
        "ml",
        "dosage",
        "daily",
        "once",
        "twice",
        "medication",
        "dr.",
        "doctor",
    )

    lab_score = sum(marker in normalized for marker in lab_markers)
    prescription_score = sum(marker in normalized for marker in prescription_markers)

    if lab_score >= 2 and lab_score > prescription_score:
        return "lab_report"
    if prescription_score >= 2 and prescription_score > lab_score:
        return "prescription"
    return "unsupported"


def run_ocr(document_id: UUID, file_path: str) -> OcrResult:
    del document_id
    text = extract_text(file_path)
    if not text:
        return OcrResult(text="", document_type="unsupported")
    return OcrResult(text=text, document_type=classify_document(text))
