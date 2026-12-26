#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""局内「花边包线」玻璃素材离线处理：判定包线内区 + 生成 SDF 遮罩。

用户 2026-12-27 提出的新方案：
  - 新素材只保留最外圈细细的、不规则的闭合花边包线；内部在生成阶段就是全透明；
  - 运行时由 BattleGlass 模块在包线内部做 Apple Liquid Glass 式背景模糊/折射/高光；
  - 问题：花边不规则但闭合，如何判定哪些像素在包线“内”？

本工具解决判定问题，输出运行时遮罩（*_glassmask.png）与元数据（*.json）：
  1) alpha 阈值二值化包线（默认 16/255，避免抗锯齿细边被当透明）；
  2) 反向泛洪：从画面四边出发，在“非包线”像素里做 4 邻域连通扩散；
     能到达画面边缘的是外部，到达不了且不是包线的就是被包线围住的内部；
  3) 细小断点自动补全：对包线做 3x3 膨胀（默认最多 2 轮）封住 1–2px 的生成缺口，
     每轮都重新反向泛洪直到面板中心被围住；仍不能被围住 → 报错退出（禁止静默失败）；
  5) 轮廓（内部 ∪ 补全后的包线）做欧氏距离变换得到有符号距离场 SDF：
     内部为正、外部为负（像素单位，按 sdf_range 编码到 8 位）。
     SDF 梯度给 shader 做“凸起”折射/镜片方向，SDF 等值线做内沿高光。
     【2026-12-27 第二轮改进】旧算法只把「中心连通的透明内部 ∪ 包线」当轮廓，花边镂空带里
     被藤蔓/冰晶围住但不与中心连通的透明小孔（openwork pockets）被当外部 → 边缘漏填；
     现在用 scipy.ndimage.binary_fill_holes 对轮廓补洞（从边界泛洪，到不了的封闭孔全部并入
     填充区域），SDF/R 均基于补洞后的轮廓。B 通道 = 断点补全 ∪ 封闭镂空填充（审计用）。
  6) 旧的不透明素材（内部 alpha 很高）会给出 warning，提示它不属于“包线素材”。

输出 *_glassmask.png（RGB）：
  R = 轮廓内部覆盖率（1=玻璃应填充区域，含包线下方；0=外部）
  G = 有符号距离场编码：value = 0.5 + 0.5 * clamp(sdf / sdf_range, -1, 1)
      shader 解码：sdf = (G * 2.0 - 1.0) * sdf_range（单位：像素，正=内部）
  B = 补全像素标记（1=断点膨胀补全 ∪ 封闭镂空孔填充；用于审计/调试）

用法：
  python game/tools/ui_glass_mask.py <border.png> --out <mask.png> [--meta out.json]
      [--preview preview.png] [--threshold 16] [--close-max 3] [--sdf-range 32]
依赖：Python 3 + Pillow + numpy + scipy（本机 D:\Python\python.exe 已具备）。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

FOUR_CONN = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], dtype=bool)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def fail(msg: str, code: int = 2) -> "NoReturn":
    print("[ui_glass_mask][FAIL] " + msg, file=sys.stderr)
    raise SystemExit(code)


