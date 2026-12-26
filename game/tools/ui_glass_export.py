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
    ap.add_argument("--out-mask", type=Path, default=None, help="镂空花边遮罩输出；--no-mask 时可省略")
    ap.add_argument("--out-meta", type=Path, default=None, help="meta 输出；--no-mask 时写面板导出 meta")
    ap.add_argument("--no-mask", action="store_true", help="整图面板/头像框/按钮/翼饰（已含填充或非闭合花边）：跳过遮罩生成，仅裁边+留边+预乘缩放")
    ap.add_argument("--preview", type=Path, default=None)
    ap.add_argument("--padding", type=int, default=8, help="素材画布四周透明留边（px），默认 8；必须 >0（§8 硬规则）")
    ap.add_argument("--alpha-threshold", type=int, default=16)
    ap.add_argument("--close-max", type=int, default=3)
    ap.add_argument("--sdf-range", type=float, default=32.0)
    ap.add_argument("--source-note", default="")
    args = ap.parse_args(argv)
    if not args.no_mask and (args.out_mask is None or args.out_meta is None):
        print("[ui_glass_export][FAIL] 未指定 --no-mask 时必须提供 --out-mask 与 --out-meta", file=sys.stderr)
        return 2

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
    pad = int(args.padding)
    if pad <= 0:
        print("[ui_glass_export][FAIL] --padding 必须 > 0（花边素材四周必须透明留空，见方案 §8）", file=sys.stderr)
        return 2
    if tw <= pad * 2 or th <= pad * 2:
        print("[ui_glass_export][FAIL] 目标尺寸 %dx%d 小于四周留边 %dpx" % (tw, th, pad), file=sys.stderr)
        return 2
    inner_w, inner_h = tw - pad * 2, th - pad * 2
    fitted = premultiplied_lanczos_resize(rgba, inner_w, inner_h, crop_rect)
    canvas = np.zeros((th, tw, 4), dtype=np.uint8)
    canvas[pad:pad + inner_h, pad:pad + inner_w, :] = fitted
    # 机械守卫：最外 1px 四边必须全透明
    if int(canvas[0, :, 3].max()) > 0 or int(canvas[-1, :, 3].max()) > 0 or int(canvas[:, 0, 3].max()) > 0 or int(canvas[:, -1, 3].max()) > 0:
        print("[ui_glass_export][FAIL] 导出结果最外 1px 存在非透明像素（违反 §8 留边规则）", file=sys.stderr)
        return 2
    args.out_border.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(canvas, "RGBA").save(args.out_border)

    export_meta = {
        "candidate_file": args.candidate.name,
        "candidate_sha256": MaskTool.sha256_file(args.candidate),
        "candidate_size": list(src_im.size),
        "crop_bbox_xyxy": list(crop_rect),
        "crop_size": [x1 - x0, y1 - y0],
        "target_size": [tw, th],
        "padding_px": pad,
        "inner_frame_size": [inner_w, inner_h],
        "resize": "alpha_premultiplied_lanczos",
        "source_note": args.source_note,
    }
    if args.no_mask:
        if args.out_meta is not None:
            args.out_meta.parent.mkdir(parents=True, exist_ok=True)
            args.out_meta.write_text(json.dumps({"schema_version": 1, "mode": "filled_panel_or_frame", "export": export_meta}, ensure_ascii=False, indent=2), encoding="utf-8")
        print("[ui_glass_export] OK(no-mask) %s -> %s (%dx%d, pad=%d, inner=%dx%d), crop=%s" % (
            args.candidate.name, args.out_border.name, tw, th, pad, inner_w, inner_h, crop_rect))
        return 0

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
    meta["export"] = export_meta
    meta_path.parent.mkdir(parents=True, exist_ok=True)
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    print("[ui_glass_export] OK %s -> %s (%dx%d, pad=%d, inner=%dx%d), crop=%s, mask=%s" % (
        args.candidate.name, args.out_border.name, tw, th, pad, inner_w, inner_h, crop_rect, args.out_mask.name))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
