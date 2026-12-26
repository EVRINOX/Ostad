extends Node3D

@onready var stream: WorldStream = $Stream
@onready var player: DriverVehicle = $Vehicle
@onready var hud: CanvasLayer = $HUD
var ground: MeshInstance3D
var traffic: TrafficAI
var _ready_region: bool = false
var _last_cell := Vector2i(2147483647,2147483647)

func _ready() -> void:
	hud.low_graphics_requested.connect(_apply_graphics_profile)
	hud.enable_map_preview()
	hud.region_requested.connect(_open_region)
	hud.modal_changed.connect(func(open: bool): player.input_locked = open)
	hud.camera_requested.connect(player.toggle_camera)
	hud.mute_requested.connect(player.audio.set_muted)
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if not args.is_empty() else "res://world/regions/dhaka_city"
	_open_region(folder)

func _open_region(folder: String) -> void:
	if not stream.open_region(folder):
		player.power_available = false
		hud.update_preview(0.0,0.0,"No region loaded","Run the OSM importer first.",0)
		return
	if ground != null:
		ground.queue_free()
		ground = null
	_last_cell = Vector2i(2147483647,2147483647)
	player.reset_drive()
	player.distance_m = 0.0
	player.power_available = true
	player.position = Vector3(stream.spawn_xz.x,0.87,stream.spawn_xz.y)
	player.rotation.y = stream.spawn_yaw
	if not stream.terrain.available():
		ground = Geometry.box(self, Vector3.ZERO,Vector3(stream.chunk_size*3.0,0.3,stream.chunk_size*3.0),Geometry.textured_material(preload("res://assets/textures/ground.png"),0.95,60.0))
	_ready_region = true
	_update_tiles()
	player.ground_height = func(xz: Vector2): return stream.surface_near(xz,player.position.y-DriverVehicle.ROOT_HEIGHT)
	player.drive_allowed = stream.can_drive_at
	if traffic == null:
		traffic = TrafficAI.new()
		add_child(traffic)
		stream.tiles_changed.connect(traffic.rebuild)
	traffic.configure(stream,player)
	player.position.y = DriverVehicle.ROOT_HEIGHT + stream.surface_height(stream.spawn_xz)

func _process(delta: float) -> void:
	if _ready_region:
		_update_tiles()
		hud.update_preview(player.speed_mps,player.distance_m,stream.region_name,stream.attribution,stream.loaded_count())
		hud.update_minimap(stream,player,Vector3.ZERO,false,delta)

func _update_tiles() -> void:
	stream.keep_in_region(player)
	var region_pos := Vector2(player.position.x,player.position.z)
	var cell := Vector2i(floori(region_pos.x/stream.chunk_size),floori(region_pos.y/stream.chunk_size))
	if cell == _last_cell:
		stream.refresh_scenery(region_pos)
	if cell != _last_cell:
		_last_cell = cell
		stream.update_center(region_pos,true)
		if traffic != null:
			traffic.rebuild()
		if ground != null:
			ground.position = Vector3((cell.x+0.5)*stream.chunk_size,-0.15,(cell.y+0.5)*stream.chunk_size)

func _apply_graphics_profile(low: bool) -> void:
	get_viewport().scaling_3d_scale = 0.75 if low else 1.0
	$Sun.shadow_enabled = not low
	if traffic != null:
		traffic.set_low_graphics(low)
	player.get_node("SpringArm3D/Camera3D").far = 240.0 if low else 350.0
