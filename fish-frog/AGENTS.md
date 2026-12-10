# Blender modeling

Use [the team's modeling field guide](docs/modeling-field-guide.md) for model work in this project. Build broad island landforms procedurally, choose and protect gameplay routes by hand, and model interiors, traversal surfaces, and puzzle details individually. Check the saved geometry in Blender and the playable result in Godot.

# Running Godot

Use the standard (non-.NET) Godot install at `~/.local/opt/godot-4.7.2/godot` for headless runs, imports, tests and exports (`tools/publish_web.sh` uses it too). The snap build (`/snap/godot-4/...`) is the .NET edition. .NET isn't installed, so it stops at a blocking error dialog and never runs the script.

    ~/.local/opt/godot-4.7.2/godot --headless --path . -s res://tests/<name>_test.gd
