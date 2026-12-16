#!/usr/bin/env python3
# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0
#
# Generates synthetic_classifier_v2.tflite — a fully synthetic uint8 classifier.
#
# Input : uint8  [1, 224, 224, 3]   (150528 bytes)
# Output: uint8  [1, 1001]          (1001 bytes)
#
# No training data, no ImageNet, no license concerns.
# Architecture: tiny inverted-residual-style network with random weights.
# Compatible with TensorFlow Lite 2.17.0 (webOS TV runtime).
#
# Usage:
#   python3 -m venv ~/tfenv && source ~/tfenv/bin/activate
#   pip install tensorflow==2.17.0
#   python3 gen_synthetic_v2.py

import numpy as np
import tensorflow as tf

print(f"TensorFlow {tf.__version__}")

# ── Reproducibility ───────────────────────────────────────────────────────────
# Fix all TF/Keras/NumPy random seeds so regenerating always produces the
# same weights and therefore the same .tflite binary.
tf.keras.utils.set_random_seed(42)

# ── Model definition ──────────────────────────────────────────────────────────
# Slightly different topology from gen_synthetic_v1.py to make the two files
# distinct (different MD5), while keeping the same input/output contract.

inp = tf.keras.Input(shape=(224, 224, 3), batch_size=1, name='input')

x = tf.keras.layers.Rescaling(scale=1.0 / 255.0)(inp)

# Pointwise expand
x = tf.keras.layers.Conv2D(
    16, kernel_size=1, activation='relu', name='expand')(x)

# Depthwise stride-2
x = tf.keras.layers.DepthwiseConv2D(
    kernel_size=3, strides=2, padding='same',
    activation='relu', name='dw1')(x)

# Pointwise project
x = tf.keras.layers.Conv2D(
    8, kernel_size=1, name='project')(x)

# Second block
x = tf.keras.layers.Conv2D(
    32, kernel_size=1, activation='relu', name='expand2')(x)
x = tf.keras.layers.DepthwiseConv2D(
    kernel_size=3, strides=2, padding='same',
    activation='relu', name='dw2')(x)

x = tf.keras.layers.GlobalAveragePooling2D(name='gap')(x)
out = tf.keras.layers.Dense(1001, activation='relu', name='output')(x)

model = tf.keras.Model(inputs=inp, outputs=out)
model.summary(line_length=72)

# ── Full-integer quantization ─────────────────────────────────────────────────
# Representative dataset: 100 random uint8 images — no real data at all.
def representative_dataset():
    rng = np.random.default_rng(seed=7)
    for _ in range(100):
        img = rng.integers(0, 256, (1, 224, 224, 3), dtype=np.uint8)
        yield [img.astype(np.float32)]

converter = tf.lite.TFLiteConverter.from_keras_model(model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
converter.representative_dataset = representative_dataset
converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
converter.inference_input_type  = tf.uint8
converter.inference_output_type = tf.uint8

tflite_model = converter.convert()

out_path = 'synthetic_classifier_v2.tflite'
with open(out_path, 'wb') as f:
    f.write(tflite_model)
print(f"\nWrote {out_path}  ({len(tflite_model) / 1024:.1f} KB)")

# ── Sanity check ──────────────────────────────────────────────────────────────
interp = tf.lite.Interpreter(model_content=tflite_model)
interp.allocate_tensors()
inp_det = interp.get_input_details()[0]
out_det = interp.get_output_details()[0]

print(f"  input : {inp_det['dtype'].__name__}  {list(inp_det['shape'])}")
print(f"  output: {out_det['dtype'].__name__}  {list(out_det['shape'])}")

assert inp_det['dtype'] == np.uint8,               "ERROR: input must be uint8"
assert out_det['dtype'] == np.uint8,               "ERROR: output must be uint8"
assert list(inp_det['shape']) == [1, 224, 224, 3], "ERROR: wrong input shape"
assert list(out_det['shape']) == [1, 1001],        "ERROR: wrong output shape"
assert inp_det['quantization'][0] > 0,             "ERROR: input scale must be > 0"

# Verify the input byte count matches kSyntheticInputBytes in main.dart
expected_bytes = 1 * 224 * 224 * 3  # 150528
assert inp_det['shape'].prod() == expected_bytes, \
    f"ERROR: input bytes {inp_det['shape'].prod()} != {expected_bytes}"

# Test with mid-range input — not zeros (relu(0)=0 trivially gives all-zero output)
test_input = np.full((1, 224, 224, 3), 128, dtype=np.uint8)
interp.set_tensor(inp_det['index'], test_input)
interp.invoke()
result = interp.get_tensor(out_det['index'])
assert result.shape == (1, 1001), "ERROR: unexpected output shape"
assert result.dtype == np.uint8,  "ERROR: output dtype mismatch"
top_class = int(np.argmax(result[0]))
print(f"  inference on mid-range (128) → top_class={top_class}  score={result[0][top_class]}")
print(f"  kSyntheticInputBytes check: {inp_det['shape'].prod()} == 150528 ✓")
assert len(np.unique(result)) > 1, \
    "ERROR: all outputs identical — quantization collapsed. Check activation function."
print("  Sanity check PASSED ✓")
