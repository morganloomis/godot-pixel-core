extends Node2D
## Verifies LitTileMapLayer.receive_shadows against an analytically known caster.
##
## A 40 px tall cylinder stands on a floor of light and dark tiles. For a light at ground distance D and
## height H the shadow ends at (40 * D + radius * H) / (H - 40) from the cylinder's centre. Everything is
## measured in world space, so the same numbers have to come out under a moved and zoomed camera.
## Quits with 1 when a check fails.

const FIELD := 128
const CASTER_TOP_PX := 40.0
const CASTER_RADIUS := 12
const CENTRE := Vector2(200, 240)
const TILE := 16
const LIGHT_TILE := Color(0.6, 0.6, 0.6)
const DARK_TILE := Color(0.15, 0.15, 0.15)
const TIP_TOLERANCE := 5.0
const SAME := 2.5 / 255.0

var _floor: LitTileMapLayer
var _light: PointLight2D
var _camera: Camera2D
var _failed := 0


func _ready() -> void:
	IsoLightingConfig.ensure_globals()
	# Straight down, so ground distances are screen distances.
	IsoLightingConfig.set_camera(-45.0, 90.0)
	IsoLightingConfig.set_ambient(Color(0.3, 0.3, 0.3), 1.0)
	IsoLightingConfig.set_global(IsoLightingConfig.SHADOW_STRENGTH, 1.0)
	IsoLightingConfig.set_global(IsoLightingConfig.SHADOW_SOFTNESS, 0.0)
	IsoLightingConfig.set_global(IsoLightingConfig.SHADOW_MAX_LENGTH, 400.0)
	# Evenly lit however low the light stands, so that only the shadow makes a difference.
	IsoLightingConfig.set_global(IsoLightingConfig.TERMINATOR_LOW, -1.0)
	IsoLightingConfig.set_global(IsoLightingConfig.TERMINATOR_HIGH, 0.0)
	IsoLightingConfig.set_global(IsoLightingConfig.TERMINATOR_FORM, 0.0)
	IsoLightingConfig.set_global(IsoLightingConfig.HEIGHT_FALLOFF, 0.0)

	_floor = LitTileMapLayer.new()
	_floor.tile_set = _tile_set()
	_floor.use_2d_normal_lighting = true
	_floor.receive_shadows = true
	for y in 30:
		for x in 40:
			_floor.set_cell(Vector2i(x, y), 0, Vector2i((x + y) % 2, 0))
	add_child(_floor)

	_light = PointLight2D.new()
	_light.texture = _solid(Color.WHITE, 512, 512)
	_light.texture_scale = 8.0
	_light.energy = 1.2
	add_child(_light)

	_camera = Camera2D.new()
	add_child(_camera)

	print("PROBE_BEGIN")
	for view: Dictionary in [
		{"name": "camera at rest", "at": Vector2(320, 240), "zoom": 1.0},
		{"name": "camera moved", "at": Vector2(410, 300), "zoom": 1.0},
		{"name": "camera zoomed", "at": Vector2(290, 230), "zoom": 1.5},
	]:
		_camera.position = view["at"]
		_camera.zoom = Vector2.ONE * float(view["zoom"])
		_camera.reset_smoothing()
		for l: Vector2 in [Vector2(150, 80), Vector2(150, 100), Vector2(24, 60)]:
			await _check_length(view["name"], l.x, l.y)
	_camera.position = Vector2(320, 240)
	_camera.zoom = Vector2.ONE
	await _check_light_taken_away()
	await _check_bounds()
	await _check_opt_in()
	print("PROBE_END  %s" % ("ALL OK" if _failed == 0 else "%d FAILED" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _solid(c: Color, w: int = 1, h: int = 1) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


func _tile_set() -> TileSet:
	var img := Image.create(TILE * 2, TILE, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, TILE, TILE), LIGHT_TILE)
	img.fill_rect(Rect2i(TILE, 0, TILE, TILE), DARK_TILE)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(TILE, TILE)
	src.create_tile(Vector2i(0, 0))
	src.create_tile(Vector2i(1, 0))
	var set := TileSet.new()
	set.tile_size = Vector2i(TILE, TILE)
	set.add_source(src, 0)
	return set


func _field() -> ImageTexture:
	var img := Image.create(FIELD, FIELD, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := FIELD / 2
	for y in FIELD:
		for x in FIELD:
			if Vector2(x - c, y - c).length() <= float(CASTER_RADIUS):
				img.set_pixel(x, y, Color(0.0, CASTER_TOP_PX / 255.0, 0.0, 1.0))
	return ImageTexture.create_from_image(img)


func _cast(on: bool, with_bounds: bool = false) -> void:
	if not on:
		IsoLightingConfig.set_manual_shadow_casters([])
		return
	var field := _field()
	var caster := {
		"tex": field,
		"origin": CENTRE,
		"cell": Vector2(FIELD, FIELD),
		"region": Vector4(0, 0, FIELD, FIELD),
		"sheet": Vector2(FIELD, FIELD),
	}
	if with_bounds:
		caster["bounds"] = IsoGroundShadow.bounds_of(field, caster["region"])
	IsoLightingConfig.set_manual_shadow_casters([caster])


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _at(shot: Image, world: Vector2) -> float:
	var p := get_viewport().get_canvas_transform() * world
	return shot.get_pixel(clampi(int(p.x), 0, shot.get_width() - 1), clampi(int(p.y), 0, shot.get_height() - 1)).r


func _verdict(ok: bool) -> String:
	if not ok:
		_failed += 1
	return "OK" if ok else "WRONG"


## Middle of the first tile of either colour, at least [param from] px along the shadow.
func _tile_centre(from: float, dark: bool) -> Vector2:
	var cell := Vector2i((CENTRE + Vector2(from, 0)) / TILE) + Vector2i(1, 0)
	if (cell.x + cell.y) % 2 != (1 if dark else 0):
		cell.x += 1
	return (Vector2(cell) + Vector2(0.5, 0.5)) * TILE


func _check_length(view: String, d: float, h: float) -> void:
	_light.position = CENTRE - Vector2(d, 0)
	_light.height = h
	_cast(false)
	var clear := await _shot()
	_cast(true, true)
	var cast := await _shot()
	var tip := 0.0
	var x := float(CASTER_RADIUS) + 1.0
	while x < 240.0:
		var p := CENTRE + Vector2(x + 0.5, 0.5)
		if _at(clear, p) - _at(cast, p) > SAME:
			tip = x
		x += 1.0
	var expected := (CASTER_TOP_PX * d + float(CASTER_RADIUS) * h) / (h - CASTER_TOP_PX)
	print("PROBE %s: light %3d px away, %3d px up  tip=%.0f  expected=%.0f  %s"
		% [view, int(d), int(h), tip, expected, _verdict(absf(tip - expected) <= TIP_TOLERANCE)])


## In full shadow a tile must look exactly as it does with the light switched off, whatever its colour.
func _check_light_taken_away() -> void:
	_light.position = CENTRE - Vector2(150, 0)
	_light.height = 80.0
	_cast(true, true)
	var full := await _shot()
	IsoLightingConfig.set_global(IsoLightingConfig.SHADOW_STRENGTH, 0.5)
	var half := await _shot()
	IsoLightingConfig.set_global(IsoLightingConfig.SHADOW_STRENGTH, 1.0)
	_cast(false)
	var clear := await _shot()
	_light.enabled = false
	var off := await _shot()
	_light.enabled = true
	for dark: bool in [false, true]:
		var p := _tile_centre(40.0, dark)
		var lit := _at(clear, p)
		var unlit := _at(off, p)
		var ok := lit > unlit + 0.02 and absf(_at(full, p) - unlit) <= SAME \
			and absf(_at(half, p) - (lit + unlit) * 0.5) <= SAME
		print("PROBE %s tile: lit=%.3f light off=%.3f  in shadow=%.3f  at half strength=%.3f  %s"
			% ["dark " if dark else "light", lit, unlit, _at(full, p), _at(half, p), _verdict(ok)])


## Searching only the occupied part of the cell is a shortcut and must not lose any shadow. (It finds a
## little more, because the same number of steps then covers a shorter stretch.)
func _check_bounds() -> void:
	var b := IsoGroundShadow.bounds_of(_field(), Vector4(0, 0, FIELD, FIELD))
	var r := float(CASTER_RADIUS)
	print("PROBE bounds of the cylinder=%s  %s" % [b, _verdict(b == Vector4(-r, -r, r + 1.0, r + 1.0))])
	_cast(true, false)
	var whole := await _shot()
	_cast(true, true)
	var tight := await _shot()
	var lost := 0
	var shadowed := 0
	_cast(false)
	var clear := await _shot()
	for y in range(int(CENTRE.y) - 60, int(CENTRE.y) + 60):
		for x in range(int(CENTRE.x) - 60, int(CENTRE.x) + 240):
			var p := Vector2(x + 0.5, y + 0.5)
			if _at(clear, p) - _at(tight, p) > SAME:
				shadowed += 1
			if _at(tight, p) - _at(whole, p) > SAME:
				lost += 1
	print("PROBE bounds against the whole cell: %d of %d shadowed px lost  %s"
		% [lost, shadowed, _verdict(shadowed > 1000 and lost < shadowed / 50)])


func _check_opt_in() -> void:
	_cast(false)
	var clear := await _shot()
	_cast(true, true)
	var p := _tile_centre(40.0, false)
	_floor.receive_shadows = false
	var off := await _shot()
	print("PROBE receive_shadows off: change=%.3f  overlays allowed=%s  %s"
		% [_at(clear, p) - _at(off, p), not IsoLightingConfig.ground_receives_shadows(),
		   _verdict(absf(_at(clear, p) - _at(off, p)) <= SAME and not IsoLightingConfig.ground_receives_shadows())])
	_floor.receive_shadows = true
	var on := await _shot()
	print("PROBE receive_shadows on: change=%.3f  overlays allowed=%s  %s"
		% [_at(clear, p) - _at(on, p), not IsoLightingConfig.ground_receives_shadows(),
		   _verdict(_at(clear, p) - _at(on, p) > SAME and IsoLightingConfig.ground_receives_shadows())])
	remove_child(_floor)
	var gone := not IsoLightingConfig.ground_receives_shadows()
	add_child(_floor)
	print("PROBE layer out of the scene: overlays allowed=%s, back in: %s  %s"
		% [gone, not IsoLightingConfig.ground_receives_shadows(),
		   _verdict(gone and IsoLightingConfig.ground_receives_shadows())])
