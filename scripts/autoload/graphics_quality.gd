extends Node

## The visitor's graphics quality, saved with the other settings. HIGH is the shipping
## level: it is exactly what project.godot and AtmosphereController set. The other levels
## change the live viewport, the shadow maps and the screen effects around those values.
## An effect with its own detail levels reads `level` and connects to `level_changed`.

signal level_changed(level: int)

enum { LOW, MEDIUM, HIGH, ULTRA }

const SETTING := "graphics_quality"
const RESOLUTION := "resolution"  ## Share of the screen drawn, 0.5 to 1, or 0 for the level's own.
const FULL_SCREEN := "full_screen"  ## Absent until the visitor chooses.
const SHADOWS := "rendering/lights_and_shadows/"
## Each level but HIGH, which is read from the project as it starts.
const LEVELS := {
	LOW: {"msaa": Viewport.MSAA_2X, "smaa": false, "scale": 0.7, "shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, "ssr": false, "ssr_steps": 24, "ssil": false, "ssao": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, "contact": false, "air": false},
	MEDIUM: {"msaa": Viewport.MSAA_4X, "smaa": true, "scale": 0.85, "shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssr": true, "ssr_steps": 32, "ssil": false, "ssao": RenderingServer.ENV_SSAO_QUALITY_LOW, "contact": false, "air": false},
	ULTRA: {"msaa": Viewport.MSAA_8X, "smaa": true, "scale": 1.15, "shadow_size": 8192, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "ssr": true, "ssr_steps": 64, "ssil": true, "ssao": RenderingServer.ENV_SSAO_QUALITY_HIGH, "contact": true, "air": true},
}

var level: int = HIGH:
	set(value):
		set_level(value)
	get:
		return _level

var _level: int = HIGH
var _resolution := 0.0
var _full: Variant = null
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
	if _level != HIGH:
		_apply_environment()


## The share of the screen that is drawn now, at most 1.
func resolution() -> float:
	return clampf(_resolution, 0.5, 1.0) if _resolution > 0.0 else minf(1.0, current()["scale"])


func is_full_screen() -> bool:
	return bool(_full) if _full != null else DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


func _follow_screen() -> void:
	var saved: Variant = GameState.get_setting(RESOLUTION, 0.0)
	var share := float(saved) if saved is int or saved is float else 0.0
	if share != _resolution:
		_resolution = share
		get_viewport().scaling_3d_scale = resolution() if share > 0.0 else current()["scale"]
	var full: Variant = GameState.get_setting(FULL_SCREEN)
	if full is bool and full != _full:
		_full = full
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func _follow_setting() -> void:
	_follow_screen()
	var saved: Variant = GameState.get_setting(SETTING, HIGH)
	var wanted := clampi(int(saved), LOW, ULTRA) if saved is int or saved is float else HIGH
	if wanted == _level:
		return
	_level = wanted
	_apply()
	level_changed.emit(_level)


func _apply() -> void:
	var now := current()
	var view := get_viewport()
	view.msaa_3d = now["msaa"]
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if now["smaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	view.scaling_3d_scale = resolution() if _resolution > 0.0 else now["scale"]
	RenderingServer.directional_shadow_atlas_set_size(now["shadow_size"], ProjectSettings.get_setting_with_override(SHADOWS + "directional_shadow/16_bits"))
	RenderingServer.directional_soft_shadow_filter_set_quality(now["shadow_filter"])
	RenderingServer.environment_set_ssao_quality(now["ssao"], true, 0.5, 2, 50.0, 300.0)
	_apply_environment()


func _apply_environment() -> void:
	var environment := _environment.get_ref() as Environment if _environment else null
	if environment == null:
		return
	var now := current()
	environment.ssr_enabled = now["ssr"]
	environment.ssr_max_steps = now["ssr_steps"]
	environment.ssil_enabled = now["ssil"]
