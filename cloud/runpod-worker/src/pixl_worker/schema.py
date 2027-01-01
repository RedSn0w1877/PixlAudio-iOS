"""Validation of the job input, schema v1 (no torch, no jsonschema; the library's version, keys and profile ids
come from library.py, which needs NumPy).

schema/v1/job.input.schema.json is the contract. This module re-checks every rule in it by hand, plus the
server-side caps from config.Caps, and returns a normalised, immutable Job. tests/test_schema.py runs the
golden examples and a set of broken inputs through both this module and jsonschema so the two cannot drift.

The `spatial` task (docs/handoff/2026-11-10-plans/cloud-audio-spec.md, section 4) writes into the shared library,
lib/v<LIB_V>/<videoId>/, not into the job's own out/<jobKey>/ folder. Its URLs come in the top-level `library`
object and are held to the library's canonical keys exactly as output.put is held to the job's.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from typing import Any
from urllib.parse import parse_qs, unquote, urlsplit

from . import SUPPORTED_VERSIONS
from .config import Caps
from .errors import BAD_OP, BAD_SCHEMA, BAD_URL, UNSUPPORTED_VERSION, WorkerError
from .library import LIB_V, PROFILE_IDS, VIDEO_ID_RE, audio_key, manifest_key, render_slot

JOB_SCHEMA = "pixl.cloudstudio.job"
OPS = ("process", "selftest", "bench")
LIBRARY_TASKS = ("spatial",)  # the tasks whose results go into the shared library
TASKS = ("instrumental", "vocals", "stems4") + LIBRARY_TASKS
# Worker 1.2.0 no longer times or writes lyrics (neither app has asked since 2026-10-23). A job from an older app may
# still have the task or a `lyrics` block: its other tasks are done and the result says so in `warnings`.
RETIRED_TASKS = ("lyrics",)
EXTS = ("m4a", "mp3", "flac", "wav", "ogg", "opus", "webm")
STEM_SLOTS = ("instrumental", "vocals", "drums", "bass", "other")
PUT_SLOTS = STEM_SLOTS + ("manifest",)
BENCH_STAGES = ("decode", "separate", "stems4", "stems6", "render", "encode")
MAX_ITAG = 2 ** 31 - 1  # library.source.itag is only recorded, but it lands in a manifest every phone decodes

JOB_KEY_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
VOLUME_KEY_RE = re.compile(r"^in/[0-9a-f-]{36}\.(m4a|mp3|flac|wav|ogg|opus|webm)$")
MAX_URL_LEN = 4096


@dataclass(frozen=True)
class AudioRef:
    get: str | None
    delete: str | None
    key: str | None
    ext: str
    bytes: int
    sha256: str
    duration_ms: int


@dataclass(frozen=True)
class OutputSpec:
    codec: str  # aac | flac
    kbps: int
    put: dict  # slot -> url (presigned only)

    @property
    def stem_ext(self) -> str:
        return "m4a" if self.codec == "aac" else "flac"


@dataclass(frozen=True)
class Guard:
    manifest_get: str
    attempt_get: str
    attempt_put: str


@dataclass(frozen=True)
class LibraryTarget:
    """One render in the shared library: its profile, its slot (sp-<profile>) and the presigned URLs of its audio
    (library.audio_key) and of its manifest (library.manifest_key)."""
    slot: str
    profile: str
    audio_put: str
    manifest_put: str
    manifest_get: str | None  # optional: without it the worker cannot see that the render is already there


@dataclass(frozen=True)
class LibrarySpec:
    video_id: str
    source_itag: int | None   # what the phone played (YouTube's itag and codec); only recorded in the manifests
    source_codec: str | None
    renders: tuple[LibraryTarget, ...] = ()   # the profiles to render, in the order they were asked for

    def target(self, slot: str) -> LibraryTarget:
        for target in self.renders:
            if target.slot == slot:
                return target
        raise KeyError(slot)


@dataclass(frozen=True)
class BenchSpec:
    seconds: int
    stages: tuple[str, ...]
    crash: bool


@dataclass(frozen=True)
class Job:
    op: str
    job_key: str | None = None
    client_app: str | None = None
    client_build: str | None = None
    storage: str | None = None
    audio: AudioRef | None = None
    tasks: tuple[str, ...] = ()
    quality: str = "standard"
    output: OutputSpec | None = None
    guard: Guard | None = None
    library: LibrarySpec | None = None  # set when tasks has spatial
    bench: BenchSpec | None = None
    # input.policy.last_in_batch: the phone's last job of a submit burst; the worker stops itself after it.
    last_in_batch: bool = False
    # The input asked for lyrics (RETIRED_TASKS): not done, and the result says so.
    ignores_lyrics: bool = False

    def wants(self, task: str) -> bool:
        return task in self.tasks

    def wants_own_outputs(self) -> bool:
        """Does the job ask for anything that goes into its own out/<jobKey>/ folder (every task from before
        1.1.0)? All of those start from the vocal separation; a job with only library tasks never runs it there."""
        return any(task not in LIBRARY_TASKS for task in self.tasks)

    def stem_slots(self) -> tuple[str, ...]:
        slots = []
        if self.wants("instrumental"):
            slots.append("instrumental")
        if self.wants("vocals"):
            slots.append("vocals")
        if self.wants("stems4"):
            slots.extend(("drums", "bass", "other"))
        return tuple(slots)

    def object_key(self, slot: str) -> str:
        """Canonical storage key for an output slot (design 2.3 layout)."""
        assert self.job_key is not None and self.output is not None
        if slot == "manifest":
            return f"out/{self.job_key}/manifest.json"
        if slot == "attempt":
            return f"out/{self.job_key}/attempt.json"
        return f"out/{self.job_key}/{slot}.{self.output.stem_ext}"


def _fail(message: str) -> WorkerError:
    return WorkerError(BAD_SCHEMA, message)


def _obj(value: Any, where: str, required: bool = True) -> dict | None:
    if value is None and not required:
        return None
    if not isinstance(value, dict):
        raise _fail(f"{where} must be an object")
    return value


def _int(value: Any, where: str, *, lo: int | None = None, hi: int | None = None, required: bool = True) -> int | None:
    if value is None and not required:
        return None
    # bool is an int subclass in Python; JSON booleans are not integers.
    if isinstance(value, bool) or not isinstance(value, int):
        raise _fail(f"{where} must be an integer")
    if lo is not None and value < lo:
        raise _fail(f"{where} must be >= {lo}")
    if hi is not None and value > hi:
        raise _fail(f"{where} must be <= {hi}")
    return value


def _str(value: Any, where: str, *, max_len: int | None = None, required: bool = True) -> str | None:
    if value is None and not required:
        return None
    if not isinstance(value, str):
        raise _fail(f"{where} must be a string")
    if max_len is not None and len(value) > max_len:
        raise _fail(f"{where} is longer than {max_len} characters")
    return value


def _enum(value: Any, where: str, allowed: tuple[str, ...], *, default: str | None = None) -> str:
    if value is None and default is not None:
        return default
    if not isinstance(value, str) or value not in allowed:
        raise _fail(f"{where} must be one of {', '.join(allowed)}")
    return value


def _bool(value: Any, where: str, default: bool) -> bool:
    if value is None:
        return default
    if not isinstance(value, bool):
        raise _fail(f"{where} must be true or false")
    return value


def url_path(url: str) -> str:
    """The decoded path of a URL (no query)."""
    return unquote(urlsplit(url).path)


def check_presigned_url(url: Any, where: str, caps: Caps, expected_path_suffix: str) -> str:
    """Syntax-level URL checks (no network): HTTPS, allowed host, default port, no credentials, a SigV4
    signature, and an object path ending in `expected_path_suffix` (so a job can only touch its own objects).
    storage.py re-checks the host and requires a public resolved IP at connection time."""
    if not isinstance(url, str) or not url:
        raise _fail(f"{where} must be a URL string")
    if len(url) > MAX_URL_LEN:
        raise WorkerError(BAD_URL, f"{where} is too long")
    try:
        parts = urlsplit(url)
        port = parts.port
    except ValueError:
        raise WorkerError(BAD_URL, f"{where} is not a valid URL") from None
    if parts.scheme != "https":
        raise WorkerError(BAD_URL, f"{where} must use https")
    if parts.username or parts.password or "@" in parts.netloc:
        raise WorkerError(BAD_URL, f"{where} must not carry credentials")
    if port not in (None, 443):
        raise WorkerError(BAD_URL, f"{where} must use the default https port")
    host = (parts.hostname or "").lower()
    if not host or not caps.host_allowed(host):
        raise WorkerError(BAD_URL, f"{where} host is not on the worker's allowlist")
    if parts.fragment:
        raise WorkerError(BAD_URL, f"{where} must not have a fragment")
    query = parse_qs(parts.query, keep_blank_values=True)
    signature = query.get("X-Amz-Signature", [""])
    if len(signature) != 1 or not re.fullmatch(r"[0-9a-f]{64}", signature[0]):
        raise WorkerError(BAD_URL, f"{where} is not a SigV4 presigned URL")
    path = url_path(url)
    if ".." in path.split("/") or "\\" in path:
        raise WorkerError(BAD_URL, f"{where} has an invalid path")
    if not path.endswith("/" + expected_path_suffix):
        raise WorkerError(BAD_URL, f"{where} does not point at {expected_path_suffix}")
    return url


def validate_job(raw: Any, caps: Caps) -> Job:
    """Validate a job input (the `input` object of /run). Raises WorkerError with the schema's error codes."""
    if not isinstance(raw, dict):
        raise _fail("input must be an object")
    try:
        body_bytes = len(json.dumps(raw, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
    except (TypeError, ValueError):
        raise _fail("input is not JSON-serialisable") from None
    if body_bytes > caps.max_body_kb * 1024:
        raise _fail(f"input is larger than {caps.max_body_kb} KB")

    v = raw.get("v")
    if isinstance(v, bool) or not isinstance(v, int) or v not in SUPPORTED_VERSIONS:
        raise WorkerError(UNSUPPORTED_VERSION, f"v must be one of {list(SUPPORTED_VERSIONS)}")
    op = raw.get("op")
    if op not in OPS:
        raise WorkerError(BAD_OP, f"op must be one of {', '.join(OPS)}")
    schema = raw.get("schema")
    if schema is not None and schema != JOB_SCHEMA:
        raise _fail(f"schema must be {JOB_SCHEMA}")

    if op == "selftest":
        return Job(op="selftest")
    if op == "bench":
        return Job(op="bench", bench=_bench(raw.get("bench")))

    if schema != JOB_SCHEMA:
        raise _fail(f"schema must be {JOB_SCHEMA}")
    job_key = raw.get("jobKey")
    if not isinstance(job_key, str) or not JOB_KEY_RE.match(job_key):
        raise _fail("jobKey must be a lower-case UUID")

    client = _obj(raw.get("client"), "client", required=False) or {}
    client_app = _str(client.get("app"), "client.app", max_len=64, required=False)
    client_build = _str(client.get("build"), "client.build", max_len=64, required=False)

    storage = _enum(raw.get("storage"), "storage", ("presigned", "volume"))

    tasks_raw = raw.get("tasks")
    if not isinstance(tasks_raw, list) or not tasks_raw:
        raise _fail("tasks must be a non-empty list")
    asked: list[str] = []
    for task in tasks_raw:
        if task not in TASKS + RETIRED_TASKS:
            raise _fail(f"tasks may only contain {', '.join(TASKS)}")
        if task in asked:
            raise _fail("tasks must not repeat")
        asked.append(task)
    tasks = [task for task in asked if task not in RETIRED_TASKS]
    if not tasks:
        raise _fail("the cloud no longer times or writes lyrics, and this job asks for nothing else")

    separation = _obj(raw.get("separation"), "separation", required=False) or {}
    quality = _enum(separation.get("quality"), "separation.quality", ("standard", "best"), default="standard")

    output_raw = _obj(raw.get("output"), "output")
    codec = _enum(output_raw.get("codec"), "output.codec", ("aac", "flac"), default="aac")
    kbps = _int(output_raw.get("kbps"), "output.kbps", lo=128, hi=256, required=False) or 256
    output = OutputSpec(codec=codec, kbps=kbps, put={})

    audio = _audio(raw.get("audio"), storage, job_key, caps)

    put: dict = {}
    guard = None
    if storage == "presigned":
        put_raw = _obj(output_raw.get("put"), "output.put")
        needed = set()
        if "instrumental" in tasks:
            needed.add("instrumental")
        if "vocals" in tasks:
            needed.add("vocals")
        if "stems4" in tasks:
            needed.update(("drums", "bass", "other"))
        needed.add("manifest")
        for slot in sorted(needed):
            if slot not in put_raw:
                raise _fail(f"output.put.{slot} is required for the requested tasks")
        for slot, value in put_raw.items():
            if slot not in PUT_SLOTS:
                continue  # unknown slots are ignored (forward compatibility)
            if slot in STEM_SLOTS:
                name = f"{slot}.{output.stem_ext}"
            else:
                name = f"{slot}.json"
            put[slot] = check_presigned_url(value, f"output.put.{slot}", caps, f"out/{job_key}/{name}")
        guard_raw = _obj(raw.get("guard"), "guard", required=False)
        if guard_raw is not None:
            for name in ("manifestGet", "attemptGet", "attemptPut"):
                if name not in guard_raw:
                    raise _fail(f"guard.{name} is required when guard is present")
            guard = Guard(
                manifest_get=check_presigned_url(guard_raw["manifestGet"], "guard.manifestGet", caps,
                                                 f"out/{job_key}/manifest.json"),
                attempt_get=check_presigned_url(guard_raw["attemptGet"], "guard.attemptGet", caps,
                                                f"out/{job_key}/attempt.json"),
                attempt_put=check_presigned_url(guard_raw["attemptPut"], "guard.attemptPut", caps,
                                                f"out/{job_key}/attempt.json"),
            )
    output = OutputSpec(codec=codec, kbps=kbps, put=put)

    library = None
    if any(task in tasks for task in LIBRARY_TASKS):
        if storage != "presigned":
            raise _fail("the spatial task needs presigned storage (the shared library is in R2)")
        library = _library(raw.get("library"), caps)
    # Without that task `library` is not looked at, whatever it holds.

    if quality == "best" and audio.duration_ms > caps.best_max_audio_s * 1000:
        # Not an error: the worker falls back to standard and says so (pipeline adds the warning).
        pass

    policy = _obj(raw.get("policy"), "policy", required=False) or {}
    last_in_batch = _bool(policy.get("last_in_batch"), "policy.last_in_batch", False)

    return Job(
        op="process", job_key=job_key, client_app=client_app, client_build=client_build, storage=storage,
        audio=audio, tasks=tuple(tasks), quality=quality, output=output, guard=guard, library=library,
        last_in_batch=last_in_batch, ignores_lyrics=len(tasks) < len(asked) or raw.get("lyrics") is not None,
    )


def _audio(value: Any, storage: str, job_key: str, caps: Caps) -> AudioRef:
    audio = _obj(value, "audio")
    ext = _enum(audio.get("ext"), "audio.ext", EXTS)
    size = _int(audio.get("bytes"), "audio.bytes", lo=1)
    sha = audio.get("sha256")
    if not isinstance(sha, str) or not SHA256_RE.match(sha):
        raise _fail("audio.sha256 must be 64 lower-case hex characters")
    duration_ms = _int(audio.get("durationMs"), "audio.durationMs", lo=1)
    get = delete = key = None
    if storage == "presigned":
        if "get" not in audio:
            raise _fail("audio.get is required for presigned storage")
        get = check_presigned_url(audio.get("get"), "audio.get", caps, f"in/{job_key}.{ext}")
        if audio.get("delete") is not None:
            delete = check_presigned_url(audio.get("delete"), "audio.delete", caps, f"in/{job_key}.{ext}")
    else:
        key = audio.get("key")
        if not isinstance(key, str) or not VOLUME_KEY_RE.match(key):
            raise _fail("audio.key must look like in/<jobKey>.<ext>")
        if key != f"in/{job_key}.{ext}":
            raise _fail("audio.key must be in/<jobKey>.<ext> for this job")
    return AudioRef(get=get, delete=delete, key=key, ext=ext, bytes=size, sha256=sha, duration_ms=duration_ms)


def _library(value: Any, caps: Caps) -> LibrarySpec:
    """The `library` object of a job with the spatial task (spec section 4)."""
    if value is None:
        raise _fail("library is required for the spatial task")
    raw = _obj(value, "library")
    v = raw.get("v")
    if isinstance(v, bool) or not isinstance(v, int) or v != LIB_V:
        raise WorkerError(UNSUPPORTED_VERSION, f"library.v must be {LIB_V}")
    video_id = raw.get("videoId")
    if not isinstance(video_id, str) or not VIDEO_ID_RE.fullmatch(video_id):
        raise _fail("library.videoId must be an 11-character YouTube video id")
    source = _obj(raw.get("source"), "library.source", required=False) or {}
    itag = _int(source.get("itag"), "library.source.itag", lo=0, hi=MAX_ITAG, required=False)
    codec = _str(source.get("codec"), "library.source.codec", max_len=16, required=False)
    renders_raw = raw.get("renders")
    if not isinstance(renders_raw, list) or not renders_raw:
        raise _fail("library.renders must list 1 to 6 renders")
    if len(renders_raw) > len(PROFILE_IDS):
        raise _fail(f"library.renders has more than {len(PROFILE_IDS)} renders")
    renders: list[LibraryTarget] = []
    for i, item in enumerate(renders_raw):
        where = f"library.renders[{i}]"
        entry = _obj(item, where)
        profile = entry.get("profile")
        if not isinstance(profile, str) or profile not in PROFILE_IDS:
            raise _fail(f"{where}.profile must be one of {', '.join(PROFILE_IDS)}")
        if any(done.profile == profile for done in renders):
            raise _fail("library.renders must not repeat a profile")
        renders.append(_library_target(entry, where, video_id, profile, caps))
    return LibrarySpec(video_id=video_id, source_itag=itag, source_codec=codec, renders=tuple(renders))


def _library_target(entry: dict, where: str, video_id: str, profile: str, caps: Caps) -> LibraryTarget:
    """One render entry: every URL must point at this video's own object for that profile."""
    for name in ("audioPut", "manifestPut"):
        if name not in entry:
            raise _fail(f"{where}.{name} is required")
    slot = render_slot(profile)
    manifest = manifest_key(video_id, slot)
    manifest_get = None
    if entry.get("manifestGet") is not None:
        manifest_get = check_presigned_url(entry["manifestGet"], f"{where}.manifestGet", caps, manifest)
    return LibraryTarget(
        slot=slot, profile=profile,
        audio_put=check_presigned_url(entry["audioPut"], f"{where}.audioPut", caps, audio_key(video_id, slot)),
        manifest_put=check_presigned_url(entry["manifestPut"], f"{where}.manifestPut", caps, manifest),
        manifest_get=manifest_get)


def _bench(value: Any) -> BenchSpec:
    raw = _obj(value, "bench", required=False) or {}
    seconds = _int(raw.get("seconds"), "bench.seconds", lo=10, hi=900, required=False) or 240
    stages_raw = raw.get("stages")
    if stages_raw is None:
        stages = BENCH_STAGES
    else:
        if not isinstance(stages_raw, list) or any(s not in BENCH_STAGES for s in stages_raw):
            raise _fail(f"bench.stages may only contain {', '.join(BENCH_STAGES)}")
        if len(set(stages_raw)) != len(stages_raw):
            raise _fail("bench.stages must not repeat")
        stages = tuple(stages_raw)
    crash = _bool(raw.get("crash"), "bench.crash", False)
    return BenchSpec(seconds=seconds, stages=stages, crash=crash)
