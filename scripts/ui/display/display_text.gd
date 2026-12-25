class_name DisplayText
extends KitText

## A KitText as wide as its own words, up to `widest`, and not as wide as a page. The letters
## have a soft dark halo, so that they need no box on white paint.

const HALO := Color(0.03, 0.045, 0.075)
## [reach in pixels, how dense], the widest first.
const RINGS := [[40, 0.07], [30, 0.09], [21, 0.12], [13, 0.16], [6, 0.20]]

var widest: float


func _init(words: String = "", type_style: int = KitType.READING, color_role: String = "text", most: float = 0.0) -> void:
	super(words, type_style, color_role)
	widest = most
	autowrap_mode = TextServer.AUTOWRAP_OFF


## The colours depend on where it hangs.
func _enter_tree() -> void:
	if is_node_ready():
		_restyle()


func write(words: String) -> void:
	if words != text:
		text = words
		_fit()


func _restyle() -> void:
	super()
	add_theme_constant_override("line_spacing", -8 if style in [KitType.DISPLAY, KitType.HEADING] else 3)
	var look := LabelSettings.new()
	look.font = KitType.font(style)
	look.font_size = KitType.size(style)
	look.font_color = Kit.color(self, role)
	look.line_spacing = get_theme_constant("line_spacing")
	# Dark ink on a slip of paper needs no halo.
	look.stacked_shadow_count = 0 if Kit.color(self, "text") == Kit.ON_PAPER["text"] else RINGS.size()
	for i in look.stacked_shadow_count:
		look.set("stacked_shadow_%d/offset" % i, Vector2.ZERO)
		look.set("stacked_shadow_%d/outline_size" % i, RINGS[i][0])
		look.set("stacked_shadow_%d/color" % i, Color(HALO, RINGS[i][1]))
	label_settings = look
	_fit()


## The first use of a letter in a style would otherwise make the game wait while its halo is
## drawn: 45 ms for the name of a place. So all of them are drawn at the start, out of sight.
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789é .,:;'’&()–-"


static func warm_up(on: Node) -> void:
	var out_of_sight := Node2D.new()
	out_of_sight.position = Vector2(-9000, -9000)
	for type_style: int in [KitType.DISPLAY, KitType.ITEM, KitType.READING, KitType.LABEL]:
		out_of_sight.add_child(DisplayText.new(LETTERS, type_style))
	out_of_sight.add_child(KitKey.for_key(KEY_W))
	on.add_child(out_of_sight)
	var tree := on.get_tree()
	await tree.process_frame
	await tree.process_frame
	if is_instance_valid(out_of_sight):
		out_of_sight.queue_free()


## How much of the picture the halo hides close to a letter.
static func halo_cover() -> float:
	var clear := 1.0
	for ring: Array in RINGS:
		clear *= 1.0 - ring[1]
	return 1.0 - clear


func _fit() -> void:
	if widest <= 0.0:
		custom_minimum_size.x = 0.0
		return
	var longest := 0.0
	for line in text.split("\n"):
		longest = maxf(longest, KitType.width(style, line) + 2.0)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if longest > widest else TextServer.AUTOWRAP_OFF
	custom_minimum_size.x = minf(longest, widest)
	reset_size()
