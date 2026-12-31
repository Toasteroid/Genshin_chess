"""Observed Adjacency Graph (OAG) for map wall/fence pieces, built from real maps."""
from __future__ import annotations

import json
from collections import defaultdict
from pathlib import Path
from typing import Any

from hd_spec import GAME_ROOT, load_config, load_plan, rel_from_res

MAPS_DIR = GAME_ROOT / "data" / "maps"
OPPOSITE = {"E": "W", "W": "E", "S": "N", "N": "S"}
DIRS = {"E": (1, 0), "S": (0, 1), "W": (-1, 0), "N": (0, -1)}
BIT = {"N": 1, "E": 2, "S": 4, "W": 8}


class AdjacencyError(ValueError):
    pass


def load_map(map_id: str) -> dict:
    path = MAPS_DIR / (map_id + ".json")
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def decode_layer(map_json: dict, layer_name: str) -> list[int]:
    W, H = [int(v) for v in map_json["size"]]
    rows = map_json.get("layers", {}).get(layer_name)
    if rows is None:
        raise AdjacencyError("map missing layer: " + layer_name)
    out: list[int] = []
    for row in rows:
        for pair in row:
            count = int(pair[0])
            value = int(pair[1])
            out.extend([value] * count)
    if len(out) != W * H:
        raise AdjacencyError("layer " + layer_name + " decoded " + str(len(out)) + " != " + str(W * H))
    return out


def classify_path(path: str) -> tuple[str, str | None, bool]:
    """Return (family, piece, is_door)."""
    norm = path.replace("//", "/")
    name = norm.split("/")[-1]
    stem = name[:-4] if name.lower().endswith(".png") else name
    if stem.startswith("door_"):
        return ("door", None, True)
    if "/wall_atlas_bricks/" in norm:
        return ("bricks", stem, False)
    if "/wall_atlas_planks/" in norm:
        return ("planks", stem, False)
    if "/fence/Solidfence/" in norm:
        return ("Solidfence", stem, False)
    if "/fence/Picket_Planks/" in norm:
        return ("Picket_Planks", stem, False)
    if "/wall/" in norm:
        parts = norm.split("/")
        folder = parts[-2] if len(parts) >= 2 else "wall"
        return ("other:" + folder, stem, False)
    if "/fence/" in norm:
        parts = norm.split("/")
        folder = parts[-2] if len(parts) >= 2 else "fence"
        return ("other:" + folder, stem, False)
    return ("other", stem, False)


