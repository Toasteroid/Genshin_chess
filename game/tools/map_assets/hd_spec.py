"""Load and validate the map HD plan/config/prompts and assemble concrete prompts."""
from __future__ import annotations

import json
from pathlib import Path

from hd_style_lock import (assemble_floor_prompt, load_style_lock, missing_positive_terms,
                           ref_plan_for, validate_style_lock)

GAME_ROOT = Path(__file__).resolve().parents[2]
PROJECT_ROOT = GAME_ROOT.parent
TOOL_DIR = Path(__file__).resolve().parent
PLAN_PATH = TOOL_DIR / "hd_plan.json"
PROMPTS_PATH = TOOL_DIR / "hd_prompts.json"
CONFIG_PATH = TOOL_DIR / "hd_config.json"
## 生产工具清单，不放在 game/data/：那里任何新 JSON 都会被 VolumeFingerprint 当作「全局共享数据」，
## 导致 6 卷内容指纹同时变化（2026-12-31 预检时实际踩到）。运行时接入时若要进 data/ 再按 L2 流程重签指纹。
MANIFEST_PATH = TOOL_DIR / "map_asset_hd_manifest.json"
MASTER_ROOT = GAME_ROOT / "assets_map_master"
ROLLBACK_ROOT = GAME_ROOT / "assets_map_rollback"
NEWLINE = chr(10)


