class_name NoticeLine
extends VBoxContainer

## One piece of news at a time, at the upper left, clear of the prompt and of the way ahead.
## The rest wait their turn, and all of them wait while a page or an activity is open.

const HOLD := 5.0
const BRIEF := 3.0

var waiting: Array[Dictionary] = []
var _now := {}
var _left := 0.0
var _head := DisplayText.new("", KitType.LABEL, "brass")
var _words := DisplayText.new("", KitType.ITEM, "text", 440.0)
var _more := DisplayText.new("", KitType.LABEL, "quiet")
var _keys := KeyLine.new(["toggle_log"], "Open the Log", KitType.LABEL, "quiet")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(Kit.MARGIN, 108)
	add_theme_constant_override("separation", 11)
	add_child(SoftShade.new(SoftShade.CORNER, Vector2(520, 420), 0.90))
	for part: Control in [_head, _words, _more, _keys]:
		add_child(part)
	visible = false
	modulate.a = 0.0


## `news`: {"words"} and, if there is more to say, "head", "more" and "in_log".
func tell(news: Dictionary) -> void:
	if news["words"] == words_now() and _left > 0.0:
		_left = BRIEF
		return
	if news.has("kind"): # Day and night again: only the last one counts.
		waiting = waiting.filter(func(n: Dictionary) -> bool: return n.get("kind") != news["kind"])
		if _now.get("kind") == news["kind"]:
			_left = 0.0
	waiting.append(news)


func words_now() -> String:
	return str(_now.get("words", ""))


func forget() -> void:
	waiting.clear()
	_left = 0.0


## `may_begin`: nothing else is being told, such as the name of a place.
func step(delta: float, may: bool, may_begin: bool) -> void:
	if may:
		_left = maxf(0.0, _left - delta)
	PlaceCard.hug(self)
	PlaceCard.fade_step(self, may and _left > 0.0, delta)
	if may and may_begin and _left <= 0.0 and not visible:
		_now = waiting.pop_front() if not waiting.is_empty() else {}
		if not _now.is_empty():
			_write()


func _write() -> void:
	_left = HOLD if _now.has("head") else BRIEF
	_head.write(_now.get("head", ""))
	_words.write(_now["words"])
	_more.write(_now.get("more", ""))
	_head.visible = _head.text != ""
	_more.visible = _more.text != ""
	_keys.visible = _now.get("in_log", false) and _keys.has_keys()
	reset_size()
