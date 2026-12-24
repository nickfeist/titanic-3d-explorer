class_name KitSound
extends RefCounted

## The three quiet menu sounds, on the UI bus ("Menu sounds" in the settings).


## The focus reaches another item.
static func tick() -> void:
	AudioManager.play_ui("ui_tick", -13.0)


## A switch, a choice or an action.
static func brass() -> void:
	AudioManager.play_ui("ui_brass", -11.0)


## A page or a tab.
static func paper() -> void:
	AudioManager.play_ui("ui_paper", -11.0)
