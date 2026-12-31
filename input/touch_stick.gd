class_name TouchStick
extends Node2D

## A thumb stick for touch screens. It appears where a thumb lands and presses the same
## [code]ui_*[/code] actions as the arrow keys, which [PlayerEntity] reads, so movement stays as it is.
## It snaps to eight directions: [CharacterEntity] walks straight only when one axis is exactly zero,
## and a thumb never gives that.
## Put it under a [CanvasLayer], so it stays on the screen while the camera moves.
## Without a touch screen it removes itself; see [method on_touch_screen].

const NOBODY := -1

## How far the knob goes, in game pixels.
@export var radius: float = 44.0
## A thumb that has moved less than this, in game pixels, walks nowhere.
@export var dead_zone: float = 10.0
@export var base_color: Color = Color(1.0, 1.0, 1.0, 0.12)
@export var rim_color: Color = Color(1.0, 1.0, 1.0, 0.3)
@export var knob_color: Color = Color(1.0, 1.0, 1.0, 0.45)

var _finger := NOBODY
var _direction := Vector2i.ZERO


## Whether the game runs on a phone or tablet. On a PC, start it with [code]-- --touch[/code] to try the
## touch controls there: the mouse then acts as a thumb.
static func on_touch_screen() -> bool:
	return OS.has_feature("mobile") or _trying_out()


## Which of the eight ways a thumb points, as steps along x and y; zero when it has moved less than
## [param too_short].
static func direction_of(offset: Vector2, too_short: float) -> Vector2i:
	if offset.length() < too_short:
		return Vector2i.ZERO
	var eighth := roundi(offset.angle() / (PI / 4.0))
	return Vector2i(Vector2.from_angle(eighth * PI / 4.0).round())


## The actions the arrow keys would press for a direction.
static func actions_of(direction: Vector2i) -> Array[StringName]:
	var actions: Array[StringName] = []
	if direction.x != 0:
		actions.append(&"ui_left" if direction.x < 0 else &"ui_right")
	if direction.y != 0:
		actions.append(&"ui_up" if direction.y < 0 else &"ui_down")
	return actions


func _ready() -> void:
	if not on_touch_screen():
		queue_free()
		return
	hide()
	if _trying_out():
		Input.emulate_touch_from_mouse = true


func _exit_tree() -> void:
	_let_go()


func _notification(what: int) -> void:
	# A call or the home button takes the finger away without a release.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_let_go()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _finger == NOBODY:
			_finger = touch.index
			position = touch.position
			show()
			queue_redraw()
		elif not touch.pressed and touch.index == _finger:
			_let_go()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _finger:
			_point(direction_of(drag.position - position, dead_zone))


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, base_color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, rim_color, 1.0)
	draw_circle(Vector2(_direction).normalized() * radius * 0.6, radius * 0.4, knob_color)


func _point(direction: Vector2i) -> void:
	if direction == _direction:
		return
	var wanted := actions_of(direction)
	for action in actions_of(_direction):
		if not wanted.has(action):
			Input.action_release(action)
	for action in wanted:
		Input.action_press(action)
	_direction = direction
	queue_redraw()


func _let_go() -> void:
	_point(Vector2i.ZERO)
	_finger = NOBODY
	hide()


static func _trying_out() -> bool:
	return OS.get_cmdline_user_args().has("--touch")
