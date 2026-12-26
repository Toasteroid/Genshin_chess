#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""ui_glass_mask.py 的离线自测（不依赖美术素材，全部用内存合成几何图形）。

用法：python game/tools/ui_glass_mask_selftest.py
依赖：Pillow + numpy + scipy（与 ui_glass_mask.py 相同）。
"""
from __future__ import annotations

import math
import sys

import numpy as np
from PIL import Image, ImageDraw

for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8")
    except Exception:
        pass
sys.path.insert(0, __file__.rsplit("\\", 1)[0].rsplit("/", 1)[0])

import ui_glass_mask as G


def _draw_scalloped_ring(w=240, h=140, gap_px=0) -> np.ndarray:
    """合成一个带扇贝边的闭合细环（仅测试几何，不是美术素材）。"""
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    cx, cy = w / 2.0, h / 2.0
    rx, ry = w * 0.40, h * 0.34
    n = 240
    outer, inner = [], []
    for i in range(n):
        t = 2.0 * math.pi * i / n
        wob = 0.035 * math.sin(7 * t + 0.4) + 0.025 * abs(math.sin(4 * t))
        outer.append((cx + rx * (1 + wob) * math.cos(t), cy + ry * (1 + wob) * math.sin(t)))
        inner.append((cx + rx * 0.86 * (1 + wob) * math.cos(t), cy + ry * 0.83 * (1 + wob) * math.sin(t)))
    d.polygon(outer + inner[::-1], fill=255)
    d.polygon(inner, fill=0)
    if gap_px > 0:
        # 在顶部中央切一个宽 gap_px 的断口（删除该处环像素）
        d.rectangle([cx - gap_px / 2.0, cy - ry - 10, cx + gap_px / 2.0, cy - ry * 0.7], fill=0)
    return np.asarray(im, dtype=np.float32) / 255.0


def _draw_rect_frame(w=220, h=130, thick=8, gap_px=0) -> np.ndarray:
    """合成像素级闭合的矩形细框（仅测试几何）。"""
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    d.rectangle([20, 20, w - 21, h - 21], fill=255)
    d.rectangle([20 + thick, 20 + thick, w - 21 - thick, h - 21 - thick], fill=0)
    if gap_px > 0:
        d.rectangle([w / 2.0 - gap_px / 2.0, 18, w / 2.0 + gap_px / 2.0, 20 + thick], fill=0)
    return np.asarray(im, dtype=np.float32) / 255.0


def _check(label: str, ok: bool, fails: list[str]) -> None:
    print(("  OK   " if ok else "  FAIL ") + label)
    if not ok:
        fails.append(label)


def main() -> int:
    fails: list[str] = []
    print("ui_glass_mask selftest")
    # 1) 像素级闭合的矩形细框：无需补断点即可围住内部；SDF 内正外负
    alpha = _draw_rect_frame()
    data = G.analyze_alpha(alpha, threshold=16, close_max=3)
    sdf = G.build_sdf(data["silhouette"])
    cy, cx = alpha.shape[0] // 2, alpha.shape[1] // 2
    _check("闭合矩形框：中心被围住 rounds=0 且内部面积>0", data["rounds"] == 0 and int(data["interior"].sum()) > 0, fails)
    _check("闭合矩形框：SDF 中心正、外部四角负", float(sdf[cy, cx]) > 0 and float(sdf[0, 0]) < 0, fails)
    _check("闭合矩形框：内部覆盖率仅轮廓内（外=0/内=1）", bool(data["silhouette"][cy, cx]) and not bool(data["silhouette"][0, 0]), fails)
    # 1b) 手绘风扇贝细环（像素级有微缝）：允许 1–3 轮膨胀补全后围住内部
    data_ring = G.analyze_alpha(_draw_scalloped_ring(), threshold=16, close_max=3)
    _check("扇贝细环：微缝经 <=3 轮补全后中心被围住", data_ring["rounds"] <= 3 and int(data_ring["interior"].sum()) > 0, fails)

    # 1c) 封闭镂空孔（openwork pocket）：旧算法把包线带内、不与中心连通的透明小孔当外部 → 边缘漏填；
    #     新算法用 binary_fill_holes 补洞：小孔不进 center interior，但进 filled_silhouette（R/SDF 覆盖）。
    im_p = Image.new("L", (220, 130), 0)
    dp = ImageDraw.Draw(im_p)
    dp.rectangle([20, 20, 199, 109], fill=255)
    dp.rectangle([36, 36, 183, 93], fill=0)      # 中心透明内部
    dp.rectangle([100, 24, 109, 31], fill=0)     # 包线带内封闭小孔（与外/中心都不连通）
    alpha_p = np.asarray(im_p, dtype=np.float32) / 255.0
    data_p = G.analyze_alpha(alpha_p, threshold=16, close_max=0)
    sdf_p = G.build_sdf(data_p["silhouette"])
    _check("封闭镂空孔：不计入中心透明内部（interior=false）", not bool(data_p["interior"][27, 105]), fails)
    _check("封闭镂空孔：补洞后进入填充轮廓（R/SDF 覆盖、filled_holes_px>0，边缘不漏填）",
           bool(data_p["filled_holes"][27, 105]) and bool(data_p["silhouette"][27, 105])
           and float(sdf_p[27, 105]) > 0.0 and int(data_p["filled_holes_px"]) >= 48
           and int(data_p["filled_holes_count"]) >= 1, fails)

    # 2) 1px 细小断口：靠 3x3 膨胀补全（反向泛洪 + 断点补全）
    alpha_gap = _draw_scalloped_ring(gap_px=1.6)
    data_gap = G.analyze_alpha(alpha_gap, threshold=16, close_max=3)
    _check("1.6px 断口：自动补全后中心被围住（rounds>=1）", data_gap["rounds"] >= 1 and int(data_gap["repaired"].sum()) > 0, fails)

    # 3) 宽断口：不能静默通过，必须报错退出
    alpha_wide = _draw_scalloped_ring(gap_px=12.0)
    failed_loudly = False
    try:
        G.analyze_alpha(alpha_wide, threshold=16, close_max=0)
    except SystemExit:
        failed_loudly = True
    _check("12px 宽断口：close_max=0 时显式失败（不静默）", failed_loudly, fails)

    # 4) 实心填充（旧不透明底板）：没有透明内部 → 内部面积 0（上层将拒绝/告警）
    filled = np.zeros((100, 160), dtype=np.float32)
    filled[20:80, 20:140] = 1.0
    data_filled = G.analyze_alpha(filled, threshold=16, close_max=0)
    _check("旧不透明底板：内部透明面积=0（不会假装是花边素材）", int(data_filled["interior"].sum()) == 0, fails)

    # 5) 包线贴画布边缘：靠虚拟 1px 外圈透明边仍可正确判定（导出裁到 bbox 后包线会贴边）
    edge = _draw_rect_frame()
    edge[0, :] = 0.0
    edge[20, :] = 255.0 / 255.0   # 矩形框上边延伸贴到画布顶部
    data_edge = G.analyze_alpha(edge, threshold=16, close_max=0)
    cy, cx = edge.shape[0] // 2, edge.shape[1] // 2
    _check("包线贴画布边缘：虚拟外圈下仍能围住中心", bool(data_edge["silhouette"][cy, cx]) and bool(data_edge["interior"][cy, cx]), fails)

    print("SELFTEST %d checks, %d failed" % (10, len(fails)))
    return 1 if fails else 0


if __name__ == "__main__":
    raise SystemExit(main())