def read_json(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def load_config() -> dict:
    return read_json(CONFIG_PATH)


def load_plan() -> dict:
    return read_json(PLAN_PATH)


def load_prompts() -> dict:
    return read_json(PROMPTS_PATH)


def load_manifest() -> dict:
    return read_json(MANIFEST_PATH)


def rel_from_res(res_path: str) -> str:
    if res_path.startswith("res://assets/"):
        return res_path[len("res://assets/"):]
    if res_path.startswith("res://"):
        return res_path[len("res://"):]
    return res_path


def res_from_rel(rel: str) -> str:
    return "res://assets/" + rel


def master_path(rel: str) -> Path:
    return MASTER_ROOT / rel


def rollback_path(rel: str) -> Path:
    return ROLLBACK_ROOT / rel


def runtime_path(res_path: str) -> Path:
    if res_path.startswith("res://"):
        return GAME_ROOT / res_path[len("res://"):]
    return GAME_ROOT / res_path


def old_reference_rel(rel: str) -> str:
    return "old:" + rel


def _join_blocks(parts: list[str]) -> str:
    cleaned = [p.strip() for p in parts if p and p.strip()]
    return (NEWLINE + NEWLINE).join(cleaned)


def assemble_prompt(prompt_id: str, prompts: dict | None = None) -> str:
    """Assemble the exact Chinese prompt for a style master, anchor, or asset."""
    data = prompts if prompts is not None else load_prompts()
    blocks = data["blocks"]
    if prompt_id in data.get("anchors", {}):
        item = data["anchors"][prompt_id]
        body = item["body"]
        if item.get("kind") == "style_master":
            return body
        parts = []
        if item.get("uses_style_block", True):
            parts.append(blocks["STYLE_BLOCK"])
        if item.get("uses_ref"):
            parts.append(blocks["REF_INSTRUCTION_ANCHOR"])
        parts.append(body)
        if item.get("uses_neg_block", True):
            parts.append(blocks["NEG_BLOCK"])
        return _join_blocks(parts)
    if prompt_id not in data.get("assets", {}):
        raise KeyError("unknown prompt_id: " + prompt_id)
    item = data["assets"][prompt_id]
    parts = []
    cls = item.get("class", "")
    if cls == "T1":
        # P0 floors are style-locked: style master (+ family anchor) + old tile, single prompt source.
        return assemble_floor_prompt(prompt_id, item["body"],
                                      negative_extra=str(item.get("negative_extra", "")))
    if item.get("uses_style_block", True):
        parts.append(blocks["STYLE_BLOCK"])
    if item.get("uses_ref"):
        if cls == "T2":
            parts.append(blocks["REF_INSTRUCTION_T2"])
        elif cls == "T0":
            parts.append(blocks["REF_INSTRUCTION_T0"])
        else:
            raise KeyError("cannot choose ref instruction for class " + str(cls) + " in " + prompt_id)
    type_block = item.get("type_block")
    if type_block:
        parts.append(blocks[type_block])
    if "family_block" in item:
        parts.append(data["family_blocks"][item["family_block"]])
        parts.append(data["role_clauses"][item["role_clause"]])
    else:
        parts.append(item["body"])
    parts.append(blocks["NEG_BLOCK"])
    return _join_blocks(parts)


def validate_specs() -> list[str]:
    errors: list[str] = []
    try:
        config = load_config()
        plan = load_plan()
        prompts = load_prompts()
    except Exception as exc:  # pragma: no cover - surfaced as a validation error
        return ["cannot load specs: " + str(exc)]
    for name, obj in (("config", config), ("plan", plan), ("prompts", prompts)):
        if obj.get("schema_version") != 1:
            errors.append(name + ": schema_version must be 1")
    assets = plan.get("assets", [])
    if len(assets) != 67:
        errors.append("plan assets must be 67, got " + str(len(assets)))
    counts = {"T1": 0, "T2": 0, "T0": 0, "T3": 0}
    paths = set()
    prompt_ids = set()
    for a in assets:
        counts[a.get("class", "?")] = counts.get(a.get("class", "?"), 0) + 1
        if a["path"] in paths:
            errors.append("duplicate plan path: " + a["path"])
        paths.add(a["path"])
        pid = a.get("prompt_id")
        if pid in prompt_ids:
            errors.append("duplicate prompt_id: " + str(pid))
        prompt_ids.add(pid)
        if pid not in prompts.get("assets", {}):
            errors.append("missing prompt for " + str(pid))
        if not runtime_path(a["path"]).exists():
            errors.append("runtime original missing: " + a["path"])
        if a["class"] == "T1" and a.get("role") is not None:
            errors.append("T1 asset must not have wall role: " + a["path"])
        if a["class"] == "T2":
            if a.get("piece") not in config.get("role_labels", {}):
                errors.append("unknown role for " + a["path"])
            if a.get("master_rel") is None:
                errors.append("missing master_rel for " + a["path"])
        if a["class"] == "T0" and a["path"] != "res://assets/ui/wall/door_doorsimple.png":
            errors.append("unexpected T0 asset: " + a["path"])
    if counts != {"T1": 15, "T2": 51, "T0": 1, "T3": 0}:
        errors.append("unexpected plan counts: " + json.dumps(counts, sort_keys=True))
    anchors = plan.get("anchors", [])
    if len(anchors) != 5:
        errors.append("plan anchors must be 5, got " + str(len(anchors)))
    anchor_ids = set()
    for anchor in anchors:
        pid = anchor.get("prompt_id")
        anchor_ids.add(pid)
        if pid not in prompts.get("anchors", {}):
            errors.append("missing anchor prompt for " + str(pid))
    if anchor_ids != set(prompts.get("anchors", {}).keys()):
        errors.append("anchor sets differ between plan and prompts")
    if "res://assets/tiles/void.png" in paths:
        errors.append("void.png must not be in plan")
    if any("void.png" in p or "/smooth/" in p or "sandbags" in p for p in paths):
        errors.append("excluded asset leaked into plan")
    # blocks and role coverage (T1 prompt blocks retired to hd_style_lock.json)
    for block_name in ("STYLE_BLOCK", "T2_ALPHA_BLOCK", "NEG_BLOCK",
                       "REF_INSTRUCTION_T2", "REF_INSTRUCTION_T0", "REF_INSTRUCTION_ANCHOR"):
        if not str(prompts.get("blocks", {}).get(block_name, "")).strip():
            errors.append("empty prompt block: " + block_name)
    lock = load_style_lock()
    errors.extend("style_lock: " + e for e in validate_style_lock(lock))
    style_ref_exemptions = set(lock.get("generation_rules", {}).get("style_ref_exemptions", {}))
    for pid in prompt_ids:
        if not pid.startswith("P0_"):
            continue
        roles = ref_plan_for(pid, lock)
        for role in roles:
            if role != "old" and role not in lock.get("reference_roles", {}):
                errors.append("unknown style ref role " + role + " in " + pid)
        if pid not in style_ref_exemptions and not any(role in lock.get("reference_roles", {}) for role in roles):
            errors.append("P0 prompt lacks a style reference (only exempt old-only pilot may omit it): " + pid)
    roles = config.get("role_labels", {})
    if len(roles) != 16:
        errors.append("role_labels must cover 16 roles")
    for label, info in roles.items():
        if label not in prompts.get("role_clauses", {}):
            errors.append("missing role clause: " + label)
        mask = info.get("mask")
        expected = 3 - (mask >> 2)
        expected_c = mask & 3
        if label != "r" + str(expected) + "c" + str(expected_c):
            errors.append("role mask mismatch: " + label)
    # prompt coverage and non-empty assembly
    for pid in prompt_ids | anchor_ids:
        try:
            text = assemble_prompt(pid, prompts)
        except Exception as exc:
            errors.append("cannot assemble " + pid + ": " + str(exc))
            continue
        if len(text) < 60:
            errors.append("prompt too short: " + pid)
        if "NEG_BLOCK" in text or "STYLE_BLOCK" in text or "BODY" in text:
            errors.append("unresolved token in prompt: " + pid)
        if pid.startswith("P0_"):
            missing = missing_positive_terms(text, lock)
            if missing:
                errors.append("P0 prompt missing style-lock terms (" + pid + "): " + ", ".join(missing))
    for root in (MASTER_ROOT, ROLLBACK_ROOT):
        ignore = root / ".gdignore"
        if not ignore.exists():
            errors.append("missing .gdignore: " + str(ignore))
    return errors


def plan_asset_map(plan: dict | None = None) -> dict:
    data = plan if plan is not None else load_plan()
    return {a["path"]: a for a in data["assets"]}
