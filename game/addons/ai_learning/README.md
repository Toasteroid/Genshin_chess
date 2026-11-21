# ai_learning 0.2.0

Inference for small learned models: logistic and softmax models and decision trees and random forests read from a JSON model file, and a case table. It never trains while the game runs.

This folder belongs in `res://addons/ai_learning/`. Godot's asset store installs it there; by hand, unzip the zip into your project's root, `res://` -- it holds `addons/ai_learning/`. The classes register themselves by `class_name`; no plugin needs enabling.

It needs `ai_core`, from the same release, in `res://addons/` beside it: unzip its zip the same way, or keep it ticked when installing the kit.

If a class here collides with one of yours, rename its `class_name` line, and its uses, inside this folder.

Apache-2.0: LICENSE and NOTICE are beside this file. Source, tests and documentation: https://github.com/boscocp/game-ai-kit
