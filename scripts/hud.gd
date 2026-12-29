extends CanvasLayer

const INK := Color("#14221f")
const PAPER := Color("#f4f1e7")
const ACCENT := Color("#c7d65d")
const REGIONS: Array[String] = ["dhaka_city","padma_bridge","chattogram","dhaka_university"]
const DRIVE_ACTIONS: Array[StringName] = [&"steer_left",&"steer_right",&"reverse",&"brake",&"accelerate"]

signal action_requested
signal vehicle_requested(id: String)
signal return_requested
signal early_return_requested
signal low_graphics_requested(enabled: bool)
signal region_requested(path: String)
signal modal_changed(open: bool)
signal camera_requested
signal mute_requested(enabled: bool)
signal next_rider_requested
signal station_requested
signal station_selected(station: Dictionary)
signal service_requested(line: int)
signal weather_requested(mode: int)
signal time_requested(part: int, season: int)
signal fare_answered(answer: int)

var map_button: Button
var region_picker: OptionButton
var graphics_button: Button
var return_button: Button
var action_button: Button
var inventory_button: Button
var settings_button: Button
var camera_button: Button
var info: Label
var attribution_label: Label
var controls: Array[TouchScreenButton] = []
var _low_graphics: bool = false
var _muted: bool = false
var _minimal: bool = false
var _preview: bool = false
var _active: bool = false
var _returning: bool = false
var _selected: String = "cng"
var _inspect: String = "cng"
var _instrument: PanelContainer
var _arrows: Array[Polygon2D] = []
var _charge: ProgressBar
var _wallet: Label
var _clock: Label
var _time_button: Button
var _season_button: Button
var _time_choice: int = -1
var _season: int = 0
var _weather: int = -1
var _line: int = 0
var _service_button: Button
var _weather_button: Button
var _overview: CityOverview
var _overview_open: bool = false
var _minimap: DrivingMinimap
var _route: PanelContainer
var _route_text: Label
var _nav_icon: TextureRect
var _message: Label
var _message_time: float = 0.0
var _last_message: String = ""
var _garage: PanelContainer
var _settings: PanelContainer
var _rent_button: Button
var _early_button: Button
var _explore_button: Button
var _garage_label: Label
var _vehicle_rows: Array[Button] = []
var _confirm: ConfirmationDialog
var _horn: TouchScreenButton
var light_button: TouchScreenButton
var signal_buttons: Array[TouchScreenButton] = []
var garage_button: Button
var recovery_fee: int = 0
var riders_waiting: int = 0
var station_wanted: bool = false
var charging := false
var low_charge: bool = false
var rider_button: Button
var station_button: Button
var _bargain: PanelContainer
var _bargain_title: Label
var _bargain_line: Label
var _bargain_buttons: Array[Button] = []
const BANGLA := preload("res://assets/fonts/NotoSansBengali-Regular.ttf")

