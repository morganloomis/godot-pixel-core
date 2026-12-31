extends SceneTree

## Checks the sums of [TouchStick] and [ScreenFiller], without a screen:
##     godot --headless --path . --script res://test/touch_controls_test.gd
## A wrong answer is printed as an ERROR and the exit code is 1.

const Stick := preload("res://addons/godot-pixel-core/input/touch_stick.gd")
const Filler := preload("res://addons/godot-pixel-core/display/screen_filler.gd")
const DEAD_ZONE := 10.0

var _wrong := 0


func _init() -> void:
	var ways: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
		Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	]
	for i in ways.size():
		# Straight on, and up to 22 degrees to either side: all the same way.
		for off: int in [-22, 0, 22]:
			var thumb := Vector2.from_angle(deg_to_rad(i * 45.0 + off)) * 30.0
			_same(Stick.direction_of(thumb, DEAD_ZONE), ways[i], "%d degrees" % (i * 45 + off))
	_same(Stick.direction_of(Vector2(6, 6), DEAD_ZONE), Vector2i.ZERO, "inside the dead zone")
	_same(Stick.actions_of(Vector2i(-1, -1)), [&"ui_left", &"ui_up"], "up and left")
	_same(Stick.actions_of(Vector2i(0, 1)), [&"ui_down"], "straight down")
	_same(Stick.actions_of(Vector2i.ZERO), [], "nowhere")
	var design := Vector2i(640, 480)
	_same(Filler.size_that_fills(Vector2i(2400, 1080), design), Vector2i(1200, 540), "a Pixel 8a")
	_same(Filler.size_that_fills(Vector2i(1280, 960), design), design, "twice the design")
	_same(Filler.size_that_fills(Vector2i(600, 400), design), design, "smaller than the design")
	if _wrong == 0:
		print("PASS: the thumb stick's directions, actions and screen size")
	quit(1 if _wrong else 0)


func _same(got: Variant, wanted: Variant, what: String) -> void:
	if str(got) != str(wanted):
		_wrong += 1
		push_error("%s: %s, not %s" % [what, got, wanted])
