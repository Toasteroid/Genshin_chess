"""Unit tests for map HD tooling (M0). Run with: python -m unittest test_hd_algorithms.py"""
from __future__ import annotations

import hashlib
import json
import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from hd_alpha import alpha_metrics, alpha_pair_edge
from hd_adjacency import build_oag, role_label_from_mask
from hd_geometry import (GeometryError, apply_master_plan, aspect_contract, check_ratio,
                         make_lod, master_plan_for_asset, validate_runtime_texture)
from hd_floors import (FLOOR_P0_NAMES, FloorError, clean_floor_frame, find_opaque_inset,
                       make_runtime_lod)
from hd_backfill import apply_runtime, rollback_runtime
from hd_manifest import set_anchor, validate_manifest_schema
from hd_seam import (blend_axis_seam, roll_mirror_crossfade, seam_metrics, toroidal_detrend, repair_t1)
from hd_style_lock import (assemble_floor_prompt, load_style_lock, materialize_floor_refs,
                           missing_positive_terms, old_floor_source, old_ref_smoothness_errors,
                           ref_plan_for, validate_style_lock)
from hd_t2_edges import (canonical_edge_band, canonicalize_straight, conform_edge_to_canonical, conform_piece_variant, seam_pair_pass, straight_axis)
from hd_spec import (GAME_ROOT, assemble_prompt, load_config, load_manifest, load_plan, load_prompts,
                     validate_specs)


def tileable_pattern(L=256, base=128.0, amp=18.0):
    x = np.arange(L, dtype=np.float64)[None, :] / L * 2.0 * np.pi
    y = np.arange(L, dtype=np.float64)[:, None] / L * 2.0 * np.pi
    # High-frequency wrapping pattern: keeps the 16x16 low-frequency field flat.
    v = base + amp * np.sin(16.0 * x) * np.cos(16.0 * y) + 0.6 * amp * np.sin(24.0 * x + 24.0 * y)
    rgb = np.stack([v, v * 0.96, v * 0.9], axis=-1)
    return np.clip(np.rint(rgb), 0, 255).astype(np.uint8)


def rgba_from_rgb(rgb, alpha=255):
    h, w, _ = rgb.shape
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = rgb
    out[..., 3] = alpha
    return out


class SpecTests(unittest.TestCase):
    def test_specs_valid(self):
        self.assertEqual(validate_specs(), [])

    def test_plan_and_prompts(self):
        plan = load_plan()
        prompts = load_prompts()
        self.assertEqual(len(plan["assets"]), 67)
        self.assertEqual(sum(1 for a in plan["assets"] if a["class"] == "T1"), 15)
        self.assertEqual(sum(1 for a in plan["assets"] if a["class"] == "T2"), 51)
        self.assertEqual(sum(1 for a in plan["assets"] if a["class"] == "T0"), 1)
        self.assertEqual(len(prompts["assets"]), 67)
        self.assertEqual(len(plan["anchors"]), 5)
        self.assertFalse(any("void.png" in a["path"] for a in plan["assets"]))

    def test_assemble_prompts(self):
        master = assemble_prompt("STYLE_MASTER_01")
        self.assertIn("风格母图", master)
        self.assertNotIn("STYLE_BLOCK", master)
        soil = assemble_prompt("P0_soil")
        self.assertIn("清透水彩", soil)
        self.assertIn("四方连续", soil)
        self.assertIn("大块柔和、平静的水彩色块", soil)
        self.assertIn("不要砂砾", soil)
        self.assertIn("明显噪点", soil)
        self.assertIn("不要文字", soil)
        self.assertIn("参考图1（风格母图局部）", soil)
        self.assertIn("参考图2（旧地基贴图）", soil)
        flag = assemble_prompt("P0_flagstone")
        self.assertIn("参考图1（风格母图局部）", flag)
        self.assertIn("参考图2（同画风石质风格锚点局部）", flag)
        self.assertIn("参考图3（旧地基贴图）", flag)
        self.assertIn("日式 Galgame 手绘风格占比必须高于写实质感", flag)
        wall = assemble_prompt("P1_bricks__r1c2")
        self.assertIn("横向直墙拼片", wall)
        self.assertIn("参考图1为旧拼片", wall)
        self.assertIn("外轮廓可以自由美化", wall)
        self.assertIn("不得超出所在逻辑格", wall)
        door = assemble_prompt("P1_door")
        self.assertIn("一扇独立的旧木门", door)
        self.assertIn("参考图1为旧门", door)
        self.assertIn("25%", door)
        anchor = assemble_prompt("ANCHOR_bricks")
        self.assertIn("手工石砖墙", anchor)
        self.assertIn("参考图1为全局风格母图", anchor)
        self.assertNotIn("NEG_BLOCK", anchor)

    def test_reference_priority_and_policy(self):
        cfg = load_config()
        prompts = load_prompts()
        self.assertEqual(cfg["t2"]["thresholds"]["alpha_iou"], 0.0)
        self.assertEqual(cfg["t0"]["thresholds"]["alpha_iou"], 0.0)
        self.assertIn("edge_band", cfg["t2"])
        self.assertIn("rgb_pair", cfg["t2"]["edge_thresholds"])
        for k in ("fence", "tree", "door", "grass", "flower"):
            self.assertIn(k, cfg["visual_policy"]["no_silhouette_contract_for"])
        self.assertIn("tree", cfg["visual_policy"]["placement_contract"])
        self.assertEqual(cfg["t1"]["thresholds"]["lowfreq_range"], 50.0)
        self.assertIn("flat albedo only", cfg["visual_policy"]["lighting_policy"])
        self.assertTrue(cfg["visual_policy"]["style_master_is_reference_only"])
        self.assertIn("rich", cfg["visual_policy"]["decor_density"])
        t2 = prompts["assets"]["P1_bricks__r1c2"]
        self.assertEqual(len(t2["refs"]), 1)
        self.assertTrue(t2["refs"][0].startswith("old:"))
        t0 = prompts["assets"]["P1_door"]
        self.assertEqual(len(t0["refs"]), 1)
        self.assertTrue(t0["refs"][0].startswith("old:"))
        lock = load_style_lock()
        self.assertEqual(cfg["style_lock"]["path"], "tools/map_assets/hd_style_lock.json")
        self.assertIn("style master", cfg["visual_policy"]["reference_priority_p0"])
        self.assertTrue(cfg["visual_policy"]["style_master_is_reference_only"])
        self.assertEqual(lock["approved_sample"]["job_id"], "imyb64v8ce4352b")
        self.assertEqual(lock["approved_sample"]["score"], 65)
        for pid in ("P0_soil", "P0_flagstone", "P0_woodfloor"):
            self.assertTrue(prompts["assets"][pid].get("uses_style_lock"))
            self.assertNotIn("type_block", prompts["assets"][pid])
        # retired T1 prompt blocks must not come back (style lock is the single source)
        for retired in ("STYLE_BLOCK_T1", "T1_TILE_BLOCK", "REF_INSTRUCTION_T1"):
            self.assertNotIn(retired, prompts["blocks"])


