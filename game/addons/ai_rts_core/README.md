# ai_rts_core 0.2.0

The core of a real-time strategy game: a mutable world, snapshots, flow fields, a spatial hash and a per-frame budget.

This folder belongs in `res://addons/ai_rts_core/`. Godot's asset store installs it there; by hand, unzip the zip into your project's root, `res://` -- it holds `addons/ai_rts_core/`. The classes register themselves by `class_name`; no plugin needs enabling.

It needs `ai_core`, from the same release, in `res://addons/` beside it: unzip its zip the same way, or keep it ticked when installing the kit.

The classes a game extends carry the prefix `Gak`; the algorithms keep their names.

If a class here collides with one of yours, rename its `class_name` line, and its uses, inside this folder.

Apache-2.0: LICENSE and NOTICE are beside this file. Source, tests and documentation: https://github.com/boscocp/game-ai-kit
