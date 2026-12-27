extends Node

## The visitor's graphics quality, saved with the other settings. HIGH is the shipping
## level: it is exactly what project.godot and AtmosphereController set. The other levels
## change the live viewport, the shadow maps and the screen effects around those values.
## An effect with its own detail levels reads `level` and connects to `level_changed`.

signal level_changed(level: int)

enum { LOW, MEDIUM, HIGH, ULTRA }

const SETTING := "graphics_quality"
const RESOLUTION := "resolution"  ## Share of the output drawn, 0.5 to 1, or 0 for the level's own.
const OUTPUT := "output_height"  ## Lines of the output, or 0 for all that the window has.
const SHAPE := "screen_shape"  ## A key of SHAPES, or "" for the whole window.
const UPSCALING := "upscaling"  ## "plain" or "metalfx": how fewer pixels fill the window.
const FULL_SCREEN := "full_screen"  ## Absent until the visitor chooses.
const HEIGHTS: Array[int] = [720, 900, 1080, 1440, 1800, 2160]
## Width for each unit of height. Only those narrower than the window apply.
const SHAPES := {"16:9": 16.0 / 9.0, "21:9": 64.0 / 27.0, "32:9": 32.0 / 9.0}
const REST := 5  ## Frames between two changes of the renderer's buffers.
const LARGE := 8.0e6  ## Pixels.
## Pixel budget for automatic full-screen scaling (~2560 x 1440). Larger screens scale down
## to stay smooth with MetalFX unless the visitor picks a higher resolution by hand.
const AUTO_PIXELS := 3.7e6
const SHADOWS := "rendering/lights_and_shadows/"
## Each level but HIGH, which is read from the project as it starts.
const LEVELS := {
	LOW: {"msaa": Viewport.MSAA_2X, "smaa": false, "scale": 0.7, "shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssr": false, "ssr_steps": 24, "ssil": false, "ssao": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, "contact": false, "air": false},
	MEDIUM: {"msaa": Viewport.MSAA_4X, "smaa": true, "scale": 0.85, "shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssr": true, "ssr_steps": 32, "ssil": false, "ssao": RenderingServer.ENV_SSAO_QUALITY_LOW, "contact": false, "air": false},
	ULTRA: {"msaa": Viewport.MSAA_8X, "smaa": true, "scale": 1.0, "shadow_size": 8192, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "ssr": true, "ssr_steps": 64, "ssil": true, "ssao": RenderingServer.ENV_SSAO_QUALITY_HIGH, "contact": true, "air": true},
}

var level: int = HIGH:
	set(value):
		set_level(value)
	get:
		return _level

var _level: int = HIGH
var _resolution := 0.0
var _full: Variant = null
var _designed_page: Vector2i
var _changed_at := -REST
var _emptied := false
var _indoors := false
var _high: Dictionary
## Held weakly, because it belongs to the scene.
var _environment: WeakRef


func _ready() -> void:
	var view := get_viewport()
	_high = {
		"msaa": view.msaa_3d,
		"smaa": view.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA,
		"scale": view.scaling_3d_scale,
		"shadow_size": ProjectSettings.get_setting_with_override(SHADOWS + "directional_shadow/size"),
		"shadow_filter": ProjectSettings.get_setting_with_override(SHADOWS + "directional_shadow/soft_shadow_filter_quality"),
		"ssr": true, "ssr_steps": 48, "ssil": true,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "contact": true, "air": true,
	}
	set_process(false)
	_designed_page = get_tree().root.content_scale_size
	get_tree().root.size_changed.connect(_follow_window)
	GameState.settings_changed.connect(_follow_setting)
	_follow_setting()


func set_level(value: int, persist: bool = true) -> void:
	GameState.set_setting(SETTING, clampi(value, LOW, ULTRA), persist)


## What the current level uses, for menus and tests.
func current() -> Dictionary:
	return _high if _level == HIGH else LEVELS[_level]


