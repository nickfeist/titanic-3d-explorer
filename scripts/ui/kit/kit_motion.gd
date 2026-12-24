class_name KitMotion
extends RefCounted

## Movement that starts at once and never holds up a key. With reduced motion, things
## fade where they stand and nothing travels.


static func reduced() -> bool:
	return GameState.is_reduced_motion()


## Fades `item` in while it travels `from` pixels to its place. Give it the inside of a
## container's child, or a control placed by anchors, never a container's direct child.
static func arrive(item: Control, from: Vector2 = Vector2.ZERO, seconds: float = Kit.STEP, delay: float = 0.0) -> Tween:
	var tween := _fresh(item)
	item.modulate.a = 0.0
	tween.tween_property(item, "modulate:a", 1.0, seconds).set_delay(delay)
	if from != Vector2.ZERO:
		var home: Vector2 = item.get_meta(&"kit_home") if item.has_meta(&"kit_home") else item.position
		item.set_meta(&"kit_home", home)
		item.position = home if reduced() else home + from
		if not reduced():
			tween.tween_property(item, "position", home, seconds).set_delay(delay)
			tween.finished.connect(item.remove_meta.bind(&"kit_home"))
	return tween


static func fade(item: CanvasItem, alpha: float, seconds: float = Kit.QUICK) -> Tween:
	var tween := _fresh(item)
	tween.tween_property(item, "modulate:a", alpha, seconds)
	return tween


## One frame of an eased approach, for values a control draws itself.
static func approach(now: float, goal: float, delta: float, seconds: float = Kit.QUICK) -> float:
	return goal if absf(goal - now) < 0.004 else lerpf(now, goal, 1.0 - exp(-delta * 4.0 / seconds))


static func _fresh(item: CanvasItem) -> Tween:
	var old: Variant = item.get_meta(&"kit_tween") if item.has_meta(&"kit_tween") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var tween := item.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	item.set_meta(&"kit_tween", tween)
	return tween