def analyze_alpha(alpha: np.ndarray, threshold: int, close_max: int):
    """反向泛洪 + 断点补全。返回 dict（silhouette/interior/outside/repaired/rounds）。"""
    h0, w0 = alpha.shape
    # 虚拟外圈 1px 透明边：即使包线贴到素材画布边缘，外部泛洪也能从虚拟外侧绕行；
    # 分析完成后裁回原尺寸（输出几何与素材一一对应）。
    alpha = np.pad(alpha, 1, mode="constant", constant_values=0.0)
    h, w = alpha.shape
    barrier = alpha > (threshold / 255.0)
    if not barrier.any():
        fail("alpha 阈值 %d 下没有包线像素（全透明？）" % threshold)

    chosen = None
    center = (1 + h0 // 2, 1 + w0 // 2)
    for rounds in range(0, close_max + 1):
        barrier_d = ndimage.binary_dilation(barrier, structure=np.ones((3, 3), dtype=bool), iterations=rounds) if rounds > 0 else barrier.copy()
        # 4 邻域连通域；只从画面边缘的非包线像素启动（反向泛洪的向量化等价形式）
        free = ~barrier_d
        labels, count = ndimage.label(free, structure=FOUR_CONN)
        border_labels = set()
        for y in (0, h - 1):
            for x in range(w):
                if free[y, x] and labels[y, x] > 0:
                    border_labels.add(int(labels[y, x]))
        for x in (0, w - 1):
            for y in range(h):
                if free[y, x] and labels[y, x] > 0:
                    border_labels.add(int(labels[y, x]))
        outside = np.isin(labels, list(border_labels)) if border_labels else np.zeros_like(barrier_d)
        interior = free & ~outside
        cy, cx = center
        center_inside = bool(interior[cy, cx] or barrier_d[cy, cx])
        if not center_inside:
            continue
        # 主体内部 = 含面板中心的连通内部区域（排除散落在外的封闭小孔/杂点）
        center_label = int(labels[cy, cx]) if interior[cy, cx] else 0
        if center_label > 0:
            main_interior = labels == center_label
        else:
            # 中心恰好落在包线上（细包线穿过中心）：取面积最大的内部连通域
            ids, counts = np.unique(labels[interior], return_counts=True)
            main_id = int(ids[np.argmax(counts)]) if ids.size else 0
            main_interior = (labels == main_id) if main_id > 0 else interior
        silhouette0 = barrier_d | main_interior
        # 2026-12-27 改进（用户报「边缘有没填满的部分」）：花边镂空带里有大量被藤蔓/冰晶围住、
        # 但不与中心连通的透明小孔（openwork pockets）。旧算法只把「中心连通的内部 ∪ 包线」当轮廓，
        # 这些封闭小孔被当成外部 → 玻璃填充在边缘留下明显空洞。这里做「补洞」：
        # 以 silhouette0 为边界，凡是不能从画布边缘（含虚拟外圈）4/8 连通到达的非轮廓像素都并入填充；
        # 等价于 scipy.ndimage.binary_fill_holes：从外圈泛洪 → 到不了的就是被围住的孔。
        filled_silhouette = ndimage.binary_fill_holes(silhouette0)
        filled_holes = filled_silhouette & ~silhouette0
        hole_labels, hole_count = ndimage.label(filled_holes, structure=np.ones((3, 3), dtype=bool))
        silhouette = filled_silhouette
        repaired = barrier_d & ~barrier
        inner = (slice(1, 1 + h0), slice(1, 1 + w0))
        chosen = {
            "rounds": rounds,
            "barrier": barrier[inner],
            "barrier_closed": barrier_d[inner],
            "interior": main_interior[inner],
            "outside": (~silhouette)[inner],
            "silhouette": silhouette[inner],
            "repaired": repaired[inner],
            "filled_holes": filled_holes[inner],
            "filled_holes_px": int(filled_holes[inner].sum()),
            "filled_holes_count": int(hole_count),
            "all_enclosed_px": int(interior.sum()),
        }
        break

    if chosen is None:
        fail("包线未形成闭合外轮廓（中心未被围住；已在 close_max=%d 轮 3x3 膨胀内尝试）。"
             "请检查花边是否有 >%d px 的缺口，或提高 --close-max / 降低 --threshold" % (close_max, close_max * 2 + 1))
    return chosen


def build_sdf(silhouette: np.ndarray) -> np.ndarray:
    """欧氏有符号距离场：内部正、外部负（像素）。"""
    inside_dist = ndimage.distance_transform_edt(silhouette)
    outside_dist = ndimage.distance_transform_edt(~silhouette)
    return inside_dist - outside_dist


def encode_mask(silhouette: np.ndarray, sdf: np.ndarray, repaired: np.ndarray, sdf_range: float) -> np.ndarray:
    r = np.where(silhouette, 255, 0).astype(np.uint8)
    u = np.clip(sdf / max(1e-6, sdf_range), -1.0, 1.0)
    g = np.round((0.5 + 0.5 * u) * 255.0).astype(np.uint8)
    b = np.where(repaired, 255, 0).astype(np.uint8)
    return np.dstack([r, g, b])


def make_preview(rgba: np.ndarray, data: dict, sdf: np.ndarray) -> np.ndarray:
    h, w = rgba.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    checker = (((xx // 12 + yy // 12) % 2) * 34 + 36).astype(np.float32)[..., None] * np.array([1.0, 1.0, 1.0], dtype=np.float32)
    prev = checker.copy()
    border_a = rgba[..., 3:4] / 255.0
    border_rgb = rgba[..., :3].astype(np.float32)
    prev = prev * (1.0 - border_a) + border_rgb * border_a
    sil = data["silhouette"]
    # 内部：淡蓝玻璃示意 + 等距线；补全：红色；外部保持棋盘
    tint = np.array([120.0, 190.0, 255.0], dtype=np.float32)
    m = (sil & ~data["barrier"])[..., None]
    prev = np.where(m, prev * 0.55 + tint * 0.45, prev)
    lines = (np.abs(np.mod(sdf, 8.0)) < 0.8) & sil & ~data["barrier"]
    prev = np.where(lines[..., None], np.array([235.0, 245.0, 255.0], dtype=np.float32), prev)
    rep = data["repaired"][..., None]
    prev = np.where(rep, np.array([255.0, 90.0, 70.0], dtype=np.float32), prev)
    fh = data["filled_holes"][..., None]
    prev = np.where(fh, prev * 0.45 + np.array([255.0, 220.0, 80.0], dtype=np.float32) * 0.55, prev)
    prev = prev * (1.0 - border_a) + border_rgb * border_a
    return np.clip(prev, 0, 255).astype(np.uint8)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="花边包线内区判定 + SDF 遮罩生成")
    ap.add_argument("input", type=Path)
    ap.add_argument("--out", type=Path, required=True, help="输出 *_glassmask.png（RGB）")
    ap.add_argument("--meta", type=Path, default=None)
    ap.add_argument("--preview", type=Path, default=None)
    ap.add_argument("--threshold", type=int, default=16, help="alpha 阈值 0–255，默认 16")
    ap.add_argument("--close-max", type=int, default=3, help="允许 3x3 膨胀补断点的最大轮数，默认 3")
    ap.add_argument("--sdf-range", type=float, default=32.0, help="SDF 编码范围（像素），默认 32")
    ap.add_argument("--min-interior-px", type=int, default=64)
    args = ap.parse_args(argv)

    if not args.input.exists():
        fail("输入不存在：%s" % args.input)
    img = Image.open(args.input).convert("RGBA")
    rgba = np.asarray(img, dtype=np.uint8)
    alpha = rgba[..., 3].astype(np.float32) / 255.0
    h, w = alpha.shape
    t0 = time.time()
    data = analyze_alpha(alpha, args.threshold, args.close_max)
    sdf = build_sdf(data["silhouette"])
    interior_px = int(data["interior"].sum())
    silhouette_px = int(data["silhouette"].sum())
    repaired_px = int(data["repaired"].sum())
    if interior_px < args.min_interior_px:
        fail("围住的内部面积过小（%d px < %d）；疑似缺口/误判" % (interior_px, args.min_interior_px))
    # 内部是否在素材里本来就是透明的（新规范）；若内部大量不透明 → 旧的不透明素材告警（不阻止分析）
    interior_alpha = alpha[data["interior"]]
    opaque_ratio = float((interior_alpha > 0.25).mean()) if interior_alpha.size else 1.0
    warnings = []
    if opaque_ratio > 0.10:
        warnings.append("interior alpha 不透明占比 %.1f%%：这不像“内部全透明”的花边素材，疑似旧不透明素材" % (opaque_ratio * 100.0))
    if bool(data["barrier"][h // 2, w // 2]):
        warnings.append("面板中心落在包线(不透明像素)上：素材可能不是“外圈细包线 + 透明内部”，或内部被填实")
    touches_edge = bool(alpha[0, :].max() > (args.threshold / 255.0) or alpha[-1, :].max() > (args.threshold / 255.0)
                        or alpha[:, 0].max() > (args.threshold / 255.0) or alpha[:, -1].max() > (args.threshold / 255.0))
    if touches_edge:
        warnings.append("花边触及素材画布边缘：违反 §8 透明留边规则（导出必须留 padding>=8px）")
    if data["rounds"] > 0:
        warnings.append("包线存在细小断点：3x3 膨胀 %d 轮补全 %d px" % (data["rounds"], repaired_px))
    hole_band = data["repaired"] | data["filled_holes"]
    mask = encode_mask(data["silhouette"], sdf, hole_band, args.sdf_range)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(mask, "RGB").save(args.out)
    if args.preview is not None:
        args.preview.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(make_preview(rgba, data, sdf), "RGB").save(args.preview)
    meta = {
        "schema_version": 1,
        "source": args.input.name,
        "source_sha256": sha256_file(args.input),
        "source_size": [w, h],
        "mask": args.out.name,
        "mask_sha256": sha256_file(args.out),
        "channels": {"R": "silhouette_coverage", "G": "sdf_encoded", "B": "repaired_gap_and_filled_hole_px"},
        "alpha_threshold": args.threshold,
        "close_iterations_used": data["rounds"],
        "close_max": args.close_max,
        "repaired_px": repaired_px,
        "main_interior_px": interior_px,
        "interior_px": interior_px,
        "filled_holes_px": int(data["filled_holes_px"]),
        "filled_holes_count": int(data["filled_holes_count"]),
        "fill_region_px": silhouette_px,
        "silhouette_px": silhouette_px,
        "interior_alpha_opaque_ratio": round(opaque_ratio, 4),
        "sdf_range_px": args.sdf_range,
        "center_inside": True,
        "touches_canvas_edge": touches_edge,
        "warnings": warnings,
        "elapsed_ms": int((time.time() - t0) * 1000),
    }
    if args.meta is not None:
        args.meta.parent.mkdir(parents=True, exist_ok=True)
        args.meta.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    print("[ui_glass_mask] OK %dx%d silhouette=%d interior=%d repaired=%d holes=%d/%dpx rounds=%d in %dms%s" % (
        w, h, silhouette_px, interior_px, repaired_px, int(data["filled_holes_count"]), int(data["filled_holes_px"]), data["rounds"], meta["elapsed_ms"],
        ("; WARN: " + " | ".join(warnings)) if warnings else ""))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
