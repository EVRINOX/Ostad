extends CanvasLayer

const INK: Color = Color("#14221f")
const PAPER: Color = Color("#f4f1e7")
const ACCENT: Color = Color("#c7d65d")

var info: Label
var controls: Array[TouchScreenButton] = []

func _ready() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK, 0.94)
	style.set_corner_radius_all(12)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	info = Label.new()
	info.add_theme_color_override("font_color", PAPER)
	info.add_theme_font_size_override("font_size", 23)
	panel.add_child(info)
	_make_control("steer_left", "LEFT")
	_make_control("steer_right", "RIGHT")
	_make_control("brake", "BRAKE")
	_make_control("accelerate", "GO")
	get_viewport().size_changed.connect(_layout_controls)
	_layout_controls()

func _make_control(action_name: StringName, caption: String) -> void:
	var control := TouchScreenButton.new()
	control.action = action_name
	var shape := RectangleShape2D.new()
	shape.size = Vector2(116, 78)
	control.shape = shape
	control.texture_normal = _texture(Color(INK, 0.86))
	control.texture_pressed = _texture(ACCENT.darkened(0.25))
	add_child(control)
	var label := Label.new()
	label.text = caption
	label.size = Vector2(116,78)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.add_child(label)
	controls.append(control)

func _texture(color: Color) -> ImageTexture:
	var image := Image.create(116,78,false,Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)

func _layout_controls() -> void:
	var screen := get_viewport().get_visible_rect().size
	for i in controls.size():
		var x: float = 22.0 + i * 126.0 if i < 2 else screen.x - 22.0 - (4-i)*126.0 + 10.0
		controls[i].position = Vector2(x,screen.y-100)

func update_stats(speed: float, distance: float, status: String = "") -> void:
	info.text = "OSTAD   /   TEST STREET\n%02d km/h   ·   %.2f km\n%s" % [roundi(speed * 3.6), distance/1000.0,status]
