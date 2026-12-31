"""P0 floor style lock: canonical reference plan + prompt assembly (single source of truth)."""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageFilter

TOOL_DIR = Path(__file__).resolve().parent
GAME_ROOT = TOOL_DIR.parents[1]
PROJECT_ROOT = GAME_ROOT.parent
STYLE_LOCK_PATH = TOOL_DIR / "hd_style_lock.json"
REQUIRED_NEGATIVE_TERMS = [
    "照片写实", "3D渲染", "高光", "反光", "透明边框", "透明区域",
    "写实材质颗粒", "厚涂油画", "立体浮雕", "星形", "雪花",
]


class StyleLockError(ValueError):
    pass


def load_style_lock(path: Path | str | None = None) -> dict[str, Any]:
    p = Path(path) if path is not None else STYLE_LOCK_PATH
    with p.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def pid_to_floor_name(pid: str) -> str:
    if not pid.startswith("P0_"):
        raise StyleLockError("not a P0 floor prompt id: " + pid)
    return pid[3:]


def ref_plan_for(pid: str, lock: dict[str, Any] | None = None) -> list[str]:
    data = lock if lock is not None else load_style_lock()
    plan = data.get("p0_ref_plan", {})
    roles = list(plan.get(pid, plan.get("default", ["style_master"])))
    if "old" not in roles:
        roles.append("old")
    return roles


def _ref_text(role: str, lock: dict[str, Any]) -> tuple[str, str]:
    if role == "old":
        info = lock["old_ref"]
        return info["label"], info["role"]
    info = lock["reference_roles"][role]
    return info["label"], info["role"]


def _resolve_project(rel: str) -> Path:
    return PROJECT_ROOT / rel


def _materialize_style_ref(role: str, out_dir: Path, lock: dict[str, Any]) -> Path:
    info = lock["reference_roles"][role]
    src = _resolve_project(info["source"])
    if not src.exists():
        raise StyleLockError("style reference source missing: " + str(src))
    img = Image.open(src).convert("RGBA")
    crop = info.get("crop")
    if crop:
        img = img.crop(tuple(int(v) for v in crop))
    arr = np.asarray(img, dtype=np.uint8)
    if int(arr[..., 3].min()) != 255:
        raise StyleLockError("style reference crop is not fully opaque: " + role)
    out_dir.mkdir(parents=True, exist_ok=True)
    dst = out_dir / (role + ".png")
    img.save(dst, "PNG")
    return dst


def old_floor_source(name: str) -> Path:
    rollback = GAME_ROOT / "assets_map_rollback" / "tiles" / (name + ".png")
    if rollback.exists():
        return rollback
    runtime = GAME_ROOT / "assets" / "tiles" / (name + ".png")
    if runtime.exists():
        return runtime
    raise StyleLockError("old floor tile missing: " + name)


OLD_REF_BLUR_RADIUS = 8.0

## 旧参考平滑度守卫（2026-12-31 修订 b 期间补强）：
## 原断言「相邻像素最大差 < 8、均值 < 1」对 soil 的 nearest 64× 放大是**假绿**
## （nearest 下相邻差最大只有 7、均值 0.020）。nearest 块真正的特征有三条：
##   ① 块内相邻差恒为 0（interior_mean == 0）；② 64px 网格线上有明显突变；③ 块边界硬边。
## 修订 b 的 bicubic+blur8 在 15 张旧地基上最大相邻差都是 1、interior > 0.002、边界均值 ≤ 0.151。
OLD_REF_BLOCK_PX = 64  # 2048 / 32: nearest 64x leaves one 64px block per source pixel
OLD_REF_MAX_ADJACENT_DIFF = 3
OLD_REF_BOUNDARY_MEAN_LIMIT = 0.5
OLD_REF_INTERIOR_MEAN_FLOOR = 0.0005


