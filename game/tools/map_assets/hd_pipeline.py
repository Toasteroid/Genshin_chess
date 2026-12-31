"""CLI for the map HD asset pipeline (M0 skeleton: inventory/check)."""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from hd_adjacency import build_oag
from hd_backfill import apply_runtime, rollback_runtime
from hd_spec import (MANIFEST_PATH, assemble_prompt, load_config, load_manifest, load_plan,
                     load_prompts, validate_specs)
from hd_manifest import validate_manifest_schema


def cmd_inventory(args: argparse.Namespace) -> int:
    errors = validate_specs()
    plan = load_plan()
    prompts = load_prompts()
    oag = build_oag()
    report = {
        "spec_errors": errors,
        "plan_assets": len(plan["assets"]),
        "plan_classes": {c: sum(1 for a in plan["assets"] if a["class"] == c) for c in ("T1", "T2", "T0")},
        "plan_anchors": len(plan["anchors"]),
        "prompt_assets": len(prompts["assets"]),
        "prompt_anchors": len(prompts["anchors"]),
        "oag": {
            "maps": oag["maps"], "wall_cells": oag["wall_cells"],
            "p1_piece_paths_observed": oag["p1_piece_paths_observed"],
            "p1_plan_piece_paths": oag["p1_plan_piece_paths"],
            "p1_p1_edge_count": oag["p1_p1_edge_count"],
            "p1_other_edge_keys": oag["p1_other_edge_keys"],
            "other_edge_keys": oag["other_edge_keys"],
            "role_mismatch_total": oag["role_mismatch_total"],
            "role_validation": oag["role_validation"],
        },
        "style_master_prompt_chars": len(assemble_prompt("STYLE_MASTER_01")),
    }
    if args.json:
        sys.stdout.write(json.dumps(report, ensure_ascii=False, indent=2) + chr(10))
    else:
        print("MAP HD INVENTORY")
        print("  spec errors: " + str(len(errors)))
        for e in errors:
            print("    - " + e)
        print("  plan assets: " + str(report["plan_assets"]) + " " + json.dumps(report["plan_classes"]))
        print("  plan anchors: " + str(report["plan_anchors"]) + "; prompt assets: " + str(report["prompt_assets"]))
        print("  OAG: maps=" + str(oag["maps"]) + " wall_cells=" + str(oag["wall_cells"])
              + " p1_pieces=" + str(oag["p1_piece_paths_observed"]) + "/" + str(oag["p1_plan_piece_paths"])
              + " p1-p1_edges=" + str(oag["p1_p1_edge_count"])
              + " role_mismatches=" + str(oag["role_mismatch_total"]))
        print("  STYLE_MASTER_01 prompt chars: " + str(report["style_master_prompt_chars"]))
    return 1 if errors else 0


def cmd_check(args: argparse.Namespace) -> int:
    errors = validate_specs()
    manifest = load_manifest()
    schema_errors = validate_manifest_schema(manifest, require_applied=not args.allow_empty)
    if args.allow_empty and not manifest.get("assets") and not manifest.get("anchors"):
        schema_errors = []
    errors.extend(schema_errors)
    if args.json:
        sys.stdout.write(json.dumps({"errors": errors}, ensure_ascii=False, indent=2) + chr(10))
    else:
        print("MAP HD CHECK: " + ("OK" if not errors else "FAILED"))
        for e in errors:
            print("  - " + e)
    return 0 if not errors else 1


def cmd_apply(args: argparse.Namespace) -> int:
    result = apply_runtime(names=args.rest or None)
    if result["applied"]:
        print("MAP HD APPLY: " + str(len(result["applied"])) + " applied -> " + ", ".join(result["applied"]))
    if result["skipped"]:
        print("  already applied: " + ", ".join(result["skipped"]))
    if result["errors"]:
        print("MAP HD APPLY FAILED:")
        for e in result["errors"]:
            print("  - " + e)
        return 1
    if not result["applied"] and not result["skipped"]:
        print("MAP HD APPLY: nothing to apply")
    return 0


def cmd_rollback(args: argparse.Namespace) -> int:
    result = rollback_runtime(names=args.rest or None)
    if result["rolled_back"]:
        print("MAP HD ROLLBACK: " + str(len(result["rolled_back"])) + " restored -> " + ", ".join(result["rolled_back"]))
    if result["skipped"]:
        print("  already old/staged: " + ", ".join(result["skipped"]))
    if result["errors"]:
        print("MAP HD ROLLBACK FAILED:")
        for e in result["errors"]:
            print("  - " + e)
        return 1
    if not result["rolled_back"] and not result["skipped"]:
        print("MAP HD ROLLBACK: nothing to roll back")
    return 0


def cmd_not_implemented(args: argparse.Namespace) -> int:
    print("not implemented in M0 skeleton: " + args.command + " (planned in M2/M3)")
    return 3


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="hd_pipeline.py")
    sub = parser.add_subparsers(dest="command", required=True)
    p_inv = sub.add_parser("inventory")
    p_inv.add_argument("--json", action="store_true")
    p_inv.set_defaults(func=cmd_inventory)
    p_chk = sub.add_parser("check")
    p_chk.add_argument("--allow-empty", action="store_true")
    p_chk.add_argument("--json", action="store_true")
    p_chk.set_defaults(func=cmd_check)
    for name, func in (("apply", cmd_apply), ("rollback", cmd_rollback)):
        p = sub.add_parser(name)
        p.add_argument("rest", nargs="*")
        p.set_defaults(func=func)
    for name in ("ingest", "process", "report"):
        p = sub.add_parser(name)
        p.add_argument("rest", nargs="*")
        p.set_defaults(func=cmd_not_implemented)
    args = parser.parse_args(argv)
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