def walls_cells(map_json: dict) -> dict[tuple[int, int], dict[str, Any]]:
    W, _H = [int(v) for v in map_json["size"]]
    palette = map_json.get("palette", {}).get("walls", [])
    values = decode_layer(map_json, "walls")
    cells: dict[tuple[int, int], dict[str, Any]] = {}
    for idx, value in enumerate(values):
        if value < 0 or value >= len(palette):
            continue
        raw_path = str(palette[value])
        path = raw_path if raw_path.startswith("res://") else "res://" + raw_path
        family, piece, is_door = classify_path(path)
        cells[(idx % W, idx // W)] = {
            "path": path, "family": family, "piece": piece, "is_door": is_door,
        }
    return cells


def role_label_from_mask(mask: int) -> str:
    return "r" + str(3 - (mask >> 2)) + "c" + str(mask & 3)


def validate_roles(map_id: str, cells: dict[tuple[int, int], dict[str, Any]]) -> dict[str, Any]:
    """Check that each non-door P1 piece filename matches its same-family neighbor mask."""
    checked = 0
    mismatches: list[dict[str, Any]] = []
    for (x, y), cell in cells.items():
        if cell["is_door"] or cell["piece"] is None:
            continue
        if cell["family"] not in ("bricks", "planks", "Solidfence", "Picket_Planks"):
            continue
        mask = 0
        for side, (dx, dy) in DIRS.items():
            nb = cells.get((x + dx, y + dy))
            # Match the actual mapgen maskAt() convention: same family OR door counts.
            if nb is not None and (nb["family"] == cell["family"] or nb["is_door"]):
                mask |= BIT[side]
        expected = role_label_from_mask(mask)
        checked += 1
        if expected != cell["piece"]:
            if len(mismatches) < 12:
                mismatches.append({"map": map_id, "x": x, "y": y, "piece": cell["piece"],
                                   "expected": expected, "mask": mask})
    return {"map": map_id, "checked": checked, "mismatch_count": len(mismatches), "samples": mismatches}


def build_oag(config: dict | None = None, plan: dict | None = None) -> dict[str, Any]:
    cfg = config if config is not None else load_config()
    plan_data = plan if plan is not None else load_plan()
    p1_paths = {a["path"] for a in plan_data["assets"] if a["class"] == "T2"}
    anchors = {a["path"] for a in plan_data["assets"] if a["class"] == "T0"}
    edge_counts: dict[tuple[str, str, str, str, str], int] = defaultdict(int)
    total_cells = 0
    total_maps = 0
    role_reports = []
    p1_piece_paths: set[str] = set()
    for map_id in cfg.get("formal_maps", []):
        mj = load_map(map_id)
        cells = walls_cells(mj)
        total_cells += len(cells)
        total_maps += 1
        for cell in cells.values():
            if cell["path"] in p1_paths:
                p1_piece_paths.add(cell["path"])
        role_reports.append(validate_roles(map_id, cells))
        for (x, y), a in cells.items():
            for side in ("E", "S"):
                dx, dy = DIRS[side]
                b = cells.get((x + dx, y + dy))
                if b is None:
                    continue
                edge_counts[(a["family"], a["piece"] or "", side, b["family"], b["piece"] or "")] += 1
                edge_counts[(b["family"], b["piece"] or "", OPPOSITE[side], a["family"], a["piece"] or "")] += 1
    p1_p1_edges: list[dict[str, Any]] = []
    other_edges: list[dict[str, Any]] = []
    p1_other_edges = 0
    other_edges_count = 0
    for key, count in edge_counts.items():
        fa, pa, side, fb, pb = key
        in_a = (fa, pa) in {("bricks", "x")}  # placeholder replaced below
        path_a = None
        path_b = None
        # map family/piece back to P1 asset paths
        for p in p1_paths:
            fam, piece, is_door = classify_path(p)
            if path_a is None and fam == fa and (piece or "") == pa:
                path_a = p
            if path_b is None and fam == fb and (piece or "") == pb:
                path_b = p
        if path_a is not None and path_b is not None:
            p1_p1_edges.append({"a": rel_from_res(path_a), "b": rel_from_res(path_b),
                                "side": side, "family_a": fa, "piece_a": pa,
                                "family_b": fb, "piece_b": pb, "count": count})
        elif path_a is not None or path_b is not None:
            p1_other_edges += 1
        else:
            other_edges_count += 1
            if len(other_edges) < 20:
                other_edges.append({"family_a": fa, "piece_a": pa, "side": side,
                                    "family_b": fb, "piece_b": pb, "count": count})
    p1_p1_edges.sort(key=lambda e: (-e["count"], e["a"], e["side"], e["b"]))
    return {
        "maps": total_maps, "wall_cells": total_cells,
        "p1_piece_paths_observed": len(p1_piece_paths),
        "p1_plan_piece_paths": len(p1_paths),
        "p1_p1_edges": p1_p1_edges,
        "p1_p1_edge_count": len(p1_p1_edges),
        "p1_other_edge_keys": p1_other_edges,
        "other_edge_keys": other_edges_count,
        "other_edges_sample": other_edges,
        "role_validation": role_reports,
        "role_mismatch_total": sum(r["mismatch_count"] for r in role_reports),
        "t0_paths": sorted(anchors),
    }


if __name__ == "__main__":
    import sys
    result = build_oag()
    summary = {k: v for k, v in result.items() if k not in ("p1_p1_edges", "other_edges_sample", "role_validation")}
    summary["role_validation"] = [
        {"map": r["map"], "checked": r["checked"], "mismatch_count": r["mismatch_count"]} for r in result["role_validation"]
    ]
    summary["p1_p1_top_edges"] = result["p1_p1_edges"][:12]
    sys.stdout.write(json.dumps(summary, ensure_ascii=False, indent=2) + chr(10))
