extends CanvasLayer

const INK: Color = Color("#14221f")
const PAPER: Color = Color("#f4f1e7")
const ACCENT: Color = Color("#c7d65d")

signal action_requested
signal vehicle_requested(id: String)
signal return_requested
signal low_graphics_requested(enabled: bool)
signal region_requested(path: String)
const REGIONS: Array[String] = ["dhaka_university","padma_bridge","chattogram"]
var map_button: Button
var region_picker: OptionButton

var info: Label
var attribution_label: Label
var action_button: Button
var vehicle_picker: OptionButton
var return_button: Button
var graphics_button: Button
var _low_graphics: bool = false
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
	var content := VBoxContainer.new()
	panel.add_child(content)
	info = Label.new()
	info.add_theme_color_override("font_color", PAPER)
	info.add_theme_font_size_override("font_size", 23)
	content.add_child(info)
	attribution_label = Label.new()
	attribution_label.add_theme_font_size_override("font_size",15)
	attribution_label.add_theme_color_override("font_color",PAPER)
	content.add_child(attribution_label)
	vehicle_picker = OptionButton.new()
	vehicle_picker.custom_minimum_size = Vector2(280,48)
	vehicle_picker.add_theme_font_size_override("font_size",20)
	for i in VehicleCatalog.VEHICLES.size():
		var entry: Dictionary = VehicleCatalog.VEHICLES[i]
		vehicle_picker.add_item("%s · Tk %d/day" % [entry["label"],entry["rent"]],i)
	vehicle_picker.item_selected.connect(func(i: int): vehicle_requested.emit(VehicleCatalog.VEHICLES[i]["id"]))
	content.add_child(vehicle_picker)
	action_button = Button.new()
	action_button.custom_minimum_size = Vector2(250, 48)
	action_button.add_theme_font_size_override("font_size", 20)
	action_button.pressed.connect(func(): action_requested.emit())
	content.add_child(action_button)
	return_button = Button.new()
	return_button.text = "GARAGE"
	return_button.custom_minimum_size = Vector2(250,42)
	return_button.pressed.connect(func(): return_requested.emit())
	content.add_child(return_button)
	graphics_button = Button.new()
	graphics_button.text = "Graphics: Balanced"
	graphics_button.custom_minimum_size = Vector2(200,44)
	graphics_button.pressed.connect(_toggle_graphics)
	add_child(graphics_button)
	map_button = Button.new()
	map_button.text = "Explore map"
	map_button.custom_minimum_size = Vector2(200,48)
	map_button.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/map_preview.tscn"))
	add_child(map_button)
	region_picker = OptionButton.new()
	region_picker.custom_minimum_size = Vector2(220,48)
	for title in ["Dhaka / Nilkhet","Padma Bridge","Chattogram hills"]:
		region_picker.add_item(title)
	region_picker.item_selected.connect(func(i: int): region_requested.emit("res://world/regions/"+REGIONS[i]))
	add_child(region_picker)
	region_picker.hide()
	_make_control("steer_left", "LEFT")
	_make_control("steer_right", "RIGHT")
	_make_control("reverse", "REV")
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
	graphics_button.position = Vector2(screen.x-218.0,18.0)
	map_button.position = Vector2(screen.x-218.0,72.0)
	region_picker.position = Vector2(screen.x-238.0,126.0)
	for i in controls.size():
		var x: float = 22.0 + i * 126.0 if i < 2 else screen.x - 22.0 - (5-i)*126.0 + 10.0
		controls[i].position = Vector2(x,screen.y-100)

func update_stats(speed: float, distance: float, shift: ShiftLedger, task: String, action_label: String, enabled: bool, message: String, target_m: float, region_label: String, heading: String, attribution: String, can_return: bool, returning: bool) -> void:
	info.text = "OSTAD  /  %s\n%02d km/h  ·  %.2f km  ·  %d%% charge\nDay %d  |  Wallet Tk %d\nFares Tk %d  |  Garage due Tk %d\n%s  ·  %dm %s\n%s" % [
		region_label, roundi(absf(speed) * 3.6), distance/1000.0, roundi(shift.remaining_charge()*100.0),
		shift.day, shift.wallet_bdt, shift.fares_bdt, shift.rent_bdt if shift.active else 0,
		task, roundi(target_m), heading, message]
	attribution_label.text = attribution
	attribution_label.visible = not attribution.is_empty()
	vehicle_picker.visible = not shift.active
	map_button.visible = not shift.active
	return_button.visible = shift.active and can_return
	return_button.text = "CONTINUE JOBS" if returning else "GO TO GARAGE"
	action_button.text = action_label
	action_button.disabled = not enabled

func update_preview(speed: float, distance: float, source: String, attribution: String, count: int) -> void:
	action_button.hide()
	vehicle_picker.hide()
	return_button.hide()
	attribution_label.text = attribution
	attribution_label.visible = not attribution.is_empty()
	info.text = "OSTAD  /  ROAD PREVIEW\n%02d km/h  ·  %.2f km  ·  %d tiles\n%s" % [
		roundi(absf(speed)*3.6), distance/1000.0, count, source]

func _toggle_graphics() -> void:
	_low_graphics = not _low_graphics
	graphics_button.text = "Graphics: Low" if _low_graphics else "Graphics: Balanced"
	low_graphics_requested.emit(_low_graphics)

func enable_map_preview() -> void:
	map_button.text = "Back to rental"
	for connection in map_button.pressed.get_connections():
		map_button.pressed.disconnect(connection["callable"])
	map_button.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))
	region_picker.show()
