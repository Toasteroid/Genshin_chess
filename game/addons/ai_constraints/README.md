# ai_constraints 0.2.0

Constraint satisfaction: say what a solution is -- variables, their values, the constraints between them -- and a backtracking solver with AC-3 finds one, or says there is none.

This folder belongs in `res://addons/ai_constraints/`. Godot's asset store installs it there; by hand, unzip the zip into your project's root, `res://` -- it holds `addons/ai_constraints/`. The classes register themselves by `class_name`; no plugin needs enabling.

It needs `ai_core`, from the same release, in `res://addons/` beside it: unzip its zip the same way, or keep it ticked when installing the kit.

If a class here collides with one of yours, rename its `class_name` line, and its uses, inside this folder.

Apache-2.0: LICENSE and NOTICE are beside this file. Source, tests and documentation: https://github.com/boscocp/game-ai-kit
