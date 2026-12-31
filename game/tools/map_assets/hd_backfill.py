"""Runtime backfill / rollback for approved P0 HD tiles.

The manifest keeps `status=staged` until the runtime batch explicitly copies the 256px LOD
over `game/assets/tiles/<name>.png`. The old 32x32 image is preserved in
`game/assets_map_rollback/tiles/<name>.png` before the overwrite, so `rollback_runtime()`
can restore it at any time. No import settings or scene files are touched: the runtime paths
and UIDs stay unchanged, Godot reimports the same PNG path on next launch.

CLI: `hd_pipeline.py apply [names...]` and `hd_pipeline.py rollback [names...]`.
"""
from __future__ import annotations

import hashlib
import json
import shutil
from datetime import datetime
from pathlib import Path

from hd_manifest import atomic_write_json
from hd_spec import GAME_ROOT, MANIFEST_PATH

RUNTIME_REL = "assets/tiles"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as handle:
        while True:
            chunk = handle.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def _now() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def _name(entry: dict) -> str:
    return Path(entry["runtime_path"]).stem


def _paths(entry: dict, game_root: Path) -> dict:
    rollback_rel = entry.get("rollback_rel") or entry["rollback_path"].removeprefix("res://assets_map_rollback/")
    return {
        "master": game_root / "assets_map_master" / entry["master_rel"],
        "lod": game_root / "assets_map_master" / entry["lod_rel"],
        "rollback": game_root / "assets_map_rollback" / rollback_rel,
        "runtime": game_root / RUNTIME_REL / (_name(entry) + ".png"),
    }


