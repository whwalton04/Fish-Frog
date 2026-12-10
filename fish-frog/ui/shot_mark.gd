class_name ShotMark
extends Marker3D
## Somewhere for the camera to show close up: put one in a Talker's
## line_focus to show a place while a page is read. The CameraRig frames it
## from shot_distance away, looking down at shot_pitch, from the animals'
## side; something as big as a pond wants a longer shot than an animal.

## How far the camera stands back from it (m).
@export_range(0.3, 30.0, 0.1) var shot_distance := 6.0
## How steeply the camera looks down at it (radians; negative is down).
@export_range(-1.35, 0.35, 0.01) var shot_pitch := -0.5