func _ready() -> void:
	_instrument = _panel(0.82)
	add_child(_instrument)
	var instrument_box := VBoxContainer.new()
	instrument_box.add_theme_constant_override("separation",1)
	_instrument.add_child(instrument_box)
	info = _label("0 km/h",32)
	instrument_box.add_child(info)
	_wallet = _label("Tk 0   ·   100% charge",16)
	instrument_box.add_child(_wallet)
	_clock = _label("",13)
	instrument_box.add_child(_clock)
	_charge = ProgressBar.new()
	_charge.show_percentage = false
	_charge.custom_minimum_size = Vector2(200,8)
	_charge.max_value = 100
	var charge_style := StyleBoxFlat.new()
	charge_style.bg_color = Color("#aede88")
	charge_style.set_corner_radius_all(3)
	_charge.add_theme_stylebox_override("fill",charge_style)
	instrument_box.add_child(_charge)
	_minimap = DrivingMinimap.new()
	_minimap.name = "DrivingMinimap"
	_minimap.size = Vector2(245,184)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_minimap)
	var expand := Button.new()
	expand.name = "ExpandMap"
	expand.flat = true
	expand.tooltip_text = "Open city map"
	expand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap.add_child(expand)
	expand.pressed.connect(_map_pressed)
	_route = _panel(0.82)
	add_child(_route)
	var route_box := HBoxContainer.new()
	_route.add_child(route_box)
	_nav_icon = TextureRect.new()
	_nav_icon.texture = _icon("nav")
	_nav_icon.custom_minimum_size = Vector2(44,44)
	_nav_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_nav_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	route_box.add_child(_nav_icon)
	_route_text = _label("Garage",20)
	_route_text.custom_minimum_size = Vector2(275,0)
	_route_text.add_theme_font_size_override("font_size",17)
	route_box.add_child(_route_text)
	_message = _label("",20)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_color_override("font_shadow_color",Color.BLACK)
	_message.add_theme_constant_override("shadow_offset_x",2)
	_message.add_theme_constant_override("shadow_offset_y",2)
	_message.hide()
	add_child(_message)
	attribution_label = _label("© OpenStreetMap contributors · Elevation: Mapzen / AWS",12)
	attribution_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attribution_label.add_theme_color_override("font_shadow_color",Color.BLACK)
	attribution_label.add_theme_constant_override("shadow_offset_y",1)
	add_child(attribution_label)
	inventory_button = _icon_button("garage","Vehicle inventory")
	inventory_button.pressed.connect(func(): open_inventory(not _garage.visible))
	add_child(inventory_button)
	settings_button = _icon_button("settings","Settings")
	settings_button.pressed.connect(func(): _open_settings(not _settings.visible))
	add_child(settings_button)
	camera_button = _icon_button("camera","Change camera")
	camera_button.pressed.connect(func(): camera_requested.emit())
	add_child(camera_button)
	map_button = _icon_button("map","Explore map")
	map_button.pressed.connect(_map_pressed)
	add_child(map_button)
	region_picker = OptionButton.new()
	region_picker.custom_minimum_size = Vector2(240,52)
	for title in ["Dhaka city","Padma Bridge","Chattogram hills","Nilkhet pilot"]:
		region_picker.add_item(title)
	region_picker.item_selected.connect(func(i: int): region_requested.emit("res://world/regions/"+REGIONS[i]))
	add_child(region_picker)
	region_picker.hide()
	action_button = _button("Board passenger",Vector2(260,64),true)
	action_button.icon = _icon("person")
	action_button.pressed.connect(func(): action_requested.emit())
	add_child(action_button)
	action_button.hide()
	garage_button = _button("To garage",Vector2(190,52))
	garage_button.icon = _icon("garage")
	garage_button.pressed.connect(func(): return_requested.emit())
	add_child(garage_button)
	garage_button.hide()
	rider_button = _button("Other rider",Vector2(190,52))
	rider_button.icon = _icon("person")
	rider_button.pressed.connect(func(): next_rider_requested.emit())
	add_child(rider_button)
	rider_button.hide()
	station_button = _button("Charge",Vector2(190,52))
	station_button.icon = _icon("pin")
	station_button.pressed.connect(func(): station_requested.emit())
	add_child(station_button)
	station_button.hide()
	_build_bargain()
	for i in DRIVE_ACTIONS.size():
		controls.append(_touch(DRIVE_ACTIONS[i],["left","right","reverse","brake","accelerate"][i]))
	_horn = _touch(&"horn","horn")
	light_button = _touch(&"lights","lights")
	signal_buttons = [_touch(&"indicate_left","signal_left"),_touch(&"indicate_right","signal_right")]
	_build_inventory()
	_build_settings()
	_overview = CityOverview.new()
	_overview.mouse_filter = Control.MOUSE_FILTER_STOP
	_overview.station_selected.connect(func(station: Dictionary):
		station_selected.emit(station)
		_map_pressed())
	_overview.closed.connect(_map_pressed)
	add_child(_overview)
	_overview.hide()
	# Keep the existing map button above the overview for dismissal.
	move_child(map_button,-1)
	get_viewport().size_changed.connect(_layout_controls)
	_layout_controls()

