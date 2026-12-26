#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""局内玻璃部件素材导出：候选整图 → 裁透明边 → 预乘 Alpha Lanczos 缩放到目标尺寸 → 生成 *_glassmask.png。

固定流程（见 doc/局内玻璃材质_长方形花边包线与Apple式背景模糊_调研与方案.md）：
  1) game_material 生成「长方形框 + 缠绕花边 + 少量冰晶，内部全透明」整图（2 候选，用户选定）；
  2) 本工具：按 alpha>阈值 裁掉透明留白，再预乘 Alpha Lanczos 缩放到组件固定尺寸；
  3) 对最终尺寸的包线图跑 ui_glass_mask.py（反向泛洪 + 断点补全 + SDF），输出遮罩/meta；
  4) 输出图覆盖旧素材前，旧素材由 _rollback/ 备份保留（本工具不删除旧文件）。

用法：
  D:\\Python\\python.exe game/tools/ui_glass_export.py <candidate.png> --size 1904x92 \\
      --out-border game/assets/ui/button/hud_skill_strip.png \\
      --out-mask game/assets/ui/button/hud_skill_strip_glassmask.png \\
      --out-meta game/data/ui/glass_masks/button.hud_skill_strip.json \\
      [--preview preview.png] [--alpha-threshold 16] [--sdf-range 32] [--source-note "job imy... #0"]
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ui_glass_mask as MaskTool

for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8")
    except Exception:
        pass


def _resize_channel(channel: np.ndarray, tw: int, th: int) -> np.ndarray:
    im = Image.fromarray(channel.astype(np.float32), mode="F")
    return np.asarray(im.resize((tw, th), Image.LANCZOS), dtype=np.float32)


def premultiplied_lanczos_resize(rgba: np.ndarray, tw: int, th: int, crop_rect: tuple[int, int, int, int]) -> np.ndarray:
    """裁切后做 alpha 预乘 Lanczos 缩放（避免透明边缘出现黑/白描边），返回 RGBA uint8。"""
    x0, y0, x1, y1 = crop_rect
    src = rgba[y0:y1, x0:x1].astype(np.float32) / 255.0
    a = src[..., 3]
    rgb_p = src[..., :3] * a[..., None]
    chans = []
    for c in range(3):
        chans.append(_resize_channel(rgb_p[..., c], tw, th))
    a_r = np.clip(_resize_channel(a, tw, th), 0.0, 1.0)
    rgb = np.zeros((th, tw, 3), dtype=np.float32)
    nz = a_r > 1e-6
    for c in range(3):
        rgb[..., c][nz] = chans[c][nz] / a_r[nz]
    out = np.zeros((th, tw, 4), dtype=np.float32)
    out[..., :3] = np.clip(rgb, 0.0, 1.0)
    out[..., 3] = a_r
    return (out * 255.0 + 0.5).astype(np.uint8)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="玻璃花边包线素材导出 + 遮罩生成")
    ap.add_argument("candidate", type=Path)
    ap.add_argument("--size", required=True, help="目标尺寸 WxH，例如 1904x92 / 252x140")
    ap.add_argument("--out-border", type=Path, required=True)
    ap.add_argument("--out-mask", type=Path, required=True)
    ap.add_argument("--out-meta", type=Path, required=True)
    ap.add_argument("--preview", type=Path, default=None)
    ap.add_argument("--alpha-threshold", type=int, default=16)
    ap.add_argument("--close-max", type=int, default=3)
    ap.add_argument("--sdf-range", type=float, default=32.0)
    ap.add_argument("--source-note", default="")
    args = ap.parse_args(argv)

    if not args.candidate.exists():
        print("[ui_glass_export][FAIL] 候选不存在：%s" % args.candidate, file=sys.stderr)
        return 2
    try:
        tw, th = [int(v) for v in args.size.lower().split("x")]
    except Exception:
        print("[ui_glass_export][FAIL] --size 需为 WxH，如 1904x92", file=sys.stderr)
        return 2
    src_im = Image.open(args.candidate).convert("RGBA")
    rgba = np.asarray(src_im, dtype=np.uint8)
    alpha = rgba[..., 3]
    ys, xs = np.where(alpha > args.alpha_threshold)
    if xs.size == 0:
        print("[ui_glass_export][FAIL] 候选在阈值下没有不透明像素", file=sys.stderr)
        return 2
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    crop_rect = (x0, y0, x1, y1)
    fitted = premultiplied_lanczos_resize(rgba, tw, th, crop_rect)
    args.out_border.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(fitted, "RGBA").save(args.out_border)

    # 对最终尺寸的包线图生成遮罩/meta（SDF 单位=最终像素；不要在缩放后的遮罩上再用）
    rc = MaskTool.main([
        str(args.out_border), "--out", str(args.out_mask), "--meta", str(args.out_meta),
        "--threshold", str(args.alpha_threshold), "--close-max", str(args.close_max),
        "--sdf-range", str(args.sdf_range),
    ] + (["--preview", str(args.preview)] if args.preview else []))
    if rc != 0:
        return rc
    meta_path = args.out_meta
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    meta["export"] = {
        "candidate_file": args.candidate.name,
        "candidate_sha256": MaskTool.sha256_file(args.candidate),
        "candidate_size": list(src_im.size),
        "crop_bbox_xyxy": list(crop_rect),
        "crop_size": [x1 - x0, y1 - y0],
        "target_size": [tw, th],
        "resize": "alpha_premultiplied_lanczos",
        "source_note": args.source_note,
    }
    meta_path.parent.mkdir(parents=True, exist_ok=True)
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    print("[ui_glass_export] OK %s -> %s (%dx%d), crop=%s, mask=%s" % (
        args.candidate.name, args.out_border.name, tw, th, crop_rect, args.out_mask.name))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