def old_ref_block_metrics(arr: np.ndarray) -> dict[str, float]:
    """Measure nearest-block structure in the 2048 old-tile reference (hue/value/scale only)."""
    rgb = np.asarray(arr)
    if rgb.ndim != 3 or rgb.shape[0] != 2048 or rgb.shape[1] != 2048 or rgb.shape[2] < 3:
        raise StyleLockError("old ref metrics expect a 2048x2048 RGB(A) array, got " + str(rgb.shape))
    rgb = rgb[..., :3].astype(np.int16)
    horizontal = np.abs(np.diff(rgb, axis=1))
    vertical = np.abs(np.diff(rgb, axis=0))
    block = OLD_REF_BLOCK_PX
    boundary = float((horizontal[:, block - 1::block].mean()
                      + vertical[block - 1::block, :].mean()) / 2.0)
    interior = float((np.delete(horizontal, np.s_[block - 1::block], axis=1).mean()
                      + np.delete(vertical, np.s_[block - 1::block], axis=0).mean()) / 2.0)
    return {
        "max_adjacent_diff": int(max(horizontal.max(), vertical.max())),
        "boundary_mean": boundary,
        "interior_mean": interior,
    }


def old_ref_smoothness_errors(arr: np.ndarray) -> list[str]:
    """Return why an old-tile reference still looks nearest-upscaled; [] means smooth."""
    try:
        metrics = old_ref_block_metrics(arr)
    except StyleLockError as exc:
        return [str(exc)]
    errors: list[str] = []
    if metrics["max_adjacent_diff"] >= OLD_REF_MAX_ADJACENT_DIFF:
        errors.append("old ref has hard edges (max adjacent diff %d >= %d)"
                      % (metrics["max_adjacent_diff"], OLD_REF_MAX_ADJACENT_DIFF))
    if metrics["boundary_mean"] >= OLD_REF_BOUNDARY_MEAN_LIMIT:
        errors.append("old ref has 64px grid boundary spikes (boundary mean %.4f >= %.2f)"
                      % (metrics["boundary_mean"], OLD_REF_BOUNDARY_MEAN_LIMIT))
    if metrics["interior_mean"] <= OLD_REF_INTERIOR_MEAN_FLOOR:
        errors.append("old ref interior is flat (interior mean %.6f <= %.6f): nearest 64px blocks"
                      % (metrics["interior_mean"], OLD_REF_INTERIOR_MEAN_FLOOR))
    return errors


def _materialize_old_ref(name: str, out_dir: Path) -> Path:
    """Smoothly upscale the 32x32 old tile: hue/value/scale only, never its pixel blocks."""
    src = old_floor_source(name)
    img = Image.open(src).convert("RGBA")
    if img.size != (32, 32):
        raise StyleLockError("old floor tile expected 32x32, got " + str(img.size) + " for " + name)
    out_dir.mkdir(parents=True, exist_ok=True)
    dst = out_dir / ("old_" + name + "_2048.png")
    smooth = img.resize((2048, 2048), Image.Resampling.BICUBIC)
    smooth = smooth.filter(ImageFilter.GaussianBlur(radius=OLD_REF_BLUR_RADIUS))
    arr = np.asarray(smooth, dtype=np.uint8).copy()
    arr[..., 3] = 255
    Image.fromarray(arr, "RGBA").save(dst, "PNG")
    return dst


def materialize_floor_refs(pid: str, out_dir: Path | str,
                           lock: dict[str, Any] | None = None) -> list[dict[str, Any]]:
    """Write the canonical reference images for a P0 floor and return upload order."""
    data = lock if lock is not None else load_style_lock()
    out = Path(out_dir)
    name = pid_to_floor_name(pid)
    refs: list[dict[str, Any]] = []
    for role in ref_plan_for(pid, data):
        label, role_text = _ref_text(role, data)
        if role == "old":
            path = _materialize_old_ref(name, out)
        else:
            path = _materialize_style_ref(role, out, data)
        refs.append({"role": role, "label": label, "role_text": role_text,
                     "path": str(path), "name": "ref%d_%s.png" % (len(refs) + 1, role)})
    return refs