class GeometryTests(unittest.TestCase):
    def setUp(self):
        self.cfg = load_config()

    def test_aspect_and_ratio(self):
        self.assertEqual(aspect_contract(32, 32), (1, 1))
        self.assertEqual(aspect_contract(32, 64), (1, 2))
        self.assertEqual(aspect_contract(96, 64), (3, 2))
        self.assertTrue(check_ratio(2048, 2048, 32, 32))
        self.assertTrue(check_ratio(1024, 2048, 32, 64))
        self.assertFalse(check_ratio(1024, 1024, 32, 64))
        self.assertFalse(check_ratio(2048, 2048, 32, 64))

    def test_t1_strict_square(self):
        ok = master_plan_for_asset(32, 32, "T1", 2048, 2048, self.cfg)
        self.assertEqual(ok["master_size"], [2048, 2048])
        self.assertEqual(ok["master_scale"], 64)
        self.assertIsNone(ok["crop"])
        with self.assertRaises(GeometryError):
            master_plan_for_asset(32, 32, "T1", 1024, 1024, self.cfg)
        with self.assertRaises(GeometryError):
            master_plan_for_asset(32, 32, "T1", 2048, 1536, self.cfg)
        with self.assertRaises(GeometryError):
            master_plan_for_asset(32, 32, "T2", 2048, 1536, self.cfg)

    def test_t0_crop_integer(self):
        pl = master_plan_for_asset(32, 64, "T0", 1024, 2048, self.cfg)
        self.assertEqual(pl["master_size"], [1024, 2048])
        self.assertEqual(pl["master_scale"], 32)
        self.assertEqual(pl["crop"], [0, 0, 1024, 2048])
        big = master_plan_for_asset(96, 64, "T3", 1536, 1024, self.cfg)
        self.assertEqual(big["master_size"], [1536, 1024])
        self.assertEqual(big["crop"], [0, 0, 1536, 1024])
        # 1:1 bucket for 1:2 target => >10% error => reject
        with self.assertRaises(GeometryError):
            master_plan_for_asset(32, 64, "T0", 2048, 2048, self.cfg)
        img = Image.new("RGBA", (1024, 2048), (10, 20, 30, 255))
        out = apply_master_plan(img, pl, 32, 64)
        self.assertEqual(out.size, (1024, 2048))

    def test_lod_opaque_and_alpha(self):
        rgb = tileable_pattern(32)
        master = Image.fromarray(rgba_from_rgb(rgb), "RGBA")
        lod = make_lod(master, 32, 32, 8)
        self.assertEqual(lod.size, (256, 256))
        self.assertEqual(lod.mode, "RGBA")
        validate_runtime_texture(lod.size, 32, 32, 8)
        # alpha premultiplied path
        arr = rgba_from_rgb(rgb, alpha=0)
        arr[:16, :, 3] = 255
        half = Image.fromarray(arr, "RGBA")
        lod2 = make_lod(half, 32, 32, 8)
        self.assertEqual(lod2.size, (256, 256))
        out = np.asarray(lod2)
        self.assertTrue(int(out[:100, :, 3].min()) > 200)
        self.assertTrue(int(out[-100:, :, 3].max()) < 60)
        self.assertLessEqual(int(out[-4:, :, :3].max()), 8)


class SeamTests(unittest.TestCase):
    def setUp(self):
        self.cfg = load_config()

    def test_tileable_pattern_passes(self):
        img = Image.fromarray(rgba_from_rgb(tileable_pattern(256)), "RGBA")
        m = seam_metrics(img, self.cfg)
        self.assertIn("L64", m)
        self.assertIn("L256", m)
        self.assertTrue(m["pass"], m)

    def test_hard_seam_fails(self):
        rgb = tileable_pattern(256).astype(np.float64)
        rgb[:, :128, :] += 35.0
        img = Image.fromarray(rgba_from_rgb(np.clip(rgb, 0, 255).astype(np.uint8)), "RGBA")
        m = seam_metrics(img, self.cfg)
        self.assertFalse(m["pass"])
        self.assertTrue(any("rgb" in f or "rescore" in f or "L" in f for f in m["failures"]))

    def test_detrend_reduces_vignette_and_preserves_alpha(self):
        rgb = tileable_pattern(256).astype(np.float64)
        H = W = 256
        yy, xx = np.mgrid[0:H, 0:W]
        r2 = ((xx - W / 2.0) ** 2 + (yy - H / 2.0) ** 2) / ((W / 2.0) ** 2)
        vign = 30.0 * r2
        arr = np.zeros((H, W, 4), dtype=np.uint8)
        arr[..., :3] = np.clip(rgb + vign[..., None], 0, 255).astype(np.uint8)
        arr[..., 3] = 255
        arr[0, 0, 3] = 120
        img = Image.fromarray(arr, "RGBA")
        out = toroidal_detrend(img, 0.08)
        oa = np.asarray(out, dtype=np.float64)
        ia = arr.astype(np.float64)
        self.assertLess(float(np.abs(oa[..., 3] - ia[..., 3]).max()), 1.0)
        self.assertLess(abs(float(oa[..., :3].mean() - ia[..., :3].mean())), 1.5)
        m_before = seam_metrics(img, self.cfg)
        m_after = seam_metrics(out, self.cfg)
        self.assertLess(m_after["lowfreq_range"], m_before["lowfreq_range"])

    def test_mirror_repairs_outer_seam_and_keeps_inside(self):
        L = 256
        rgb = tileable_pattern(L).astype(np.float64)
        # linear ramp creates a large wrap-around discontinuity at the outer seam
        ramp = np.linspace(0.0, 45.0, L, endpoint=True)[None, :, None]
        base = np.clip(rgb + ramp, 0, 255).astype(np.uint8)
        arr = rgba_from_rgb(base, alpha=255)
        img = Image.fromarray(arr, "RGBA")
        before = seam_metrics(img, self.cfg)
        fixed, info = roll_mirror_crossfade(img, 0.0625, 4, 128, 0.5)
        after = seam_metrics(fixed, self.cfg)
        self.assertLess(after["L256"]["rgb"], before["L256"]["rgb"])
        self.assertGreater(info["band_repaint"], 0.0)
        # alpha untouched and deep interior bit-identical
        fa = np.asarray(fixed)
        self.assertEqual(int(np.abs(fa[..., 3].astype(int) - arr[..., 3].astype(int)).max()), 0)
        h = info["band_half_px"]
        if 2 * h < L:
            self.assertTrue(np.array_equal(fa[h:L - h, h:L - h, :], arr[h:L - h, h:L - h, :]))

    def test_repair_mirror_allowed_vs_disallowed(self):
        L = 256
        rgb = tileable_pattern(L).astype(np.float64)
        ramp = np.linspace(0.0, 50.0, L, endpoint=True)[None, :, None]
        arr = rgba_from_rgb(np.clip(rgb + ramp, 0, 255).astype(np.uint8), 255)
        img = Image.fromarray(arr, "RGBA")
        self.assertFalse(seam_metrics(img, self.cfg)["pass"])
        res_allowed = repair_t1(img, "soil", self.cfg)
        if not res_allowed["ok"]:
            self.assertIn("mirror", res_allowed["repair_used"])
        else:
            self.assertTrue(res_allowed["after"]["pass"])
            self.assertLessEqual(res_allowed["band_repaint"], 15.0)
        cfg2 = json.loads(json.dumps(self.cfg))
        cfg2["t1"]["mirror_allowed_names"] = [n for n in cfg2["t1"]["mirror_allowed_names"] if n != "woodfloor"]
        res_disallowed = repair_t1(img, "woodfloor", cfg2)
        self.assertFalse(res_disallowed["ok"])
        self.assertIn("mirror_disallowed", " ".join(res_disallowed["failures"]))


class AlphaTests(unittest.TestCase):
    def _old_and_master(self, mask, scale=64):
        old = np.zeros((32, 32, 4), dtype=np.uint8)
        old[..., 0] = 160
        old[..., 1] = 140
        old[..., 2] = 120
        old[..., 3] = mask
        master = np.asarray(Image.fromarray(old, "RGBA").resize((32 * scale, 32 * scale), Image.Resampling.NEAREST))
        return Image.fromarray(old, "RGBA"), Image.fromarray(master.copy(), "RGBA")

    def test_identical_alpha_passes(self):
        mask = np.zeros((32, 32), dtype=np.uint8)
        mask[6:26, 8:24] = 255
        old, master = self._old_and_master(mask)
        m = alpha_metrics(master, old, load_config())
        self.assertTrue(m["pass"], m)
        self.assertGreaterEqual(m["alpha_iou"], 0.98)
        self.assertEqual(m["bbox_delta"], 0)

    def test_shrunk_alpha_is_recorded_not_gated(self):
        # 2026-12-31: silhouette/old-alpha IoU is NOT a gate for fences/trees/door/plants;
        # only record it for information. Clean alpha edge spill remains gated.
        mask = np.zeros((32, 32), dtype=np.uint8)
        mask[6:26, 8:24] = 255
        old, _ = self._old_and_master(mask)
        small = np.zeros((32, 32), dtype=np.uint8)
        small[12:20, 12:20] = 255
        _, master2 = self._old_and_master(small)
        m = alpha_metrics(master2, old, load_config())
        self.assertLess(m["alpha_iou"], 0.5)
        self.assertTrue(m["pass"], m)
        self.assertNotIn("alpha_iou", m["failures"])

    def test_small_ornament_protrusion_allowed(self):
        mask = np.zeros((32, 32), dtype=np.uint8)
        mask[6:26, 8:24] = 255
        old, _ = self._old_and_master(mask)
        bulged = mask.copy()
        bulged[15:17, 24:26] = 255  # tiny 2x2 protrusion within the cell
        mask2 = np.zeros((32, 32), dtype=np.uint8)
        mask2[6:26, 8:24] = 255
        mask2[15:17, 24:26] = 255
        _, master = self._old_and_master(mask2)
        m = alpha_metrics(master, old, load_config())
        self.assertTrue(m["pass"], m)
        self.assertLessEqual(m["bbox_delta"], 2)
        self.assertGreaterEqual(m["alpha_iou"], 0.95)

    def test_green_spill_detected(self):
        mask = np.zeros((32, 32), dtype=np.uint8)
        mask[6:26, 8:24] = 255
        old, master = self._old_and_master(mask)
        arr = np.asarray(master).copy()
        # paint a thin semi-transparent green fringe around the silhouette
        alpha = arr[..., 3]
        fringe = (alpha == 0)
        arr[..., 3] = np.where(fringe & (np.roll(alpha, 1, axis=1) > 0), 120, arr[..., 3])
        arr[..., 0] = np.where(fringe & (np.roll(alpha, 1, axis=1) > 0), 0, arr[..., 0])
        arr[..., 1] = np.where(fringe & (np.roll(alpha, 1, axis=1) > 0), 255, arr[..., 1])
        arr[..., 2] = np.where(fringe & (np.roll(alpha, 1, axis=1) > 0), 0, arr[..., 2])
        m = alpha_metrics(Image.fromarray(arr, "RGBA"), old, load_config())
        self.assertIn("green_spill_ratio", m["failures"])

    def test_pair_edge_identical_high(self):
        mask = np.zeros((32, 32), dtype=np.uint8)
        mask[4:28, 6:26] = 255
        _, a = self._old_and_master(mask)
        edge = alpha_pair_edge(a, a, "E", 256, 4)
        self.assertEqual(edge["rgb_pair"], 0.0)
        self.assertEqual(edge["alpha_pair"], 0.0)
        self.assertEqual(edge["silhouette_overlap_edge"], 1.0)


