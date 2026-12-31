class_name ScreenFiller
extends Node

## Fills a phone's screen by showing more of the level, in place of black bars or a stretched picture.
## The picture keeps a whole number of screen pixels per game pixel, the largest that still fits the
## project's own viewport size. Needs stretch mode [code]viewport[/code].
## Without a touch screen it removes itself and leaves the window alone; see
## [method TouchStick.on_touch_screen].

var _filled := Vector2i.ZERO  ## the screen size the picture was last fitted to


## The game's size on a screen, at the largest whole number of screen pixels per game pixel that fits
## all of [param design]. What is left over shows more of the level.
static func size_that_fills(screen: Vector2i, design: Vector2i) -> Vector2i:
	var whole := maxi(1, mini(screen.x / design.x, screen.y / design.y))
	return (screen / whole).max(design)


func _ready() -> void:
	if not TouchStick.on_touch_screen():
		queue_free()
		return
	_fill()


## Looks at the screen's size itself, because the window's [signal Viewport.size_changed] only follows
## the game's size: it stays silent when the phone turns or hides its bars.
func _process(_delta: float) -> void:
	if get_window().size != _filled:
		_fill()


func _fill() -> void:
	var design := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"),
	)
	var window := get_window()
	_filled = window.size
	window.content_scale_size = size_that_fills(window.size, design)
