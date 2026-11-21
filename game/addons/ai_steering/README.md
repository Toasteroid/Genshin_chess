# ai_steering 0.2.0

Steering behaviours -- seek, arrive, pursue, avoid -- a PID controller, and Reynolds' flock of three rules, as forces on a vehicle.

This folder belongs in `res://addons/ai_steering/`. Godot's asset store installs it there; by hand, unzip the zip into your project's root, `res://` -- it holds `addons/ai_steering/`. The classes register themselves by `class_name`; no plugin needs enabling.

The classes a game extends carry the prefix `Gak`; the algorithms keep their names.

If a class here collides with one of yours, rename its `class_name` line, and its uses, inside this folder.

Apache-2.0: LICENSE and NOTICE are beside this file. Source, tests and documentation: https://github.com/boscocp/game-ai-kit
