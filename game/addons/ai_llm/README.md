# ai_llm 0.2.0

A language model as one more decider, behind a validator: a reply becomes an action only as one intent your game declared, and the model is never waited on inside a frame.

This folder belongs in `res://addons/ai_llm/`. Godot's asset store installs it there; by hand, unzip the zip into your project's root, `res://` -- it holds `addons/ai_llm/`. The classes register themselves by `class_name`; no plugin needs enabling.

The classes a game extends carry the prefix `Gak`; the algorithms keep their names.

If a class here collides with one of yours, rename its `class_name` line, and its uses, inside this folder.

Apache-2.0: LICENSE and NOTICE are beside this file. Source, tests and documentation: https://github.com/boscocp/game-ai-kit
