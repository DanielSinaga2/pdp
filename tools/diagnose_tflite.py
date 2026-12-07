"""Inspect the exact bundled TFLite model without needing the Keras model.

Run from the repo root:
    python tools/diagnose_tflite.py "C:/path/to/original.jpg"

Requires tensorflow, numpy and Pillow. Uses RGB 0..255 and square resize,
matching the documented mobile pipeline. Does not upload images or change data.
"""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image
import tensorflow as tf

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    args = parser.parse_args()
    spec = json.loads((ROOT / "assets/model/pemetaan.json").read_text(encoding="utf-8"))
    classes, size = spec["kelas"], spec["img"]
    interpreter = tf.lite.Interpreter(model_path=str(ROOT / "assets/model/model_image.tflite"))
    interpreter.allocate_tensors()
    inp, out = interpreter.get_input_details()[0], interpreter.get_output_details()[0]
    if tuple(inp["shape"]) != (1, size, size, 3) or inp["dtype"] != np.float32:
        raise ValueError(f"Unexpected input: {inp}")
    if out["dtype"] != np.float32:
        raise ValueError(f"Unexpected output: {out}")
    with Image.open(args.photo) as image:
        x = np.asarray(image.convert("RGB").resize((size, size), Image.Resampling.BILINEAR), dtype=np.float32)[None]
    interpreter.set_tensor(inp["index"], x)
    interpreter.invoke()
    scores = interpreter.get_tensor(out["index"]).reshape(-1)
    if len(scores) != len(classes) or not np.isfinite(scores).all():
        raise ValueError("Invalid model output")
    if not (np.all((scores >= 0) & (scores <= 1)) and abs(scores.sum() - 1) <= 0.01):
        scores = np.exp(scores - scores.max())
        scores = scores / scores.sum()
    for i in np.argsort(scores)[::-1]:
        print(f"{classes[i]:28s} {scores[i] * 100:6.2f}%")
    print("Compare with PADDY_CNN_SCORES in Flutter logs for the same original image.")

if __name__ == "__main__":
    main()