class AdjacencyAndManifestTests(unittest.TestCase):
    def test_oag(self):
        oag = build_oag()
        self.assertEqual(oag["maps"], 5)
        self.assertEqual(oag["wall_cells"], 3639)
        self.assertEqual(oag["p1_piece_paths_observed"], 51)
        self.assertEqual(oag["p1_p1_edge_count"], 340)
        # known drift: 10 hand-edited cells in each training-ground map (seen by inventory)
        self.assertEqual(oag["role_mismatch_total"], 20)
        self.assertEqual(role_label_from_mask(10), "r1c2")
        self.assertEqual(role_label_from_mask(5), "r2c1")
        keys = {(e["family_a"], e["piece_a"], e["side"], e["family_b"], e["piece_b"]) for e in oag["p1_p1_edges"]}
        self.assertIn(("bricks", "r1c2", "E", "bricks", "r1c2"), keys)
        self.assertTrue(all(e["count"] > 0 for e in oag["p1_p1_edges"]))

    def test_manifest_empty_and_anchor_roundtrip(self):
        manifest = load_manifest()
        self.assertEqual(validate_manifest_schema(manifest), [])
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "manifest.json"
            path.write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
            updated = set_anchor("STYLE_MASTER_01", {
                "prompt_id": "STYLE_MASTER_01", "status": "pending_review",
                "approved": False, "job_id": "map_hd_STYLE_MASTER_01",
            }, path)
            self.assertIn("STYLE_MASTER_01", updated["anchors"])
            self.assertEqual(updated["anchors"]["STYLE_MASTER_01"]["status"], "pending_review")

    def test_approved_assets_are_consistent(self):
        # 已定稿资产（approved_assets）：approved job ↔ 母版/LOD/回滚备份 ↔ manifest ↔ 风格锁 一致；
        # 运行时回填已执行（2026-12-31 第一批）：runtime 必须等于 LOD 256，回滚备份必须是旧 32×32 原件。
        def sha(p: Path) -> str:
            return hashlib.sha256(p.read_bytes()).hexdigest()

        lock = load_style_lock()
        approved_assets = lock.get("approved_assets", {})
        self.assertIn("P0_soil", approved_assets)
        manifest = load_manifest()
        for pid, approved in approved_assets.items():
            name = pid[3:] if pid.startswith("P0_") else pid
            entry = manifest.get("assets", {}).get("res://assets/tiles/%s.png" % name)
            self.assertIsNotNone(entry, "manifest must register " + name)
            self.assertEqual(entry["job_id"], approved["job_id"], name)
            self.assertTrue(entry["approved"], name)
            self.assertEqual(entry["prompt_revision"], lock["prompt_revision"], name)
            self.assertEqual(entry["status"], "applied", name)
            master = GAME_ROOT / "assets_map_master" / "tiles" / (name + ".png")
            lod = GAME_ROOT / "assets_map_master" / "lod256" / "tiles" / (name + ".png")
            rollback = GAME_ROOT / "assets_map_rollback" / "tiles" / (name + ".png")
            runtime = GAME_ROOT / "assets" / "tiles" / (name + ".png")
            self.assertEqual(sha(master), entry["master_sha256"], name)
            self.assertEqual(sha(lod), entry["lod_sha256"], name)
            self.assertEqual(sha(rollback), entry["original_sha256"], name)
            self.assertEqual(sha(runtime), entry["lod_sha256"],
                             name + ": runtime must be the applied LOD 256 (rollback: assets_map_rollback)")
            self.assertEqual(entry["runtime_sha256"], entry["lod_sha256"], name)
            self.assertEqual(Image.open(master).size, (2048, 2048), name)
            self.assertEqual(Image.open(lod).size, (256, 256), name)
            self.assertEqual(Image.open(runtime).size, (256, 256), name)
            self.assertEqual(entry["runtime_size"], entry["original_size"], name)
            self.assertTrue(entry["runtime_written"], name)
        self.assertEqual(lock["style_experiments"][0]["selected"]["job_id"],
                         approved_assets["P0_soil"]["job_id"])
        for key in ("B", "C", "D"):
            cand = next(c for c in lock["style_experiments"][0]["candidates"] if c["key"] == key)
            self.assertEqual(cand["status"], "not_selected")

    def test_water_shallow_salvage_is_approved_with_provenance(self):
        # 2026-12-31 用户审核通过：采用 v3 旧图-only 试点的底色锚定打捞 std 6.1（非模型原生输出）。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_watershallowramp")
        self.assertIsNotNone(approved, "P0_watershallowramp must be approved after user accepted salvage")
        self.assertEqual(approved["job_id"], "imyb9pa9f5017fd")
        self.assertEqual(approved["salvage"]["target_std"], 6.1)
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/watershallowramp.png"]
        self.assertEqual(entry["job_id"], "imyb9pa9f5017fd")
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertIn("salvage", entry["repair_used"])
        self.assertEqual(entry["salvage"]["source_job_id"], "imyb9pa9f5017fd")
        master = GAME_ROOT / "assets_map_master" / "tiles" / "watershallowramp.png"
        img = Image.open(master).convert("RGBA")
        self.assertEqual(img.size, (2048, 2048))
        self.assertEqual(int(np.asarray(img)[..., 3].min()), 255)
        m = seam_metrics(img, load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)
        mean = [float(np.asarray(img)[..., k].mean()) for k in range(3)]
        for got, want in zip(mean, (86.8, 96.4, 98.6)):
            self.assertAlmostEqual(got, want, delta=0.5)

    def test_water_depth_gradient_is_approved_for_gameplay(self):
        # 2026-12-31 用户指示：深水比浅水更深、海洋再深，必须能在战棋里看清边缘跳变。
        # 三档都由浅水定稿均值平移派生；本测试锁定目标色阶、接缝门禁与溯源，防止以后调色漂移。
        lock = load_style_lock()
        manifest = load_manifest()
        order = ["watershallowramp", "waterdeepramp", "ocean"]
        targets = {
            "watershallowramp": [86.73, 96.31, 98.53],
            "waterdeepramp": [63.73, 78.31, 101.53],
            "ocean": [39.73, 55.31, 87.53],
        }
        lums = []
        means = []
        for name in order:
            entry = manifest["assets"]["res://assets/tiles/%s.png" % name]
            approved = lock["approved_assets"]["P0_" + name]
            self.assertEqual(entry["job_id"], approved["job_id"], name)
            self.assertTrue(entry["approved"], name)
            self.assertEqual(entry["status"], "applied", name)
            self.assertTrue(entry["runtime_written"], name)
            if name == "watershallowramp":
                self.assertTrue(entry.get("salvage"), name)
            else:
                self.assertTrue(entry.get("derived"), name)
                self.assertEqual(entry["derived"]["derived_from"], "res://assets_map_master/tiles/watershallowramp.png", name)
            master = GAME_ROOT / "assets_map_master" / "tiles" / (name + ".png")
            img = Image.open(master).convert("RGB")
            arr = np.asarray(img, dtype=np.float64)
            mean = [float(arr[..., k].mean()) for k in range(3)]
            for got, want in zip(mean, targets[name]):
                self.assertAlmostEqual(got, want, delta=1.5, msg=name)
            lums.append(0.2126 * mean[0] + 0.7152 * mean[1] + 0.0722 * mean[2])
            means.append(mean)
            m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
            self.assertTrue(m["pass"], name + ": " + ",".join(m["failures"]))
            self.assertLessEqual(m["lowfreq_range"], 50.0, name)
        # 明显的明度阶梯（游戏性要求）：浅水→深水、深水→海洋都至少 15 个亮度单位，色距 > 25。
        self.assertGreater(lums[0] - lums[1], 15.0)
        self.assertGreater(lums[1] - lums[2], 18.0)
        self.assertGreater(float(np.linalg.norm(np.array(means[0]) - np.array(means[1]))), 25.0)
        self.assertGreater(float(np.linalg.norm(np.array(means[1]) - np.array(means[2]))), 30.0)

    def test_mossy_salvage_is_approved_with_provenance(self):
        # 2026-12-31 用户审核通过：mossy raw 风格未过（含不透明圆角白边），采用 crop 128 + 底色/对比锚定 std 13 打捞。
        # 该守卫同时锁住：来源 job、crop 去白角、底色/对比、接缝与「角块不再接近白」——正是本次漏检的门禁洞。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_mossy")
        self.assertIsNotNone(approved, "P0_mossy must be approved after user accepted salvage_crop std 13")
        self.assertEqual(approved["job_id"], "imybaawwu290344")
        self.assertEqual(approved["salvage"]["target_std"], 13.0)
        self.assertEqual(approved["salvage"]["crop_inset"], 128)
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/mossy.png"]
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertIn("salvage", entry["repair_used"])
        self.assertTrue(entry["frame"]["trimmed"])
        self.assertEqual(entry["frame"]["inset"], 128)
        master = GAME_ROOT / "assets_map_master" / "tiles" / "mossy.png"
        img = Image.open(master).convert("RGB")
        arr = np.asarray(img, dtype=np.float64)
        mean = [float(arr[..., k].mean()) for k in range(3)]
        for got, want in zip(mean, (83.36, 67.97, 59.66)):
            self.assertAlmostEqual(got, want, delta=1.0)
        # 不透视白角守卫：角块均值必须回到旧图量级（raw 是 ~250；旧图 ~83）。
        self.assertLess(float(arr[:40, :40].mean()), 120.0)
        self.assertLess(float(arr[-40:, -40:].mean()), 120.0)
        m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)

    def test_soilrich_is_approved_with_frame_trim_and_gate(self):
        # 2026-12-31 用户审核通过：soilrich raw 定稿。锁住来源 job、透明边框裁切、旧图均值、门禁与无白角。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_soilrich")
        self.assertIsNotNone(approved, "P0_soilrich must be approved after user accepted raw")
        self.assertEqual(approved["job_id"], "imybakis6bc0394")
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/soilrich.png"]
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertTrue(entry["frame"]["trimmed"])
        self.assertEqual(entry["frame"]["inset"], 114)
        master = GAME_ROOT / "assets_map_master" / "tiles" / "soilrich.png"
        img = Image.open(master).convert("RGB")
        arr = np.asarray(img, dtype=np.float64)
        mean = [float(arr[..., k].mean()) for k in range(3)]
        # 最终母版（裁切 114 + repair 后）的实测，不是 raw 的 74.4/59.6/50.2；仍接近旧图 73.0/59.1/48.1。
        for got, want in zip(mean, (79.88, 64.05, 54.01)):
            self.assertAlmostEqual(got, want, delta=1.0)
        self.assertLess(float(arr[:40, :40].mean()), 150.0)
        self.assertLess(float(arr[-40:, -40:].mean()), 150.0)
        m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)

    def test_packeddirt_salvage_crop_exception_is_approved(self):
        # 2026-12-31 用户审核通过：packeddirt 采用 crop 281 例外打捞 std 17（更花）。
        # 锁住：来源 job、crop 281 例外（超 10%）、std 17、旧图均值、无白角与门禁。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_packeddirt")
        self.assertIsNotNone(approved, "P0_packeddirt must be approved after user accepted crop-281 salvage std 17")
        self.assertEqual(approved["job_id"], "imybasagn4acb67")
        self.assertEqual(approved["salvage"]["target_std"], 17.0)
        self.assertEqual(approved["salvage"]["crop_inset"], 281)
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/packeddirt.png"]
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertIn("salvage", entry["repair_used"])
        self.assertTrue(entry["frame"]["trimmed"])
        self.assertEqual(entry["frame"]["inset"], 281)
        master = GAME_ROOT / "assets_map_master" / "tiles" / "packeddirt.png"
        img = Image.open(master).convert("RGB")
        arr = np.asarray(img, dtype=np.float64)
        mean = [float(arr[..., k].mean()) for k in range(3)]
        for got, want in zip(mean, (107.5, 88.84, 73.52)):
            self.assertAlmostEqual(got, want, delta=1.0)
        self.assertLess(float(arr[:40, :40].mean()), 160.0)
        self.assertLess(float(arr[-40:, -40:].mean()), 160.0)
        m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)

    def test_pavedtile_v2_coarse_salvage_is_approved(self):
        # 2026-12-31 用户反馈「颗粒度太细」→ 重做 v2（2×2 大块石板/粗砖缝），用户审核通过 std 11 打捞。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_pavedtile")
        self.assertIsNotNone(approved, "P0_pavedtile must be approved after user accepted v2 coarse salvage std 11")
        self.assertEqual(approved["job_id"], "imybb9c3u10beec")
        self.assertEqual(approved["salvage"]["target_std"], 11.0)
        self.assertEqual(approved["salvage"]["crop_inset"], 163)
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/pavedtile.png"]
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertIn("salvage", entry["repair_used"])
        self.assertTrue(entry["frame"]["trimmed"])
        self.assertEqual(entry["frame"]["inset"], 163)
        master = GAME_ROOT / "assets_map_master" / "tiles" / "pavedtile.png"
        img = Image.open(master).convert("RGB")
        arr = np.asarray(img, dtype=np.float64)
        mean = [float(arr[..., k].mean()) for k in range(3)]
        for got, want in zip(mean, (98.08, 98.23, 98.03)):
            self.assertAlmostEqual(got, want, delta=1.0)
        self.assertLess(float(arr[:40, :40].mean()), 160.0)
        self.assertLess(float(arr[-40:, -40:].mean()), 160.0)
        m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)

    def test_carpet_v3_lightgray_salvage_is_approved(self):
        # 2026-12-31 用户：carpet v3「std12，然后调成浅灰色，降低一些亮度即通过」。
        # 锁住：来源 job、std 12、浅灰均值 200/200/200、无裁切、门禁。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_carpet")
        self.assertIsNotNone(approved, "P0_carpet must be approved after user accepted v3 std12 light-gray salvage")
        self.assertEqual(approved["job_id"], "imybbnr4k43d949")
        self.assertEqual(approved["salvage"]["target_std"], 12.0)
        self.assertEqual(approved["salvage"]["target_mean_rgb"], [200, 200, 200])
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/carpet.png"]
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertIn("salvage", entry["repair_used"])
        self.assertFalse(entry["frame"]["trimmed"])
        master = GAME_ROOT / "assets_map_master" / "tiles" / "carpet.png"
        img = Image.open(master).convert("RGB")
        arr = np.asarray(img, dtype=np.float64)
        mean = [float(arr[..., k].mean()) for k in range(3)]
        for got, want in zip(mean, (199.46, 199.53, 199.41)):
            self.assertAlmostEqual(got, want, delta=1.0)
        self.assertAlmostEqual(float(arr.std()), 11.67, delta=0.8)
        m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)

    def test_gravel_salvage_is_approved(self):
        # 2026-12-31 用户审核通过：gravel 采用 std 16 打捞（无裁切，仅底色/对比锚定）。
        lock = load_style_lock()
        approved = lock.get("approved_assets", {}).get("P0_gravel")
        self.assertIsNotNone(approved, "P0_gravel must be approved after user accepted std 16 salvage")
        self.assertEqual(approved["job_id"], "imybbua9a002027")
        self.assertEqual(approved["salvage"]["target_std"], 16.0)
        self.assertEqual(approved["salvage"]["target_mean_rgb"], [91.7, 74.1, 57.7])
        manifest = load_manifest()
        entry = manifest["assets"]["res://assets/tiles/gravel.png"]
        self.assertEqual(entry["status"], "applied")
        self.assertTrue(entry["runtime_written"])
        self.assertIn("salvage", entry["repair_used"])
        self.assertFalse(entry["frame"]["trimmed"])
        master = GAME_ROOT / "assets_map_master" / "tiles" / "gravel.png"
        img = Image.open(master).convert("RGB")
        arr = np.asarray(img, dtype=np.float64)
        mean = [float(arr[..., k].mean()) for k in range(3)]
        for got, want in zip(mean, (90.95, 73.25, 56.9)):
            self.assertAlmostEqual(got, want, delta=1.0)
        m = seam_metrics(Image.open(master).convert("RGBA"), load_config())
        self.assertTrue(m["pass"], m["failures"])
        self.assertLessEqual(m["lowfreq_range"], 50.0)

    def test_runtime_backfill_is_applied_and_backed_up(self):
        # 2026-12-31 第一批 P0 运行时回填：14 条 manifest 全部 applied；runtime = LOD 256；回滚备份 = 旧 32×32。
        # flagstone 为风格基线锚点（anchor 注明 not runtime applied），不在 manifest / 本批回填范围。
        manifest = load_manifest()
        self.assertEqual(len(manifest["assets"]), 14)
        self.assertEqual(validate_manifest_schema(manifest, require_applied=True), [])
        for path, entry in manifest["assets"].items():
            name = Path(path).stem
            self.assertTrue(entry["approved"], name)
            self.assertEqual(entry["status"], "applied", name)
            self.assertTrue(entry["runtime_written"], name)
            runtime = GAME_ROOT / "assets" / "tiles" / (name + ".png")
            lod = GAME_ROOT / "assets_map_master" / "lod256" / "tiles" / (name + ".png")
            rollback = GAME_ROOT / "assets_map_rollback" / "tiles" / (name + ".png")
            self.assertEqual(hashlib.sha256(runtime.read_bytes()).hexdigest(), entry["lod_sha256"], name)
            self.assertEqual(hashlib.sha256(runtime.read_bytes()).hexdigest(), hashlib.sha256(lod.read_bytes()).hexdigest(), name)
            self.assertEqual(entry["runtime_sha256"], entry["lod_sha256"], name)
            self.assertEqual(Image.open(runtime).size, (256, 256), name)
            self.assertEqual(hashlib.sha256(rollback.read_bytes()).hexdigest(), entry["original_sha256"], name)
            self.assertEqual(Image.open(rollback).size, (32, 32), name)
        self.assertNotIn("res://assets/tiles/flagstone.png", manifest["assets"])
        self.assertEqual(Image.open(GAME_ROOT / "assets" / "tiles" / "flagstone.png").size, (32, 32))

    def test_apply_rollback_roundtrip_in_temp_root(self):
        # apply/rollback 必须可逆：验证在临时目录完成，不碰真实运行时。
        def sha(p: Path) -> str:
            return hashlib.sha256(p.read_bytes()).hexdigest()

        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            runtime_dir = root / "assets" / "tiles"
            master_dir = root / "assets_map_master" / "tiles"
            lod_dir = root / "assets_map_master" / "lod256" / "tiles"
            rollback_dir = root / "assets_map_rollback" / "tiles"
            for d in (runtime_dir, master_dir, lod_dir, rollback_dir):
                d.mkdir(parents=True, exist_ok=True)
            old = Image.new("RGB", (32, 32), (10, 20, 30))
            master = Image.new("RGB", (32, 32), (80, 90, 100))
            lod = Image.new("RGB", (512, 512), (60, 70, 80))
            old_p, master_p, lod_p = runtime_dir / "foo.png", master_dir / "foo.png", lod_dir / "foo.png"
            old.save(old_p); master.save(master_p); lod.save(lod_p)
            old_sha = sha(old_p)
            entry = {
                "class": "T1", "prompt_id": "P0_foo", "original_size": [32, 32], "aspect": "1:1",
                "master_path": "res://assets_map_master/tiles/foo.png", "master_rel": "tiles/foo.png",
                "master_size": [32, 32], "master_scale": 1, "master_sha256": sha(master_p),
                "runtime_path": "res://assets/tiles/foo.png", "runtime_size": [32, 32], "runtime_scale": 1,
                "lod_path": "res://assets_map_master/lod256/tiles/foo.png", "lod_rel": "lod256/tiles/foo.png",
                "lod_size": [512, 512], "lod_scale": 16, "lod_sha256": sha(lod_p),
                "rollback_path": "res://assets_map_rollback/tiles/foo.png", "rollback_rel": "tiles/foo.png",
                "original_sha256": old_sha, "job_id": "job_foo", "approved": True,
                "status": "staged", "runtime_written": False,
            }
            manifest = {"schema_version": 1, "hd_scale": 8,
                        "paths": {"master_root": "res://assets_map_master", "rollback_root": "res://assets_map_rollback"},
                        "assets": {"res://assets/tiles/foo.png": entry}, "anchors": {}}
            mp = root / "manifest.json"
            mp.write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")

            result = apply_runtime(mp, root, ["foo"])
            self.assertTrue(result["ok"], result["errors"])
            self.assertEqual(result["applied"], ["foo"])
            self.assertEqual(json.loads(mp.read_text(encoding="utf-8"))["assets"]["res://assets/tiles/foo.png"]["status"], "applied")
            self.assertEqual(sha(runtime_dir / "foo.png"), sha(lod_p))
            self.assertEqual(sha(rollback_dir / "foo.png"), old_sha)
            second = apply_runtime(mp, root, ["foo"])
            self.assertTrue(second["ok"], second["errors"])
            self.assertEqual(second["applied"], [])
            self.assertEqual(second["skipped"], ["foo"])

            rolled = rollback_runtime(mp, root, ["foo"])
            self.assertTrue(rolled["ok"], rolled["errors"])
            self.assertEqual(rolled["rolled_back"], ["foo"])
            cur = json.loads(mp.read_text(encoding="utf-8"))["assets"]["res://assets/tiles/foo.png"]
            self.assertEqual(cur["status"], "staged")
            self.assertFalse(cur["runtime_written"])
            self.assertEqual(sha(runtime_dir / "foo.png"), old_sha)
            again = apply_runtime(mp, root, ["foo"])
            self.assertTrue(again["ok"], again["errors"])
            self.assertEqual(again["applied"], ["foo"])
            with self.assertRaises(ValueError):
                apply_runtime(mp, root, ["no_such_asset"])