def _copy_atomic(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    tmp = dst.with_name(dst.name + ".tmp")
    shutil.copyfile(src, tmp)
    tmp.replace(dst)


def _load(manifest_path: Path | None) -> tuple[Path, dict]:
    path = Path(manifest_path) if manifest_path is not None else MANIFEST_PATH
    return path, json.loads(path.read_text(encoding="utf-8"))


def _select(manifest: dict, names: list[str] | None) -> list[tuple[str, dict]]:
    assets = manifest.get("assets", {})
    if not names:
        return sorted(assets.items())
    wanted = {Path(n).stem for n in names}
    selected = [(p, e) for p, e in assets.items() if _name(e) in wanted]
    missing = wanted - {_name(e) for _, e in selected}
    if missing:
        raise ValueError("unknown asset(s): " + ", ".join(sorted(missing)))
    return sorted(selected)


def apply_runtime(manifest_path: Path | None = None, game_root: Path | None = None,
                  names: list[str] | None = None) -> dict:
    """Copy each approved LOD over the runtime PNG, after verifying hashes of all inputs."""
    path, manifest = _load(manifest_path)
    root = Path(game_root) if game_root is not None else GAME_ROOT
    selected = _select(manifest, names)
    plans: list[tuple[str, dict, dict, bool]] = []
    errors: list[str] = []
    skipped: list[str] = []
    for res_path, entry in selected:
        name = _name(entry)
        if not entry.get("approved"):
            errors.append(name + ": not approved")
            continue
        files = _paths(entry, root)
        for label in ("master", "lod", "runtime"):
            if not files[label].exists():
                errors.append(name + ": missing " + label + " " + str(files[label]))
        if any(e.startswith(name + ": missing") for e in errors):
            continue
        if sha256_file(files["master"]) != entry["master_sha256"]:
            errors.append(name + ": master sha mismatch")
            continue
        if sha256_file(files["lod"]) != entry["lod_sha256"]:
            errors.append(name + ": lod sha mismatch")
            continue
        runtime_sha = sha256_file(files["runtime"])
        if entry.get("status") == "applied":
            if not files["rollback"].exists() or sha256_file(files["rollback"]) != entry["original_sha256"]:
                errors.append(name + ": applied but rollback backup is missing/changed")
                continue
            if runtime_sha != entry["lod_sha256"]:
                errors.append(name + ": marked applied but runtime sha != lod sha")
            else:
                skipped.append(name)
            continue
        if entry.get("status") != "staged":
            errors.append(name + ": status " + str(entry.get("status")) + " is not staged/applied")
            continue
        if runtime_sha != entry["original_sha256"]:
            errors.append(name + ": runtime sha != original_sha256; refusing to overwrite a changed runtime")
            continue
        needs_backup = not files["rollback"].exists()
        if not needs_backup and sha256_file(files["rollback"]) != entry["original_sha256"]:
            errors.append(name + ": rollback sha mismatch (refusing to overwrite without a trustworthy old backup)")
            continue
        plans.append((res_path, entry, files, needs_backup))
    if errors:
        return {"ok": False, "errors": errors, "applied": [], "skipped": skipped}

    now = _now()
    applied: list[str] = []
    for res_path, entry, files, needs_backup in plans:
        if needs_backup:
            # First backfill: preserve the current 32x32 runtime PNG as the rollback backup.
            _copy_atomic(files["runtime"], files["rollback"])
        _copy_atomic(files["lod"], files["runtime"])
        entry["status"] = "applied"
        entry["runtime_written"] = True
        entry["runtime_sha256"] = entry["lod_sha256"]
        entry["runtime_applied_size"] = list(entry.get("lod_size", [256, 256]))
        entry["runtime_source"] = "lod256"
        entry["runtime_applied_at"] = now
        entry.pop("runtime_rolled_back_at", None)
        entry["status_note"] = (
            "runtime game/assets/tiles/%s.png replaced by approved LOD 256; old 32x32 backup in "
            "game/assets_map_rollback/tiles/%s.png; rollback: python game/tools/map_assets/hd_pipeline.py rollback %s"
            % (_name(entry), _name(entry), _name(entry))
        )
        applied.append(_name(entry))
    if applied:
        manifest["generated_at"] = now
        atomic_write_json(path, manifest)
    return {"ok": True, "errors": [], "applied": applied, "skipped": skipped}


def rollback_runtime(manifest_path: Path | None = None, game_root: Path | None = None,
                     names: list[str] | None = None) -> dict:
    """Restore the old 32x32 runtime PNG from assets_map_rollback; manifest returns to staged."""
    path, manifest = _load(manifest_path)
    root = Path(game_root) if game_root is not None else GAME_ROOT
    selected = _select(manifest, names)
    plans: list[tuple[dict, dict]] = []
    errors: list[str] = []
    skipped: list[str] = []
    for res_path, entry in selected:
        name = _name(entry)
        files = _paths(entry, root)
        if not files["rollback"].exists() or not files["runtime"].exists():
            errors.append(name + ": missing rollback or runtime")
            continue
        if sha256_file(files["rollback"]) != entry["original_sha256"]:
            errors.append(name + ": rollback sha mismatch; refusing to restore")
            continue
        if entry.get("status") != "applied":
            if sha256_file(files["runtime"]) != entry["original_sha256"]:
                errors.append(name + ": staged but runtime sha != original")
            else:
                skipped.append(name)
            continue
        if sha256_file(files["runtime"]) == entry["original_sha256"]:
            skipped.append(name)
            continue
        plans.append((entry, files))
    if errors:
        return {"ok": False, "errors": errors, "rolled_back": [], "skipped": skipped}

    now = _now()
    rolled_back: list[str] = []
    for entry, files in plans:
        _copy_atomic(files["rollback"], files["runtime"])
        entry["status"] = "staged"
        entry["runtime_written"] = False
        entry["runtime_sha256"] = entry["original_sha256"]
        entry["runtime_rolled_back_at"] = now
        entry.pop("runtime_applied_at", None)
        entry.pop("runtime_applied_size", None)
        entry.pop("runtime_source", None)
        entry["status_note"] = (
            "rolled back to old 32x32 runtime game/assets/tiles/%s.png from assets_map_rollback; "
            "master/LOD/approved record kept; hd_pipeline.py check --allow-empty until re-applied"
            % _name(entry)
        )
        rolled_back.append(_name(entry))
    if rolled_back:
        manifest["generated_at"] = now
        atomic_write_json(path, manifest)
    return {"ok": True, "errors": [], "rolled_back": rolled_back, "skipped": skipped}