def assemble_floor_prompt(pid: str, body: str, lock: dict[str, Any] | None = None,
                          negative_extra: str = "") -> str:
    """Canonical T1 prompt: style lock + numbered ref instructions + full-bleed block + body + negative."""
    data = lock if lock is not None else load_style_lock()
    roles = ref_plan_for(pid, data)
    ref_lines = []
    for i, role in enumerate(roles, start=1):
        label, role_text = _ref_text(role, data)
        ref_lines.append("参考图%d（%s）：%s" % (i, label, role_text))
    blocks = data["blocks"]
    ref_block = data.get("ref_block_lead", "参考图说明：") + "\n" + "\n".join(ref_lines)
    if data.get("ref_block_close"):
        ref_block += "\n" + data["ref_block_close"]
    negative = blocks["negative"].strip()
    if negative_extra and negative_extra.strip():
        negative = negative + "\n" + negative_extra.strip()
    parts = [blocks["style_lock"].strip(), ref_block, blocks["t1"].strip(),
             body.strip(), negative]
    return "\n\n".join(p for p in parts if p)


def validate_style_lock(lock: dict[str, Any] | None = None) -> list[str]:
    errors: list[str] = []
    data = lock if lock is not None else load_style_lock()
    if data.get("schema_version") != 1:
        errors.append("style lock schema_version must be 1")
    for key in ("style_id", "style_name", "locked_at", "scope", "reference_roles",
                "p0_ref_plan", "old_ref", "blocks", "required_positive_terms",
                "style_gate", "generation_rules"):
        if key not in data:
            errors.append("style lock missing key " + key)
    blocks = data.get("blocks", {})
    for key in ("style_lock", "t1", "negative"):
        if not str(blocks.get(key, "")).strip():
            errors.append("style lock empty block " + key)
    positive = str(blocks.get("style_lock", "")) + "\n" + str(blocks.get("t1", ""))
    for term in data.get("required_positive_terms", []):
        if term not in positive:
            errors.append("style lock positive blocks missing required term: " + term)
    negative = str(blocks.get("negative", ""))
    for term in REQUIRED_NEGATIVE_TERMS:
        if term not in negative:
            errors.append("negative block missing required ban: " + term)
    for role, info in data.get("reference_roles", {}).items():
        src = _resolve_project(info.get("source", ""))
        if not src.exists():
            errors.append("style ref source missing for " + role + ": " + str(src))
            continue
        if not str(info.get("role", "")).strip():
            errors.append("style ref role text empty: " + role)
    old_plans = set(data.get("p0_ref_plan", {}).keys())
    if "default" not in old_plans:
        errors.append("p0_ref_plan missing default")
    if "P0_flagstone" not in old_plans:
        errors.append("p0_ref_plan must pin P0_flagstone")
    rules = data.get("generation_rules", {})
    if rules.get("single_candidate") is not True or rules.get("batch_generation") is not False:
        errors.append("generation_rules must forbid batch generation and require single candidate")
    if rules.get("manual_review") is not True:
        errors.append("generation_rules must require manual review")
    # 2026-12-31 水体试点：旧图-only 是逐张、有理由的受控例外；不允许偷偷把风格参考加回来。
    exemptions = rules.get("style_ref_exemptions", {})
    if not isinstance(exemptions, dict):
        errors.append("generation_rules.style_ref_exemptions must be an object")
    else:
        for pid, reason in exemptions.items():
            if not str(pid).startswith("P0_"):
                errors.append("style_ref_exemptions only allowed for P0 floors: " + str(pid))
            if not str(reason).strip():
                errors.append("style_ref_exemptions missing reason: " + str(pid))
            if ref_plan_for(str(pid), data) != ["old"]:
                errors.append("style_ref_exemptions " + str(pid) + " must be old-only")
    return errors


def missing_positive_terms(prompt: str, lock: dict[str, Any] | None = None) -> list[str]:
    data = lock if lock is not None else load_style_lock()
    return [t for t in data.get("required_positive_terms", []) if t not in prompt]