## AtmosphereController hands over each new environment as it left it, which is HIGH.
func use_environment(environment: Environment) -> void:
	_environment = weakref(environment)
	_high["ssr"] = environment.ssr_enabled
	_high["ssr_steps"] = environment.ssr_max_steps
	_high["ssil"] = environment.ssil_enabled
	_apply_environment()


## SSR and SSIL are kept for enclosed interiors. Outdoors, baked 3D ship light, probes and
## the ocean's own reflections already cover them without the full-screen raymarch cost.
func set_indoors(indoors: bool) -> void:
	if _indoors == indoors:
		return
	_indoors = indoors
	_apply_environment()


## The share of the output that is drawn now, at most 1.
func resolution() -> float:
	return clampf(_resolution, 0.5, 1.0) if _resolution > 0.0 else minf(1.0, current()["scale"])


## The part of the window that the picture fills, in pixels. The rest is black.
func picture_size() -> Vector2i:
	var window := get_tree().root.size
	var wide := _shape()
	return window if wide <= 0.0 else Vector2i(roundi(window.y * wide), window.y)


## The pixels that the ship is drawn with now, before they are spread over the picture.
func drawn_size() -> Vector2i:
	return Vector2i(Vector2(picture_size()) * _share())


## Outputs to choose from, largest first: the picture's own, then the usual heights down to
## half of it. One saved on another screen stays in the list.
func outputs() -> Array[Vector2i]:
	var own := picture_size()
	var saved := _saved_height()
	var heights := HEIGHTS.filter(func(high: int) -> bool: return high < own.y and high * 2 >= own.y)
	if saved > 0 and saved < own.y and saved not in heights:
		heights.append(saved)
	heights.sort()
	heights.reverse()
	var sizes: Array[Vector2i] = [own]
	for high: int in heights:
		sizes.append(Vector2i(roundi(float(own.x) * high / own.y), high))
	return sizes


## The keys of SHAPES that this window has room for.
func shapes() -> Array:
	var window := Vector2(get_tree().root.size)
	return SHAPES.keys().filter(func(key: String) -> bool: return window.y * SHAPES[key] < window.x * 0.99)


static func has_metalfx() -> bool:
	var device := RenderingServer.get_rendering_device()
	return device != null and device.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL)


func _saved_height() -> int:
	var saved: Variant = GameState.get_setting(OUTPUT, 0)
	return maxi(0, int(saved)) if saved is int or saved is float else 0


func _shape() -> float:
	var saved := str(GameState.get_setting(SHAPE, ""))
	return SHAPES[saved] if saved in shapes() else 0.0


## Share of the picture's own pixels in each direction.
func _share() -> float:
	var share: float = resolution() if _resolution > 0.0 else current()["scale"]
	var own := picture_size()
	var high := _saved_height()
	if high > 0:
		return share * minf(1.0, float(high) / own.y)
	var pixels := float(own.x) * float(own.y)
	if pixels > AUTO_PIXELS:
		return share * clampf(sqrt(AUTO_PIXELS / pixels), 0.5, 1.0)
	return share


## Effective 3D resolution when Resolution is set to Auto (output_height = 0).
func auto_drawn_size() -> Vector2i:
	var own := picture_size()
	var pixels := float(own.x) * float(own.y)
	if pixels <= AUTO_PIXELS:
		return own
	var scale := clampf(sqrt(AUTO_PIXELS / pixels), 0.5, 1.0)
	return Vector2i(roundi(own.x * scale), roundi(own.y * scale))


func _upscaling_mode() -> Viewport.Scaling3DMode:
	var saved: Variant = GameState.get_setting(UPSCALING, "metalfx")
	var wanted := str(saved) if saved is String and saved in ["plain", "metalfx"] else "metalfx"
	return Viewport.SCALING_3D_MODE_METALFX_SPATIAL if has_metalfx() and wanted == "metalfx" else Viewport.SCALING_3D_MODE_BILINEAR


