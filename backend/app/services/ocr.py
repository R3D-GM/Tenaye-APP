import logging
import os
import time
from dataclasses import dataclass
from uuid import UUID

os.environ.setdefault("FLAGS_enable_mkldnn", "false")

# False = skip PaddleOCR and let Gemini read the file alone (much faster).
USE_PADDLE_OCR = False


@dataclass(frozen=True)
class OcrResult:
    text: str
    document_type: str


logger = logging.getLogger(__name__)

_ocr = None


def _get_ocr():
    global _ocr
    if _ocr is None:
        # Imported here because loading PaddleOCR is slow by itself.
        from paddleocr import PaddleOCR

        _ocr = PaddleOCR(
            text_detection_model_name="PP-OCRv5_mobile_det",
            text_recognition_model_name="en_PP-OCRv5_mobile_rec",
            use_doc_orientation_classify=False,
            use_doc_unwarping=False,
            use_textline_orientation=False,
            text_det_limit_side_len=1280,
            text_det_limit_type="max",
            enable_mkldnn=False,
        )
    return _ocr


def warm_up_ocr() -> None:
    """Load the PaddleOCR model at server startup, if it is switched on."""
    if USE_PADDLE_OCR:
        _get_ocr()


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
    if not USE_PADDLE_OCR:
        return OcrResult(text="", document_type="unsupported")

    started = time.perf_counter()
    try:
        text = extract_text(file_path)
    except Exception:  # noqa: BLE001
        logger.exception("OCR failed for file %s", file_path)
        text = ""
    logger.warning("OCR took %.1f seconds", time.perf_counter() - started)
    if not text:
        return OcrResult(text="", document_type="unsupported")
    return OcrResult(text=text, document_type=classify_document(text))