func _panel(alpha: float = 0.97) -> PanelContainer:
	var node := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK,alpha)
	style.border_color = Color(0.68,0.76,0.66,0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	node.add_theme_stylebox_override("panel",style)
	return node

func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color",PAPER)
	label.add_theme_font_size_override("font_size",font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

var _icons: Dictionary = {}

func _icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/ui/%s.png" % name)
	return _icons[name]

func _button(value: String, dimensions: Vector2, primary: bool = false) -> Button:
	var node := Button.new()
	node.text = value
	node.custom_minimum_size = dimensions
	node.add_theme_font_size_override("font_size",20)
	node.add_theme_color_override("font_color",INK if primary else PAPER)
	node.add_theme_color_override("font_hover_color",INK if primary else PAPER)
	node.add_theme_color_override("font_pressed_color",INK if primary else PAPER)
	for state in ["normal","hover","pressed","disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(10)
		style.bg_color = Color("#82904b") if state == "disabled" and primary else (ACCENT if primary else Color("#283c35"))
		if state == "pressed" or state == "hover":
			style.bg_color = style.bg_color.lightened(0.12)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		node.add_theme_stylebox_override(state,style)
	node.add_theme_constant_override("icon_max_width",42)
	return node

func _icon_button(icon_name: String, tooltip: String) -> Button:
	var node := _button("",Vector2(64,64))
	node.icon = _icon(icon_name)
	node.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.expand_icon = true
	node.tooltip_text = tooltip
	return node

func _touch(action_name: StringName, icon_name: String) -> TouchScreenButton:
	var control := TouchScreenButton.new()
	control.action = action_name
	var shape := RectangleShape2D.new()
	shape.size = Vector2(108,108)
	control.shape = shape
	control.shape_centered = true
	control.passby_press = true
	control.texture_normal = _icon(icon_name)
	control.texture_pressed = _icon(icon_name+"_pressed")
	add_child(control)
	return control

func _build_bargain() -> void:
	_bargain = _panel(0.94)
	add_child(_bargain)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	_bargain.add_child(column)
	_bargain_title = _label("",19)
	column.add_child(_bargain_title)
	_bargain_line = _label("",24)
	_bargain_line.add_theme_font_override("font",BANGLA)
	_bargain_line.add_theme_color_override("font_color",ACCENT)
	column.add_child(_bargain_line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	column.add_child(row)
	for i in 4:
		var button := _button("",Vector2(134,58),i == 0)
		var answer: int = i if i < 3 else -1
		button.pressed.connect(func(): fare_answered.emit(answer))
		row.add_child(button)
		_bargain_buttons.append(button)
	_bargain.hide()

func open_bargain(rider: Dispatcher.Rider, asks: Array[int], cargo: bool) -> void:
	_bargain_title.text = "%s to %s  ·  %.1f km  ·  usual fare about Tk %d" % ["Goods" if cargo else "Rider",rider.to_name,rider.distance/1000.0,rider.fair]
	_bargain_line.text = rider.said
	_bargain_buttons[0].text = "Take Tk %d" % rider.offer
	_bargain_buttons[1].text = "Ask Tk %d" % asks[0]
	_bargain_buttons[2].text = "Ask Tk %d" % asks[1]
	_bargain_buttons[3].text = "Refuse"
	_bargain.show()
	_layout_bargain.call_deferred()

func close_bargain() -> void:
	_bargain.hide()

func _layout_bargain() -> void:
	_bargain.reset_size()
	var size := get_viewport().get_visible_rect().size
	_bargain.position = Vector2((size.x-_bargain.size.x)*0.5,size.y*0.5-_bargain.size.y*0.5-60.0)

func _build_inventory() -> void:
	_garage = _panel()
	add_child(_garage)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",7)
	_garage.add_child(list)
	var header := HBoxContainer.new()
	list.add_child(header)
	var title := _label("GARAGE",30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := _icon_button("close","Close inventory")
	close.custom_minimum_size = Vector2(44,44)
	close.pressed.connect(func(): open_inventory(false))
	header.add_child(close)
	_garage_label = _label("Choose your vehicle",19)
	_garage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_garage_label.custom_minimum_size = Vector2(350,64)
	list.add_child(_garage_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(365,220)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	list.add_child(scroll)
	for profile in VehicleCatalog.VEHICLES:
		var id: String = profile["id"]
		var item := _button("%s   ·   Tk %d/day" % [profile["label"],profile["rent"]],Vector2(365,48))
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.toggle_mode = true
		item.pressed.connect(func(): _inspect_vehicle(id))
		rows.add_child(item)
		_vehicle_rows.append(item)
	_rent_button = _button("Rent vehicle",Vector2(365,56),true)
	_rent_button.pressed.connect(func(): action_requested.emit())
	list.add_child(_rent_button)
	return_button = _button("Drive to garage",Vector2(365,50))
	return_button.pressed.connect(func():
		return_requested.emit()
		open_inventory(false))
	list.add_child(return_button)
	_early_button = _button("End rental early",Vector2(365,48))
	_early_button.pressed.connect(func():
		_confirm.dialog_text = _early_text()
		_confirm.popup_centered(Vector2i(520,240)))
	list.add_child(_early_button)
	_explore_button = _button("Free drive / regions",Vector2(365,50))
	_explore_button.pressed.connect(_explore)
	list.add_child(_explore_button)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "End rental?"
	_confirm.ok_button_text = "End rental"
	_confirm.confirmed.connect(func(): early_return_requested.emit())
	add_child(_confirm)
	_garage.hide()
	_refresh_inventory()

func _early_text() -> String:
	var text := "Daily rent is charged and an unfinished trip earns nothing. Any shortfall becomes debt."
	if recovery_fee > 0:
		text = "The garage must fetch the vehicle: Tk %d extra. Driving back is free.\n\n" % recovery_fee+text
	return text

func _build_settings() -> void:
	_settings = _panel()
	add_child(_settings)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	_settings.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	var title := _label("Settings",28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var close := _icon_button("close","Close settings")
	close.pressed.connect(func(): _open_settings(false))
	row.add_child(close)
	graphics_button = _button("Graphics: Balanced",Vector2(290,52))
	graphics_button.pressed.connect(_toggle_graphics)
	column.add_child(graphics_button)
	var sound := _button("Sound: On",Vector2(290,52))
	sound.pressed.connect(func():
		_muted = not _muted
		sound.text = "Sound: Off" if _muted else "Sound: On"
		mute_requested.emit(_muted))
	column.add_child(sound)
	AudioMix.setup()
	for bus: String in ["Voice","Vehicle"]:
		var line := HBoxContainer.new()
		var label := _label(bus,16)
		label.custom_minimum_size.x = 80
		line.add_child(label)
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = AudioMix.volume(bus)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value_changed.connect(func(value: float): AudioMix.set_volume(bus,value))
		line.add_child(slider)
		column.add_child(line)
	_weather_button = _button("Weather: Changes",Vector2(290,52))
	_weather_button.pressed.connect(func():
		_weather = _weather+1 if _weather < 1 else -1
		_weather_button.text = "Weather: "+["Changes","Clear","Rain"][_weather+1]
		weather_requested.emit(_weather))
	column.add_child(_weather_button)
	_service_button = _button("",Vector2(290,52))
	_service_button.pressed.connect(func(): service_requested.emit((_line+2)%(BusLines.LINES.size()+1)-1))
	sync_service(_line)
	column.add_child(_service_button)
	_time_button = _button("Time: Runs by itself",Vector2(290,52))
	_time_button.pressed.connect(func():
		_time_choice = _time_choice+1 if _time_choice < 3 else -1
		time_requested.emit(_time_choice,_season)
		_label_time())
	column.add_child(_time_button)
	_season_button = _button("Season: Summer",Vector2(290,52))
	_season_button.pressed.connect(func():
		_season = 1-_season
		time_requested.emit(_time_choice,_season)
		_label_time())
	column.add_child(_season_button)
	var minimal := _button("HUD: Compact",Vector2(290,52))
	minimal.pressed.connect(func():
		_minimal = not _minimal
		minimal.text = "HUD: Hidden" if _minimal else "HUD: Compact"
		_refresh_hud_visibility())
	column.add_child(minimal)
	var credit := _label("Map: OpenStreetMap contributors\nElevation: Mapzen / AWS Terrain Tiles",14)
	column.add_child(credit)
	var credits_button := _button("Model credits",Vector2(290,48))
	column.add_child(credits_button)
	var credits := AcceptDialog.new()
	credits.title = "Third-party 3D model credits"
	var document := RichTextLabel.new()
	document.custom_minimum_size = Vector2(796,420)
	document.text = FileAccess.get_file_as_string("res://assets/ATTRIBUTION.txt")
	document.scroll_active = true
	document.selection_enabled = true
	credits.add_child(document)
	add_child(credits)
	credits_button.pressed.connect(func(): credits.popup_centered(Vector2i(860,520)))
	_settings.hide()

func _label_time() -> void:
	_time_button.text = "Time: "+("Runs by itself" if _time_choice < 0 else "Always "+DayCycle.NAMES[_time_choice].to_lower())
	_season_button.text = "Season: "+("Winter" if _season == 1 else "Summer")

func sync_weather(mode: int) -> void:
	_weather = mode
	_weather_button.text = "Weather: "+["Changes","Clear","Rain"][mode+1]

func sync_service(line: int) -> void:
	_line = line
	_service_button.text = "Bus: charter (any route)" if line < 0 else "Bus: "+BusLines.LINES[line]["name"]

func show_lights(on: bool) -> void:
	light_button.texture_normal = _icon("lights_on" if on else "lights")
	light_button.texture_pressed = _icon("lights_on_pressed" if on else "lights_pressed")

func show_indicator(side: int) -> void:
	# Amber arrows either side of the speed, in time with the lamps outside. -1 left, 1 right, 0 dark.
	if _arrows.is_empty():
		for hand in [-1,1]:
			var arrow := Polygon2D.new()
			arrow.polygon = PackedVector2Array([Vector2(-15,0),Vector2(3,-14),Vector2(3,-6),Vector2(15,-6),Vector2(15,6),Vector2(3,6),Vector2(3,14)])
			arrow.scale.x = -float(hand)
			arrow.color = Color("#ffb52e")
			_instrument.get_parent().add_child(arrow)
			_arrows.append(arrow)
	for i in 2:
		signal_buttons[i].texture_normal = _icon(("signal_left" if i == 0 else "signal_right")+("_on" if side == (-1 if i == 0 else 1) else ""))
		_arrows[i].visible = side == (-1 if i == 0 else 1) and _instrument.is_visible_in_tree()
		_arrows[i].position = _instrument.position+Vector2(-26.0 if i == 0 else _instrument.size.x+26.0,32.0)

func show_clock(text: String) -> void:
	_clock.text = text

func sync_time(part: int, season: int) -> void:
	_time_choice = part
	_season = season
	_label_time()

func _inspect_vehicle(id: String) -> void:
	_inspect = id
	if not _active:
		_selected = id
		vehicle_requested.emit(id)
	_refresh_inventory()

func _refresh_inventory() -> void:
	if _garage_label == null:
		return
	var profile := VehicleCatalog.get_vehicle(_inspect)
	_garage_label.text = "%s\nTk %d / day  •  Tk %d / job" % [profile["label"],profile["rent"],profile["fare"]]
	for i in _vehicle_rows.size():
		_vehicle_rows[i].set_pressed_no_signal(VehicleCatalog.VEHICLES[i]["id"] == _inspect)
	_rent_button.text = "Current rental: "+String(VehicleCatalog.get_vehicle(_selected)["label"]) if _active else "Rent selected vehicle"
	_rent_button.disabled = _active
	return_button.visible = _active
	_early_button.visible = _active
	_explore_button.visible = not _active

func open_inventory(open: bool) -> void:
	if _preview:
		return
	if open:
		_overview_open = false
		_overview.hide()
		_settings.hide()
		_inspect = _selected
		_refresh_inventory()
	_garage.visible = open
	_modal_state()

func _open_settings(open: bool) -> void:
	if open:
		_overview_open = false
		_overview.hide()
		_garage.hide()
	_settings.visible = open
	_modal_state()

func _modal_state() -> void:
	var open: bool = _garage.visible or _settings.visible or _overview_open
	for control in controls:
		control.visible = not open
	_horn.visible = not open
	light_button.visible = not open
	for control in signal_buttons:
		control.visible = not open
	for action in DRIVE_ACTIONS:
		# Clear driving actions on both open and close.
		Input.action_release(action)
	Input.action_release("horn")
	for action: StringName in [&"lights",&"indicate_left",&"indicate_right"]:
		Input.action_release(action)
	action_button.visible = false
	garage_button.visible = false
	rider_button.visible = false
	station_button.visible = false
	_refresh_hud_visibility()
	modal_changed.emit(open)

func _refresh_hud_visibility() -> void:
	var clear: bool = not _minimal and not _garage.visible and not _settings.visible and not _overview_open
	_instrument.visible = clear
	_minimap.visible = clear
	_route.visible = clear and not _preview

func set_city(dispatch: Dispatcher) -> void:
	_overview.name_map(dispatch.areas,dispatch.places)
	_minimap.places = _overview.labels
	_overview.stations = dispatch.stations
	_minimap.stations = dispatch.stations

func set_destination_name(text: String) -> void:
	_overview.target_name = text

func update_minimap(stream: WorldStream, player: DriverVehicle, destination: Vector3, has_target: bool, delta: float, path := PackedVector2Array(), others := PackedVector2Array()) -> void:
	_minimap.others = others
	_minimap.update_map(stream,player,destination,has_target,delta,path)
	_overview.update_map(stream,player,destination,path,has_target)

func _map_pressed() -> void:
	if _preview or not _active:
		_explore()
		return
	_overview_open = not _overview_open
	_garage.hide()
	_settings.hide()
	_overview.visible = _overview_open
	if _overview_open:
		_overview.zoom = 1.0
	_modal_state()

func _explore() -> void:
	if _preview:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	elif not _active:
		get_tree().change_scene_to_file("res://scenes/map_preview.tscn")

func _layout_controls() -> void:
	var size := get_viewport().get_visible_rect().size
	_instrument.position = Vector2((size.x-230)/2,size.y-142)
	_minimap.position = Vector2(16,16)
	_overview.position = Vector2(18,90)
	_overview.size = Vector2(size.x-36,size.y-115)
	_route.position = Vector2((size.x-338)/2,16)
	_message.position = Vector2(0,100)
	_message.size = Vector2(size.x,36)
	attribution_label.position = Vector2(0,size.y-22)
	attribution_label.size = Vector2(size.x,20)
	for i in 4:
		var node: Button = [camera_button,map_button,settings_button,inventory_button][i]
		node.position = Vector2(size.x-16-(4-i)*70,16)
	region_picker.position = Vector2(size.x/2-120,16)
	action_button.position = Vector2((size.x-260)/2,size.y-218)
	garage_button.position = Vector2(size.x-16-garage_button.size.x,90)
	rider_button.position = Vector2(16,210)
	station_button.position = Vector2(16,270)
	var positions: Array[Vector2] = [Vector2(24,size.y-138),Vector2(144,size.y-138),
		Vector2(size.x-248,size.y-138),Vector2(size.x-124,size.y-138),Vector2(size.x-124,size.y-258)]
	# Brake/reverse/accelerator are separated, with the accelerator higher on the right.
	for i in controls.size():
		controls[i].position = positions[i]
	_horn.position = Vector2(size.x-248,size.y-248)
	_horn.scale = Vector2(0.82,0.82)
	light_button.position = Vector2(size.x-248,size.y-346)
	light_button.scale = Vector2(0.82,0.82)
	for i in 2:
		# Above the steering arrow of the same side, under the same thumb.
		signal_buttons[i].position = Vector2(34+i*120,size.y-240)
		signal_buttons[i].scale = Vector2(0.82,0.82)
	_garage.position = Vector2(18,92)
	_settings.position = Vector2(size.x-335,92)

func update_stats(speed: float, _distance: float, shift: ShiftLedger, task: String, action_label: String, enabled: bool, message: String, target_m: float, _region_label: String, heading: String, _attribution: String, onboard: bool, returning: bool, target_angle: float = 0.0) -> void:
	info.text = "%02d   km/h   %s" % [roundi(absf(speed)*3.6),"R" if speed < -0.1 else "D"]
	if info.get_theme_font_size("font_size") != 30:
		info.add_theme_font_size_override("font_size",30)
	_wallet.text = "Tk %d   ·   %d%% charge" % [shift.wallet_bdt+shift.fares_bdt,roundi(shift.remaining_charge()*100.0)]
	_charge.value = shift.remaining_charge()*100.0
	_route_text.text = "%s\n%s  ·  %s" % [task,("%.1f km" % (target_m/1000.0)) if target_m>=1000 else ("%d m" % roundi(target_m)),heading] if shift.active else "Choose a vehicle"
	_nav_icon.pivot_offset = Vector2(22,22)
	_nav_icon.rotation = target_angle
	if _active != shift.active or _returning != returning:
		_active = shift.active
		_returning = returning
		_refresh_inventory()
	return_button.disabled = false
	return_button.text = "Keep working" if returning else ("Garage after this trip" if onboard else "Drive to garage")
	garage_button.text = return_button.text
	var free_view: bool = shift.active and not _minimal and not _garage.visible and not _settings.visible and not _overview_open
	rider_button.visible = free_view and riders_waiting > 1 and not onboard and not returning and not station_wanted and not _bargain.visible
	rider_button.text = "Other rider (%d)" % riders_waiting
	station_button.visible = free_view and not charging and not _bargain.visible and (low_charge or station_wanted or not _overview.stations.is_empty())
	station_button.text = "Cancel route" if station_wanted else "Charge / Repair"
	garage_button.position.x = get_viewport().get_visible_rect().size.x-16-garage_button.size.x
	garage_button.visible = shift.active and not returning and shift.can_settle() and not _minimal and not _garage.visible and not _settings.visible and not _overview_open
	_early_button.disabled = not shift.active
	map_button.disabled = false
	action_button.text = action_label
	action_button.icon = _icon("person" if "BOARD" in action_label or "PICK" in action_label else "pin")
	action_button.disabled = not enabled
	action_button.visible = enabled and not _garage.visible and not _settings.visible and not _overview_open
	if message != _last_message:
		_last_message = message
		_message.text = message
		_message_time = 4.0
		_message.show()

func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0:
			_message.hide()

func update_preview(speed: float, _distance: float, source: String, _attribution: String, _count: int) -> void:
	info.text = "%02d  km/h\n%s" % [roundi(absf(speed)*3.6),source]
	if info.get_theme_font_size("font_size") != 19:
		info.add_theme_font_size_override("font_size",19)
	_route.hide()
	action_button.hide()

func _toggle_graphics() -> void:
	_low_graphics = not _low_graphics
	graphics_button.text = "Graphics: Low" if _low_graphics else "Graphics: Balanced"
	low_graphics_requested.emit(_low_graphics)

func enable_map_preview() -> void:
	_preview = true
	_refresh_hud_visibility()
	inventory_button.hide()
	map_button.tooltip_text = "Return to rental"
	region_picker.show()
