# ai_bandit 0.2.0

A multi-armed bandit: which of a fixed set of options to try next, by what each has paid so far -- UCB1, and epsilon-greedy for comparison, kept as counts and sums.

This folder belongs in `res://addons/ai_bandit/`. Godot's asset store installs it there; by hand, unzip the zip into your project's root, `res://` -- it holds `addons/ai_bandit/`. The classes register themselves by `class_name`; no plugin needs enabling.

It needs `ai_core`, from the same release, in `res://addons/` beside it: unzip its zip the same way, or keep it ticked when installing the kit.

If a class here collides with one of yours, rename its `class_name` line, and its uses, inside this folder.

Apache-2.0: LICENSE and NOTICE are beside this file. Source, tests and documentation: https://github.com/boscocp/game-ai-kit
