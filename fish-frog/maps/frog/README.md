# Frog Level — A Hop to Hope

Open `fish-frog/project.godot` in Godot 4.7.2 (Compatibility renderer), allow imports to finish, then open `res://maps/frog/playtest.tscn` and press **F6**. The repository includes Terrain3D; no standalone frog project or external asset folder is needed.

WASD makes small hops; Space makes a big jump; E uses the displayed nearby interaction. Mouse movement looks around; Esc releases the cursor and clicking recaptures it. Release movement keys after a fall. Collect the bark, cap and tape, release the jammed branch, and repair the leaking barrel. Checkpoints preserve collected items. F7/F8 enter/leave frog control in the playtest.

## Files and source assets

- `maps/frog/hope/`: approved saved level, puzzle script and local shaders.
- `actors/frog/hope/`: frog scene, movement, animation playback and camera controller.
- `art/frog/`: bundled animated GLB and its required vertex-color import script/settings.
- `art/frog/review/`: **live production meshes** retained at their existing paths; the obsolete review gallery has been removed.
- `art/frog/source/Frog_V02_Jump.blend`: editable rigged character and Jump animation. The source folder is excluded from Godot import, following team convention; Blender is not required to run the game. The GLB is the shipped runtime asset.

The frog character comes from the project's original Frog V02 artwork. The environment meshes are original procedural/custom project artwork, stored as editable Godot resources; materials and later mesh adjustments are saved in the level. No external textures are needed by the frog GLB. Unused Kenney/Quaternius libraries and their notices were archived together; the live level does not depend on those libraries. The repository license remains unchanged (`../../LICENSE`).

## Integration and review

`maps/main.tscn` already instances this level at its saved origin. Normal main-game startup keeps team player control; F6 automatically activates the frog. The team still needs to choose a production entry/exit trigger that calls `FrogWetland.activate()` / `deactivate()` and wire `completed` if progression needs it. No production transition was added during cleanup.

Shared changes awaiting review are the FrogWetland instance in `maps/main.tscn` and three binary files in `maps/main_terrain_data/`: `terrain3d-01_00.res` contains frog terrain edits; `terrain3d-01-01.res` and `terrain3d_00-01.res` were already modified before the documented Hope integration and were preserved. Compare terrain changes with teammates before merging; binary terrain edits cannot be line-merged safely. Player/camera scripts, input settings, project settings, shared materials and other animals were not changed by this publication pass.

At preparation, `LevelFrog` HEAD matched freshly fetched `origin/main` (`dd10782`). Concurrent main-scene or terrain edits remain the likely integration conflict points. No commit, push, merge, rebase or reset was performed.

## Publication check

A clean temporary project copy, made from repository files without `.godot`, imported successfully and loaded the F6 scene: 82 scene/resource dependencies resolved, 12 terrain regions loaded, frog control and camera activated, and `Jump` was available. Script loads, shader includes and the GLB import helper were also retained. Existing Terrain3D/deprecation warnings and sandbox editor-settings/shutdown messages occurred; no missing runtime resource was reported. Gameplay was not revalidated during cleanup.

Unused frog surveys, evidence captures, one-time authoring/tests, the old wetland implementation, gallery wrappers and unused asset libraries were moved to the external `FrogDevelopmentBackup/publication-2026-12-07/` archive (357 files, with a SHA-256 manifest). Existing team tests and assets were preserved. The approved live scene, scripts, meshes and import settings remain byte-identical to their pre-cleanup versions.
