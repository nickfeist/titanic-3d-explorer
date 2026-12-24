class_name FolioSheet
extends KitPage

## The sheet of paper that the Log, the stories, the class table and the credits are printed on.

const WIDE := 1620.0  ## The width of `content`.


func _init() -> void:
	super(KitPage.Kind.PAPER)
	for margin: Array in [["left", 150], ["right", 150], ["top", 122], ["bottom", 186]]:
		content.add_theme_constant_override("margin_" + margin[0], margin[1])


## Lays `inside` over the whole of the page's margins. It is not in a container, so that a long
## text can never push the page out of shape while it is laid out.
static func fill(page: KitPage, inside: Control) -> void:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.content.add_child(holder)
	holder.add_child(inside)
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Opens the sheet. If another page closed a moment ago, the picture behind stays as it is,
## so that it never flashes sharp between the two.
func turn_to(first: Control, settled: bool = false) -> void:
	var layer := get_parent()
	while layer is Control:
		layer = layer.get_parent()
	for left: Node in layer.get_children() if layer != null else []:
		if left is ColorRect and left.material is ShaderMaterial and (left.material as ShaderMaterial).shader == PICTURE_SHADER:
			(left as ColorRect).visible = false
			left.queue_free()
			settled = true
	open(first, settled)


## Tab goes round inside `root`.
static func close_ring(root: Control) -> void:
	var all := PanelFocus.controls_in(root)
	if all.is_empty():
		return
	for item in all:
		item.focus_next = NodePath()
		item.focus_previous = NodePath()
	all[-1].focus_next = all[-1].get_path_to(all[0])
	all[0].focus_previous = all[0].get_path_to(all[-1])


## Left and right step through everything on the page that can be chosen.
static func step_along(root: Control, by: int) -> void:
	var all := PanelFocus.controls_in(root)
	var at := all.find(root.get_viewport().gui_get_focus_owner())
	if not all.is_empty():
		all[clampi(at + by, 0, all.size() - 1)].grab_focus()


static func gap(high: float) -> Control:
	var space := Control.new()
	space.custom_minimum_size.y = high
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return space
