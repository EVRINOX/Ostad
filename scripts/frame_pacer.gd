class_name FramePacer
extends Node

# Keeps the game moving on phones of very different strength. Every two seconds it looks at the real
# frame time and gives up, or takes back, a little picture quality. Only phones do this by themselves.
# Render scale, window depth on facades, sun shadows.
const STEPS: Array = [[1.0,1.0,true],[0.85,1.0,true],[0.75,0.0,true],[0.67,0.0,false],[0.55,0.0,false]]
const LOW_START: int = 2
const WINDOW: float = 2.0
# Slower than about 42 pictures a second gives a step up; close to 60 for a while earns it back.
const SLOW: float = 0.024
const QUICK: float = 0.0178
var sun: DirectionalLight3D
var automatic: bool = OS.has_feature("mobile")
var step: int = 0
var _low: bool = false
var _time: float = 0.0
var _slow_frames := 0
var _frames: int = 0
var _good: float = 0.0
# After a step back up fails, wait longer before trying again.
var _patience: float = 12.0
var _climbed: bool = false

func begin(low: bool) -> void:
	_low = low
	_time = -1.0
	_frames = 0
	_slow_frames = 0
	_good = 0.0
	_patience = 12.0
	_climbed = false
	_use(LOW_START if low else 0)

func _use(which: int) -> void:
	step = which
	var look: Array = STEPS[step]
	get_viewport().scaling_3d_scale = look[0]
	RenderingServer.global_shader_parameter_set("detail",look[1])
	if sun != null:
		sun.shadow_enabled = look[2] and not _low

func _process(delta: float) -> void:
	if not automatic or get_tree().paused:
		return
	# A single long frame, such as the app coming back to the front, says nothing about speed.
	_time += minf(delta,0.25)
	if _time <= 0.0:
		return
	_frames += 1
	if delta > SLOW:
		_slow_frames += 1
	if _time >= WINDOW:
		# A few CPU stalls while loading a block cannot justify lowering resolution.
		var mean := _time/_frames
		judge(SLOW if mean > SLOW and _slow_frames*4 < _frames else mean)
		_slow_frames = 0
		_time = 0.0
		_frames = 0

func judge(frame: float) -> void:
	if frame > SLOW:
		_good = 0.0
		if _climbed:
			_patience = minf(_patience*3.0,240.0)
			_climbed = false
		if step < STEPS.size()-1:
			_use(step+(2 if frame > SLOW*1.6 and step < STEPS.size()-2 else 1))
	elif frame < QUICK:
		_good += WINDOW
		if _good >= _patience and step > (LOW_START if _low else 0):
			_good = 0.0
			_climbed = true
			_use(step-1)
	else:
		_good = 0.0
