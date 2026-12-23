extends MiniInteraction

## The smallest useful activity, for tests/m3/activity_core.gd and as an example to copy.
## A handle is pulled with the Down arrow or a button. It rings a bell and springs back.

const REST := Vector3(0.0, 0.3, 0.0)

var pulls := 0

@onready var _handle: Node3D = $Handle


func _play() -> void:
	_show_count()


func _reset() -> void:
	pulls = 0
	_handle.position = REST


func _play_demo() -> void:
	pull()
	after(1.0, pull)
	after(2.0, finish_demo)


func handle_interaction_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.keycode == KEY_DOWN:
		if event.pressed and not event.echo:
			pull()
		return true
	return false


func pull() -> void:
	pulls += 1
	animate(_handle, "position", REST + Vector3.DOWN * 0.2, 0.2)
	play_sound("telegraph_bell", "[Bell] The sample bell rings.")
	after(0.4, animate.bind(_handle, ^"position", REST, 0.2))
	_show_count()


func _show_count() -> void:
	set_status("Bell rung %d times" % pulls)