## Fits the live viewport to the settings and the window. Each change here makes the renderer's
## buffers afresh, up to 4 GB on a very large screen, and the old ones go only some frames later.
## So a change soon after another waits, and quick steps through a list become one. A large
## picture is first drawn very small for as long, so that old and new are never held together.
func _follow_window() -> void:
	var drawing := RenderingServer.get_rendering_device() != null
	if drawing and Engine.get_process_frames() - _changed_at < REST:
		set_process(true)
		return
	set_process(false)
	var window := get_tree().root
	var now := current()
	var wide := _shape()
	var share := _share()
	var drawn := Vector2(picture_size()) * share
	var msaa: int = now["msaa"]
	if msaa > Viewport.MSAA_4X and drawn.x * drawn.y > AUTO_PIXELS:
		msaa = Viewport.MSAA_4X
	# The pages are laid out for a height of 1080, whatever the shape.
	var wanted := {
		"msaa_3d": msaa,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_SMAA if now["smaa"] else Viewport.SCREEN_SPACE_AA_DISABLED,
		# The engine leaves the upscaler out by itself where nothing needs it.
		"scaling_3d_mode": _upscaling_mode(),
		"scaling_3d_scale": share,
		"content_scale_size": _designed_page if wide <= 0.0 else Vector2i(roundi(_designed_page.y * wide), _designed_page.y),
		"content_scale_aspect": Window.CONTENT_SCALE_ASPECT_EXPAND if wide <= 0.0 else Window.CONTENT_SCALE_ASPECT_KEEP,
	}
	var changed := wanted.keys().filter(func(key: String) -> bool:
		return not is_equal_approx(window.get(key), wanted[key]) if key == "scaling_3d_scale" else window.get(key) != wanted[key])
	var emptied := _emptied
	_emptied = false
	if changed.is_empty():
		return
	_changed_at = Engine.get_process_frames()
	var size := Vector2(picture_size()) * maxf(window.scaling_3d_scale, wanted["scaling_3d_scale"])
	if drawing and not emptied and size.x * size.y > LARGE:
		_emptied = true
		window.scaling_3d_scale = 0.25
		set_process(true)
		return
	for key: String in changed:
		window.set(key, wanted[key])


func _process(_delta: float) -> void:
	_follow_window()


func is_full_screen() -> bool:
	return bool(_full) if _full != null else DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


func _follow_screen() -> void:
	var saved: Variant = GameState.get_setting(RESOLUTION, 0.0)
	var share := float(saved) if saved is int or saved is float else 0.0
	_resolution = share
	var full: Variant = GameState.get_setting(FULL_SCREEN)
	if full is bool and full != _full:
		_full = full
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func _follow_setting() -> void:
	_follow_screen()
	var saved: Variant = GameState.get_setting(SETTING, HIGH)
	var wanted := clampi(int(saved), LOW, ULTRA) if saved is int or saved is float else HIGH
	if wanted == _level:
		_follow_window()
		return
	_level = wanted
	_apply()
	level_changed.emit(_level)


func _apply() -> void:
	var now := current()
	_follow_window()
	RenderingServer.directional_shadow_atlas_set_size(now["shadow_size"], ProjectSettings.get_setting_with_override(SHADOWS + "directional_shadow/16_bits"))
	RenderingServer.directional_soft_shadow_filter_set_quality(now["shadow_filter"])
	RenderingServer.environment_set_ssao_quality(now["ssao"], true, 0.5, 2, 50.0, 300.0)
	_apply_environment()


func _apply_environment() -> void:
	var environment := _environment.get_ref() as Environment if _environment else null
	if environment == null:
		return
	var now := current()
	environment.ssr_enabled = now["ssr"] and _indoors
	environment.ssr_max_steps = now["ssr_steps"]
	environment.ssil_enabled = now["ssil"] and _indoors