class T2EdgeTests(unittest.TestCase):
    def setUp(self):
        self.cfg = load_config()

    def test_axis_blend_makes_straight_edges_match(self):
        rgb = tileable_pattern(256).astype(np.float64)
        ramp = np.linspace(0.0, 40.0, 256, endpoint=True)[None, :, None]
        arr = np.zeros((256, 256, 4), dtype=np.uint8)
        arr[..., :3] = np.clip(rgb + ramp, 0, 255).astype(np.uint8)
        arr[..., 3] = 255
        arr[:20, :, 3] = 0
        img = Image.fromarray(arr, "RGBA")
        fixed, info = blend_axis_seam(img, "x", 1.0 / 16.0, 4, 128, 0.5)
        self.assertGreater(info["band_repaint"], 0.0)
        ok, m = seam_pair_pass(fixed, fixed, "E", self.cfg)
        self.assertTrue(ok, m)
        self.assertLess(m["rgb_pair"], 3.0)
        self.assertEqual(straight_axis("r1c2", ["E", "W"]), "x")
        self.assertEqual(straight_axis("r2c1", ["N", "S"]), "y")

    def test_canonicalize_straight_and_free_sides(self):
        rgb = tileable_pattern(256).astype(np.float64)
        arr = np.zeros((256, 256, 4), dtype=np.uint8)
        arr[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
        arr[..., 3] = 255
        arr[:24, :, 3] = 0
        arr[24:40, :, 3] = 128
        img = Image.fromarray(arr, "RGBA")
        fixed, band, info = canonicalize_straight(img, "x", band_px=32)
        ok, m = seam_pair_pass(fixed, fixed, "E", self.cfg)
        self.assertTrue(ok, m)
        self.assertLess(m["rgb_pair"], 0.5)
        self.assertLess(m["alpha_pair"], 0.5)
        self.assertGreaterEqual(m["silhouette_overlap_edge"], 0.99)
        self.assertEqual(info["axis"], "x")
        # interior outside the edge band stays bit-identical (RGB)
        fa = np.asarray(fixed)
        self.assertTrue(np.array_equal(fa[60:200, 60:200, :], arr[60:200, 60:200, :]))

    def test_conform_corner_edge_to_canonical_rgba(self):
        a = np.zeros((128, 128, 4), dtype=np.uint8)
        a[..., 0] = np.linspace(40, 200, 128, dtype=np.uint8)[None, :]
        a[..., 1] = 120
        a[..., 3] = 255
        a[10:118, :, 3] = 200
        img_a = Image.fromarray(a, "RGBA")
        b_arr = np.array(a)
        b_arr[..., :3] = 60
        b_arr[..., 3] = 255
        img_b = Image.fromarray(b_arr, "RGBA")
        band = canonical_edge_band(img_a, "E", 16)
        fixed_b, info = conform_edge_to_canonical(img_b, "W", band, 16)
        ok, m = seam_pair_pass(img_a, fixed_b, "E", self.cfg)
        self.assertTrue(ok, m)
        self.assertLess(m["rgb_pair"], 0.5)
        self.assertEqual(info["band_px"], 16)
        # alpha also conformed on connecting side, interior untouched
        fa = np.asarray(fixed_b)
        self.assertTrue(np.array_equal(fa[40:90, 40:90, :], b_arr[40:90, 40:90, :]))

    def test_all_observed_p1_edges_connect_after_canonical_conform(self):
        from hd_adjacency import build_oag
        from hd_spec import load_plan, runtime_path
        plan = load_plan()
        oag = build_oag(self.cfg, plan)
        t2 = [a for a in plan["assets"] if a["class"] == "T2"]
        # upscaled old art at 256 for a fast, real-geometry proof across all roles
        imgs = {}
        for a in t2:
            im = Image.open(runtime_path(a["path"])).convert("RGBA").resize((256, 256), Image.Resampling.NEAREST)
            imgs[a["path"]] = im
        def piece_path(family, piece):
            for a in t2:
                if a["family"] == family and a["piece"] == piece:
                    return a["path"]
            return None
        # canonical bands per family from straight pieces (r1c2 -> V; r2c1 -> H)
        canon = {}
        for fam in sorted({a["family"] for a in t2}):
            p_h = piece_path(fam, "r1c2")
            p_v = piece_path(fam, "r2c1")
            if p_h is None or p_v is None:
                continue
            _, v_band, _ = canonicalize_straight(imgs[p_h], "x", band_px=32)
            _, h_band, _ = canonicalize_straight(imgs[p_v], "y", band_px=32)
            for a in t2:
                if a["family"] == fam:
                    fixed, _ = conform_piece_variant(imgs[a["path"]], a["piece"], self.cfg, v_band, h_band, band_px=32)
                    imgs[a["path"]] = fixed
        same_total = 0
        same_fail = []
        cross_total = 0
        for e in oag["p1_p1_edges"]:
            pa = "res://assets/" + e["a"]
            pb = "res://assets/" + e["b"]
            if e["family_a"] != e["family_b"]:
                cross_total += 1
                continue
            same_total += 1
            ok, m = seam_pair_pass(imgs[pa], imgs[pb], e["side"], self.cfg)
            if not ok:
                same_fail.append({"a": e["a"], "b": e["b"], "side": e["side"], "m": m})
        self.assertGreater(same_total, 200)
        self.assertEqual(same_fail, [])
        self.assertEqual(len(oag["p1_p1_edges"]), 340)

    def test_no_silhouette_contract_for_non_wall_assets(self):
        cfg = load_config()
        prompts = load_prompts()
        wall = assemble_prompt("P1_bricks__r1c2")
        door = assemble_prompt("P1_door")
        self.assertIn("外轮廓可以自由美化", wall)
        self.assertIn("外轮廓可以自由美化", door)
        self.assertNotIn("严格按参考图1旧门", door)
        self.assertIn("tree", cfg["visual_policy"]["placement_contract"])
        self.assertIn("grass_flower_debris", cfg["visual_policy"]["placement_contract"])
        for k in ("fence", "tree", "door", "grass", "flower"):
            self.assertIn(k, cfg["visual_policy"]["no_silhouette_contract_for"])


class StyleLockTests(unittest.TestCase):
    def test_style_lock_valid(self):
        self.assertEqual(validate_style_lock(), [])

    def test_all_p0_prompts_use_style_lock(self):
        lock = load_style_lock()
        for name in FLOOR_P0_NAMES:
            pid = "P0_" + name
            prompt = assemble_prompt(pid)
            self.assertEqual(missing_positive_terms(prompt, lock), [], pid)
            roles = ref_plan_for(pid, lock)
            ref_lines = [line for line in prompt.splitlines()
                         if line.startswith("参考图") and line[3:4].isdigit()]
            self.assertEqual(len(ref_lines), len(roles), pid)
            for i, role in enumerate(roles, start=1):
                label = lock["old_ref"]["label"] if role == "old" else lock["reference_roles"][role]["label"]
                self.assertIn("参考图%d（%s）" % (i, label), prompt, pid)
            self.assertIn(lock["blocks"]["negative"], prompt, pid)
            self.assertNotIn("参考图1为旧素材", prompt, pid)
            self.assertNotIn("STYLE_BLOCK", prompt, pid)

    def test_ref_plan_mapping(self):
        lock = load_style_lock()
        self.assertEqual(ref_plan_for("P0_flagstone", lock), ["style_master", "anchor_bricks", "old"])
        self.assertEqual(ref_plan_for("P0_tilestone", lock), ["style_master", "anchor_bricks", "old"])
        self.assertEqual(ref_plan_for("P0_pavedtile", lock), ["style_master", "anchor_bricks", "old"])
        self.assertEqual(ref_plan_for("P0_woodfloor", lock), ["style_master", "anchor_planks", "old"])
        self.assertEqual(ref_plan_for("P0_soil", lock), ["style_master", "old"])
        self.assertEqual(ref_plan_for("P0_ocean", lock), ["style_master", "old"])
        # 2026-12-31 水体试点（用户批准）：浅水只用旧图作色相/明度/尺度锚点，切断 style_master 的池塘/植物污染。
        self.assertEqual(ref_plan_for("P0_watershallowramp", lock), ["old"])

    def test_water_old_only_pilot_is_pinned(self):
        # 先红后绿：旧图-only 是 user-approved 的受控例外，必须同时满足：仅浅水、只旧图、提示词带底色+纹理、其它 P0 仍用风格参考。
        lock = load_style_lock()
        rules = lock["generation_rules"]
        exemptions = rules.get("style_ref_exemptions", {})
        self.assertEqual(set(exemptions), {"P0_watershallowramp"})
        self.assertIn("旧图", exemptions["P0_watershallowramp"])
        self.assertIn("底色", exemptions["P0_watershallowramp"])
        self.assertEqual(ref_plan_for("P0_watershallowramp", lock), ["old"])
        prompt = assemble_prompt("P0_watershallowramp")
        self.assertNotIn("风格母图", prompt)
        self.assertNotIn("参考图1（风格母图局部）", prompt)
        self.assertIn("参考图1（旧地基贴图）", prompt)
        self.assertIn("#565F63", prompt)
        self.assertIn("只在这个底色上叠加", prompt)
        self.assertIn("不要留出纯色空白", prompt)
        self.assertIn("不要池塘", prompt)
        for name in FLOOR_P0_NAMES:
            if name == "watershallowramp":
                continue
            roles = ref_plan_for("P0_" + name, lock)
            self.assertTrue(any(role != "old" for role in roles), name)

    def test_water_exemption_guard_catches_style_ref_reintroduction(self):
        lock = json.loads(json.dumps(load_style_lock()))
        lock["p0_ref_plan"]["P0_watershallowramp"] = ["style_master"]
        errors = validate_style_lock(lock)
        self.assertTrue(any("must be old-only" in e for e in errors), errors)

    def test_style_lock_refs_materialize(self):
        with tempfile.TemporaryDirectory() as tmp:
            refs = materialize_floor_refs("P0_flagstone", tmp)
            self.assertEqual([r["role"] for r in refs], ["style_master", "anchor_bricks", "old"])
            self.assertEqual([r["name"] for r in refs],
                             ["ref1_style_master.png", "ref2_anchor_bricks.png", "ref3_old.png"])
            for r in refs[:2]:
                img = Image.open(r["path"]).convert("RGBA")
                self.assertEqual(img.size, (1024, 1024))
                self.assertEqual(int(np.asarray(img)[..., 3].min()), 255)
            old = Image.open(refs[2]["path"]).convert("RGBA")
            self.assertEqual(old.size, (2048, 2048))
            soil_refs = materialize_floor_refs("P0_soil", tmp)
            self.assertEqual([r["role"] for r in soil_refs], ["style_master", "old"])
            self.assertEqual(len(soil_refs), 2)

    def test_old_ref_is_smoothed_not_pixel_blocks(self):
        # nearest 64x upscale produced 64px mosaic blocks the model copied into soil; old ref must be smooth.
        # 2026-12-31: the old assertion (adjacent diff < 8, mean < 1) was a FALSE GREEN for soil:
        # nearest 64x has max 7 / mean 0.020 too. The guard now checks 64px-block structure
        # (interior flatness + boundary spikes + hard edges) and separately proves nearest is rejected.
        with tempfile.TemporaryDirectory() as tmp:
            refs = materialize_floor_refs("P0_soil", tmp)
            old = np.asarray(Image.open(refs[-1]["path"]).convert("RGB"))
            self.assertEqual(old.shape, (2048, 2048, 3))
            self.assertEqual(old_ref_smoothness_errors(old), [])
            # 反证（先红）：上一次 soil 被驳回用的就是 nearest 64x，守卫必须判它红
            source = Image.open(old_floor_source("soil")).convert("RGB")
            nearest = np.asarray(source.resize((2048, 2048), Image.Resampling.NEAREST))
            self.assertNotEqual(old_ref_smoothness_errors(nearest), [],
                                "nearest 64x upscale must be rejected by the old-ref guard")
            self.assertFalse(np.array_equal(old, nearest))

    def test_old_ref_guard_flags_nearest_for_every_floor(self):
        # 守卫不是只对 soil 有效：15 张旧地基的 nearest 放大必须全部被判红。
        for name in FLOOR_P0_NAMES:
            source = Image.open(old_floor_source(name)).convert("RGB")
            nearest = np.asarray(source.resize((2048, 2048), Image.Resampling.NEAREST))
            self.assertNotEqual(old_ref_smoothness_errors(nearest), [], name)

    def test_soil_extra_negative_blocks_grains_and_spots(self):
        prompt = assemble_prompt("P0_soil")
        for term in ("不要砂砾", "石子", "碎叶", "噪点", "色斑", "斑点", "杂色斑块", "像素方块"):
            self.assertIn(term, prompt)
        flag = assemble_prompt("P0_flagstone")
        self.assertNotIn("土壤这张特别注意", flag)

    def test_mossy_prompt_is_low_key_and_no_sprouts(self):
        # 2026-12-31 用户授权 mossy 单张：旧 body 的「细草芽/细颗粒」易产生草叶与噪点；改为底色+低对比纹理，禁草芽/颗粒/积水/石子。
        prompt = assemble_prompt("P0_mossy")
        self.assertIn("#53433B", prompt)
        self.assertIn("只在这层底色上叠加", prompt)
        self.assertIn("不要细草芽", prompt)
        self.assertIn("不要写实颗粒", prompt)
        self.assertNotIn("零星细草芽", prompt)
        self.assertNotIn("细颗粒笔触", prompt)

    def test_soilrich_prompt_is_low_key_and_no_litter(self):
        # 2026-12-31 用户授权 soilrich 单张：旧 body 的「腐叶碎屑/颗粒感」易产生碎屑与噪点；改为底色+低对比纹理。
        prompt = assemble_prompt("P0_soilrich")
        self.assertIn("#493B30", prompt)
        self.assertIn("只在这层底色上叠加", prompt)
        self.assertIn("不要腐叶", prompt)
        self.assertIn("不要写实颗粒", prompt)
        self.assertNotIn("腐叶碎屑与微微湿润的颗粒感", prompt)

    def test_packeddirt_prompt_is_low_key_and_no_pebbles(self):
        # 2026-12-31 用户授权 packeddirt 单张：旧 body 的「浅砂粒/干裂纹」易产生颗粒与裂纹网；改为底色+低对比纹理。
        prompt = assemble_prompt("P0_packeddirt")
        self.assertIn("#6B5849", prompt)
        self.assertIn("只在这层底色上叠加", prompt)
        self.assertIn("不要浅砂粒", prompt)
        self.assertIn("不要密集裂纹", prompt)
        self.assertNotIn("少量浅砂粒", prompt)

    def test_pavedtile_prompt_is_low_key_and_no_motifs(self):
        # 2026-12-31 用户反馈「颗粒度太细」后重做：2×2 大块石板 + 粗砖缝；禁小方砖/细密砖缝/母题/碎石/亮暗块。
        prompt = assemble_prompt("P0_pavedtile")
        self.assertIn("#626262", prompt)
        self.assertIn("只在这层底色上叠加", prompt)
        self.assertIn("约 2×2", prompt)
        self.assertIn("粗砖缝", prompt)
        self.assertIn("不要小方砖", prompt)
        self.assertIn("不要星形", prompt)
        self.assertIn("不要大块深黑", prompt)
        self.assertNotIn("水彩铺色加克制的砖面笔触", prompt)
        self.assertNotIn("小方砖/长砖以很细、很淡", prompt)

    def test_carpet_prompt_is_light_and_no_fringe(self):
        # 2026-12-31 用户授权 carpet 单张：保持旧图浅色语义（#DFDFDF），织纹略粗、禁流苏/花边/星形/植物/碎花。
        prompt = assemble_prompt("P0_carpet")
        self.assertIn("#DFDFDF", prompt)
        self.assertIn("只在这层底色上叠加", prompt)
        self.assertIn("粗纺羊毛织纹", prompt)
        self.assertIn("约每张画幅 6×6 到 8×8", prompt)
        self.assertIn("不要细密绒毛", prompt)
        self.assertIn("不要粗绳", prompt)
        self.assertIn("不要流苏", prompt)
        self.assertIn("不要小碎花", prompt)
        self.assertIn("徽记、星形、雪花、植物", prompt)
        self.assertIn("圆角矩形框、透明边框", prompt)
        self.assertNotIn("平织短绒/软绒布面", prompt)

    def test_gravel_prompt_is_coarse_and_no_sand(self):
        # 2026-12-31 用户授权 gravel（最后一张）：按「颗粒度不能太细」改为 4×4–6×6 粗砾石；禁细沙/粉末/大石块。
        prompt = assemble_prompt("P0_gravel")
        self.assertIn("#5C4A3A", prompt)
        self.assertIn("只在这层底色上叠加", prompt)
        self.assertIn("粗砾石纹理", prompt)
        self.assertIn("约每张画幅 4×4 到 6×6", prompt)
        self.assertIn("不要细沙", prompt)
        self.assertIn("不要大石块", prompt)
        self.assertNotIn("细小均匀的砾石颗粒", prompt)

    def test_style_lock_defines_galgame_handdrawn(self):
        # 2026-12-31 修订 c：按用户调研结论，把风格钉成「日式 Galgame／视觉小说手绘（柔光水彩 + 手绘背景支）」。
        # 防两种漂移：① 定义/提示词丢掉 Galgame 手绘关键词；② 又退回「绘本感」。
        lock = load_style_lock()
        self.assertEqual(lock.get("prompt_revision"), "p0-style-lock-20261231-c")
        definition = lock.get("style_definition", {})
        self.assertIn("Galgame", definition.get("name", ""))
        self.assertIn("视觉小说", definition.get("name", ""))
        for term in ("干净清爽", "水彩边缘", "水分混色", "柔光水彩"):
            self.assertIn(term, definition.get("summary", ""), term)
        self.assertTrue(definition.get("not_imported_into_floor"))
        self.assertEqual(definition.get("research_doc"),
                         "doc/大地图部分专题/地图素材高清替换_参考_日式Galgame手绘风格调研.md")
        for name in FLOOR_P0_NAMES:
            prompt = assemble_prompt("P0_" + name)
            for term in ("日式 Galgame", "视觉小说", "日系动漫手绘", "干净清爽",
                         "水彩边缘", "水分混色", "柔光水彩"):
                self.assertIn(term, prompt, name + " / " + term)
            self.assertNotIn("绘本感", prompt, name)
            self.assertIn("儿童绘本", prompt, name)
        flag = assemble_prompt("P0_flagstone")
        self.assertNotIn("土壤这张特别注意", flag)

    def test_generation_rules_are_single_candidate(self):
        rules = load_style_lock()["generation_rules"]
        self.assertTrue(rules["single_candidate"])
        self.assertTrue(rules["manual_review"])
        self.assertFalse(rules["batch_generation"])
        self.assertEqual(rules["max_candidates_per_approval"], 1)
        self.assertEqual(rules["max_regenerations_per_asset"], 1)
        self.assertTrue(rules["must_use_style_refs"])
        self.assertTrue(rules["must_use_old_ref"])
        self.assertTrue(rules["no_postprocess_to_mask_style_failure"])
        self.assertEqual(set(rules.get("style_ref_exemptions", {})), {"P0_watershallowramp"})

    def test_style_lock_guard_catches_drift(self):
        lock = json.loads(json.dumps(load_style_lock()))
        lock["blocks"]["style_lock"] = lock["blocks"]["style_lock"].replace("清透水彩", "")
        errors = validate_style_lock(lock)
        self.assertTrue(any("清透水彩" in e for e in errors), errors)
        lock2 = json.loads(json.dumps(load_style_lock()))
        lock2["generation_rules"]["batch_generation"] = True
        self.assertTrue(any("batch" in e or "single" in e for e in validate_style_lock(lock2)))
        lock3 = json.loads(json.dumps(load_style_lock()))
        lock3["blocks"]["negative"] = lock3["blocks"]["negative"].replace("照片写实", "")
        self.assertTrue(any("照片写实" in e for e in validate_style_lock(lock3)))
        lock4 = json.loads(json.dumps(load_style_lock()))
        lock4["blocks"]["t1"] = lock4["blocks"]["t1"].replace("包括四个角", "")
        self.assertTrue(any("包括四个角" in e for e in validate_style_lock(lock4)))


class LocalSmoothAdjustTests(unittest.TestCase):
    def test_local_smooth_v1_provenance_and_structure_guard(self):
        # 2026-12-31 用户审核通过 P0 本地微调（p0-smooth-v1，强档；结构类结构保护）：锁范围、配方、均值/接缝/暗点与结构保护。
        manifest = load_manifest()
        batches = manifest.get("local_adjust_batches", [])
        self.assertEqual(len(batches), 1)
        batch = batches[0]
        self.assertEqual(batch["revision"], "p0-smooth-v1")
        self.assertEqual(batch["water_untouched"], ["watershallowramp", "waterdeepramp", "ocean"])
        expected = {
            "mossy": "S", "mud": "S", "soil": "S", "marsh": "S", "soilrich": "S", "packeddirt": "S",
            "pavedtile": "S", "gravel": "S", "woodfloor": "LIGHT", "tilestone": "TONE", "carpet": "TONE",
        }
        self.assertEqual(set(batch["scope"]), set(expected))
        for name, recipe in expected.items():
            entry = manifest["assets"]["res://assets/tiles/%s.png" % name]
            la = entry.get("local_adjust")
            self.assertIsNotNone(la, name)
            self.assertEqual(la["revision"], "p0-smooth-v1", name)
            self.assertEqual(la["recipe"], recipe, name)
            self.assertEqual(entry["master_sha256"], la["after"]["master_sha256"], name)
            self.assertEqual(entry["lod_sha256"], la["after"]["lod_sha256"], name)
            runtime = GAME_ROOT / "assets" / "tiles" / (name + ".png")
            self.assertEqual(hashlib.sha256(runtime.read_bytes()).hexdigest(), entry["lod_sha256"], name)
            m = la["metrics_256"]
            # 均值漂移 ≤2；接缝不新增（≤ +0.5）；暗点/花斑总体不升。
            for before, after in zip(m["mean_before"], m["mean_after"]):
                self.assertLessEqual(abs(after - before), 2.0, name + " mean drift")
            self.assertLessEqual(m["seam_lr_after"], m["seam_lr_before"] + 0.5, name + " seam lr")
            self.assertLessEqual(m["seam_tb_after"], m["seam_tb_before"] + 0.5, name + " seam tb")
            self.assertLessEqual(m["std_after"], m["std_before"], name)
            if recipe == "S" and la["mask"] == "none":
                self.assertLess(m["std_after"], m["std_before"] * 0.5, name + " strong flatten")
                self.assertEqual(m["dark12_after"], 0.0, name + " dark pits")
            if name in ("pavedtile", "gravel"):
                self.assertGreaterEqual(m["struct_grad_keep"], 0.90, name + " structure kept")
                self.assertLess(m["inner_std"], m["inner_std_before"] * 0.65, name + " inner flatten")
                self.assertLessEqual(m["inner_dark12"], 0.05, name + " inner dark pits")
            if name == "woodfloor":
                self.assertGreaterEqual(m["struct_grad_keep"], 0.90, "woodfloor seams kept")
                self.assertAlmostEqual(m["dark12_after"], m["dark12_before"], delta=0.2)
                self.assertLess(m["inner_std"], m["inner_std_before"] * 0.9, "woodfloor light inner")
            if name in ("tilestone", "carpet"):
                # 只轻压大块色调：缝/孔隙/颗粒所在的高频暗点不降。
                self.assertAlmostEqual(m["dark12_after"], m["dark12_before"], delta=0.05, msg=name)
                self.assertLess(m["lf_std_after"], m["lf_std_before"], name + " tone flatten")
        for water in ("watershallowramp", "waterdeepramp", "ocean"):
            self.assertNotIn("local_adjust", manifest["assets"]["res://assets/tiles/%s.png" % water], water)
        self.assertNotIn("res://assets/tiles/flagstone.png", manifest["assets"])


class FloorFrameTests(unittest.TestCase):
    def test_opaque_frame_trim(self):
        arr = np.zeros((64, 64, 4), dtype=np.uint8)
        arr[..., :3] = (120, 130, 140)
        arr[..., 3] = 0
        arr[4:60, 4:60, 3] = 255
        img = Image.fromarray(arr, "RGBA")
        self.assertEqual(find_opaque_inset(np.asarray(img)), 4)
        out, info = clean_floor_frame(img)
        self.assertTrue(info["trimmed"])
        self.assertEqual(info["inset"], 4)
        self.assertEqual(out.size, (64, 64))
        self.assertEqual(int(np.asarray(out)[..., 3].min()), 255)
        inner = np.asarray(out)[20:44, 20:44, :3].astype(np.float64)
        self.assertLess(float(np.abs(inner - np.array([120.0, 130.0, 140.0])).max()), 2.0)

    def test_large_transparent_frame_rejected(self):
        arr = np.zeros((64, 64, 4), dtype=np.uint8)
        arr[20:44, 20:44, :3] = 180
        arr[20:44, 20:44, 3] = 255
        with self.assertRaises(FloorError):
            clean_floor_frame(Image.fromarray(arr, "RGBA"))

    def test_fully_opaque_is_untouched(self):
        arr = np.full((64, 64, 4), 200, dtype=np.uint8)
        arr[..., 3] = 255
        out, info = clean_floor_frame(Image.fromarray(arr, "RGBA"))
        self.assertFalse(info["trimmed"])
        self.assertEqual(info["inset"], 0)
        self.assertTrue(np.array_equal(np.asarray(out), arr))

    def test_runtime_lod_is_256_opaque(self):
        arr = np.full((2048, 2048, 4), 99, dtype=np.uint8)
        arr[..., 3] = 255
        lod = make_runtime_lod(Image.fromarray(arr, "RGBA"))
        self.assertEqual(lod.size, (256, 256))
        self.assertEqual(lod.mode, "RGBA")
        self.assertEqual(int(np.asarray(lod)[..., 3].min()), 255)


if __name__ == "__main__":
    unittest.main(verbosity=2)
