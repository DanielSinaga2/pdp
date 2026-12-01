"""Install trained image model from the original training ZIP into Flutter assets.

Run from any directory: python tools/pasang_model_paddy.py "hasil_paddy (3).zip"
Requires TensorFlow (Keras 3), numpy. No training is performed.
"""
import argparse
import hashlib
import json
import tempfile
import zipfile
from pathlib import Path

import numpy as np
import tensorflow as tf


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    assets = root / "assets" / "model"
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(args.archive) as archive:
        model_bytes = archive.read("model_image.keras")
        mapping_bytes = archive.read("pemetaan.json")
        peta = json.loads(mapping_bytes)
        old = json.loads((assets / "pemetaan.json").read_text())
        if peta["kelas"] != old["kelas"] or peta["img"] != old["img"]:
            raise ValueError("Class order or image size differs from current app")
        path = Path(tmp) / "model_image.keras"
        path.write_bytes(model_bytes)
        model = tf.keras.models.load_model(path, compile=False, safe_mode=True)
        size = peta["img"]
        count = len(peta["kelas"])
        if len(model.inputs) != 1 or tuple(model.inputs[0].shape[1:]) != (size, size, 3):
            raise ValueError("Expected single RGB image input")
        if model.output_shape[-1] != count:
            raise ValueError("Output class count mismatch")
        converter = tf.lite.TFLiteConverter.from_keras_model(model)
        converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS]
        binary = converter.convert()
        interpreter = tf.lite.Interpreter(model_content=binary)
        interpreter.allocate_tensors()
        inp, = interpreter.get_input_details()
        out, = interpreter.get_output_details()
        if tuple(inp["shape"]) != (1, size, size, 3) or inp["dtype"] != np.float32:
            raise ValueError("Unexpected TFLite input")
        if tuple(out["shape"]) != (1, count) or out["dtype"] != np.float32:
            raise ValueError("Unexpected TFLite output")
        rng = np.random.default_rng(42)
        for x in [np.zeros((1, size, size, 3), np.float32),
                  np.full((1, size, size, 3), 127, np.float32),
                  *[rng.uniform(0, 255, (1, size, size, 3)).astype(np.float32) for _ in range(8)]]:
            expected = np.asarray(model(x, training=False))
            interpreter.set_tensor(inp["index"], x)
            interpreter.invoke()
            actual = interpreter.get_tensor(out["index"])
            np.testing.assert_allclose(actual, expected, atol=1e-4, rtol=1e-3)
            if actual.argmax() != expected.argmax():
                raise ValueError("Top class differs after conversion")
        assets.mkdir(parents=True, exist_ok=True)
        (assets / "model_image.tflite").write_bytes(binary)
        (assets / "pemetaan.json").write_bytes(mapping_bytes)
        print("Installed:", assets / "model_image.tflite")
        print("Source SHA256:", hashlib.sha256(model_bytes).hexdigest())
        print("TFLite SHA256:", hashlib.sha256(binary).hexdigest())
        print("Synthetic parity checks passed; validate real photos before release.")


if __name__ == "__main__":
    main()
