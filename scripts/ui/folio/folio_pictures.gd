class_name FolioPictures
extends Node

## Loads pictures on another thread, so that no page waits for one. want() calls `done` at
## once if the picture is at hand, and otherwise when it arrives, with null if it cannot be read.

var _asked: Dictionary = {}  ## Path -> the callables waiting for it.
var _kept: Dictionary = {}   ## Path -> a texture held ready.
var _wanted_now: Array = []


func want(path: String, done: Callable) -> void:
	if _kept.has(path):
		done.call(_kept[path])
	elif ResourceLoader.has_cached(path):
		done.call(load(path))
	elif _asked.has(path):
		_asked[path].append(done)
	elif ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
		_asked[path] = [done]
	else:
		done.call(null)


## Holds these pictures ready and lets go of all others.
func keep(paths: Array) -> void:
	_wanted_now = paths
	for path: String in _kept.keys():
		if path not in paths:
			_kept.erase(path)
	for path: String in paths:
		if path != "" and not _kept.has(path):
			want(path, func(texture: Texture2D) -> void:
				if texture != null and path in _wanted_now:
					_kept[path] = texture)


## Nobody waits any more.
func forget() -> void:
	keep([])
	for path: String in _asked:
		_asked[path] = []


func _process(_delta: float) -> void:
	for path: String in _asked.keys():
		var state := ResourceLoader.load_threaded_get_status(path)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var texture := ResourceLoader.load_threaded_get(path) as Texture2D if state == ResourceLoader.THREAD_LOAD_LOADED else null
		var waiting: Array = _asked[path]
		_asked.erase(path)
		for done: Callable in waiting:
			if done.is_valid():
				done.call(texture)
