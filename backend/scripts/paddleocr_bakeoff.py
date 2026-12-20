import os
import sys
from pathlib import Path
from time import perf_counter

os.environ.setdefault("FLAGS_enable_mkldnn", "false")

from paddleocr import PaddleOCR

SAMPLE_DIR = Path(__file__).resolve().parents[1] / "tests" / "data" / "prescriptions"


def extract_text(result: object) -> list[str]:
    if isinstance(result, list):
        output: list[str] = []
        for item in result:
            if isinstance(item, dict):
                texts = item.get("rec_texts")
                if isinstance(texts, list):
                    output.extend(str(text) for text in texts)
                    continue
            if isinstance(item, list):
                output.extend(str(line[1][0]) for line in item if isinstance(line, list) and len(line) >= 2)
        return output

    if isinstance(result, dict):
        texts = result.get("rec_texts")
        if isinstance(texts, list):
            return [str(text) for text in texts]

    return []


def main() -> None:
    ocr = PaddleOCR(lang="en", enable_mkldnn=False)
    requested_name = sys.argv[1] if len(sys.argv) > 1 else None

    for image_path in sorted(SAMPLE_DIR.glob("*")):
        if image_path.suffix.lower() not in {".jpg", ".jpeg", ".png"}:
            continue
        if requested_name is not None and image_path.name.lower() != requested_name.lower():
            continue

        print(f"\n===== {image_path.name} =====", flush=True)
        started_at = perf_counter()
        try:
            if hasattr(ocr, "predict"):
                result = ocr.predict(str(image_path))
            else:
                result = ocr.ocr(str(image_path), cls=True)
        except (OSError, RuntimeError, ValueError) as error:
            print(f"ERROR: {type(error).__name__}: {error}")
            continue

        lines = extract_text(result)
        elapsed = perf_counter() - started_at
        print(f"Elapsed: {elapsed:.1f}s", flush=True)
        print("\n".join(lines) if lines else f"NO_TEXT: {result!r}", flush=True)


if __name__ == "__main__":
    main()
