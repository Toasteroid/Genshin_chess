"""Manifest schema helpers for map_asset_hd_manifest.json."""
from __future__ import annotations

import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from hd_spec import MANIFEST_PATH, load_manifest, read_json


class ManifestError(ValueError):
    pass


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as handle:
        while True:
            chunk = handle.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def atomic_write_json(path: Path, data: dict) -> None:
    tmp = path.with_suffix(path.suffix + ".tmp")
    text = json.dumps(data, ensure_ascii=False, indent=2) + chr(10)
    tmp.write_text(text, encoding="utf-8")
    tmp.replace(path)


def validate_manifest_schema(manifest: dict, require_applied: bool = False) -> list[str]:
    errors: list[str] = []
    if manifest.get("schema_version") != 1:
        errors.append("manifest schema_version must be 1")
    if int(manifest.get("hd_scale", 0)) != 8:
        errors.append("manifest hd_scale must be 8")
    for key in ("master_root", "rollback_root"):
        if key not in manifest.get("paths", {}):
            errors.append("manifest paths missing " + key)
    if not isinstance(manifest.get("assets", {}), dict):
        errors.append("manifest assets must be an object")
    if not isinstance(manifest.get("anchors", {}), dict):
        errors.append("manifest anchors must be an object")
    required = ("class", "prompt_id", "original_size", "aspect", "master_path", "master_size",
                "master_scale", "master_sha256", "runtime_path", "runtime_size", "runtime_scale",
                "lod_sha256", "rollback_path", "original_sha256", "job_id", "approved", "status")
    for path, entry in manifest.get("assets", {}).items():
        for field in required:
            if field not in entry:
                errors.append(path + ": missing manifest field " + field)
        if require_applied and entry.get("status") != "applied":
            errors.append(path + ": status is " + str(entry.get("status")) + ", expected applied")
        if require_applied and not entry.get("approved"):
            errors.append(path + ": not approved")
    for name, entry in manifest.get("anchors", {}).items():
        for field in ("prompt_id", "status", "approved"):
            if field not in entry:
                errors.append("anchor " + name + ": missing " + field)
    return errors


def set_anchor(entry_name: str, data: dict, manifest_path: Path | None = None) -> dict:
    path = manifest_path if manifest_path is not None else MANIFEST_PATH
    manifest = read_json(path)
    manifest.setdefault("anchors", {})[entry_name] = data
    manifest["generated_at"] = datetime.now(timezone.utc).astimezone().isoformat(timespec="seconds")
    errors = validate_manifest_schema(manifest)
    if errors:
        raise ManifestError("; ".join(errors))
    atomic_write_json(path, manifest)
    return manifest
