"""PixlAudio Cloud Studio worker for RunPod Serverless.

Everything importable without torch lives in this package's top-level modules (schema, storage, audio, log,
pipeline, ...), so the CPU-only tests run without any model library. The model wrappers (separate) import torch
lazily.
"""

# 1.1.0: Spatial audio renders in the shared library (task spatial), cloud-audio-spec.md
# 1.2.0: no lyrics any more (the task lyrics is ignored, its two models are out of the image)
WORKER_VERSION = "1.2.0"
SUPPORTED_VERSIONS = (1,)
