class_name Boot
extends CanvasLayer

## The first thing on screen: a picture of the ship and a fine line that fills while the
## game loads behind it. The engine shows the same picture before any script runs
## (boot_splash in project.godot).
##
## On a new computer the graphics driver must translate every shader once. That holds the
## first frame of the ship for some 35 seconds, and the line with it: the words say so.
## Translating in the background instead, with the line moving, was tried on 25 December
## 2026 in five ways. All were slower, by 12 to 30 seconds or more: the driver works faster
## for a game that waits for it.

const MAIN := "res://scenes/main.tscn"
const PICTURE := preload("res://assets/ui/first_picture.png")
const READY_FILE := "user://shaders_ready.txt"
const FADE := 0.9
## How far the line has come when the scene is loaded, on a first start and on later ones.
const LOADED_FIRST := 0.3
const LOADED := 0.7

static var _first := -1

var progress := 0.0
var _line := ColorRect.new()
var _track := ColorRect.new()
var _all := Control.new()


## True until the shaders of this game, engine and graphics chip have been made once on this
## computer.
static func is_first_start() -> bool:
	if _first < 0:
		_first = int(not FileAccess.file_exists(READY_FILE) or FileAccess.get_file_as_string(READY_FILE) != _ready_mark())
	return _first == 1


static func _ready_mark() -> String:
	return "%s %s %s" % [ProjectSettings.get_setting("application/config/version", ""), Engine.get_version_info()["hash"], RenderingServer.get_video_adapter_name()]


func _ready() -> void:
	layer = 128
	_build()
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_packed.call_deferred(load(MAIN))
		return
	await _drawn()
	var scene: PackedScene = await _load_scene()
	await _drawn() # So that the line is seen where it will wait.
	await _enter(scene)
	await _until_shown(get_tree().current_scene)
	var file := FileAccess.open(READY_FILE, FileAccess.WRITE)
	if file:
		file.store_string(_ready_mark())
	if not GameState.is_reduced_motion():
		await create_tween().tween_property(_all, "modulate:a", 0.0, FADE).finished
	queue_free()


func _build() -> void:
	_all.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_all)
	var picture := TextureRect.new()
	picture.texture = PICTURE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_all.add_child(picture)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	column.offset_left = 96
	column.offset_right = -96
	column.offset_bottom = -72
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_all.add_child(column)
	if is_first_start():
		column.add_child(KitText.new("Making the ship ready", KitType.STRAP))
		column.add_child(KitText.new("The first start takes about a minute, and the line stands still for half of it. Later starts take a few seconds.", KitType.READING, "quiet"))
	_track.custom_minimum_size.y = 2
	_track.color = Color(0.86, 0.72, 0.42, 0.22)
	column.add_child(_track)
	_line.color = Color(0.90, 0.75, 0.44)
	_track.add_child(_line)


func _advance(to: float) -> void:
	progress = maxf(progress, to)
	_line.size = Vector2(_track.size.x * progress, 2.0)


func _drawn() -> void:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame


func _load_scene() -> PackedScene:
	ResourceLoader.load_threaded_request(MAIN)
	var end := LOADED_FIRST if is_first_start() else LOADED
	var share := []
	while ResourceLoader.load_threaded_get_status(MAIN, share) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_advance(end * share[0])
		await get_tree().process_frame
	_advance(end)
	return ResourceLoader.load_threaded_get(MAIN)


## The ship becomes the running scene, under the picture. The engine must make the change:
## with add_child() here, a game closed soon after a first start hung for ever (Godot 4.8).
func _enter(scene: PackedScene) -> void:
	var tree := get_tree()
	tree.current_scene = null # So that this picture outlives the change.
	tree.change_scene_to_packed(scene)
	await tree.scene_changed


func _until_shown(main: Node) -> void:
	for i in 3:
		await _drawn()
		_advance(0.92 + 0.02 * i)
	if TitleScreen.wanted(main):
		while not main.title_screen.is_steady:
			await get_tree().process_frame
	_advance(1.0)
