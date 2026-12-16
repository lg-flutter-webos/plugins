# Example assets

| File | Purpose |
|------|---------|
| `synthetic_classifier_v1.tflite` | Test model: `uint8 [1,224,224,3]` → `uint8 [1,1001]` |
| `labels_synthetic_v1.txt` | Generic class labels (`class_0` … `class_1000`) |
| `images.jpeg` | Input image for the inference test |
| `gen_synthetic_v1.py` | Script that generates the test model |

The test model has randomly initialized weights and is not trained on any
dataset. It only validates the plugin API and cannot classify real images.

To regenerate it (TensorFlow 2.17.0):

```bash
pip install tensorflow==2.17.0
python3 gen_synthetic_v1.py
```
