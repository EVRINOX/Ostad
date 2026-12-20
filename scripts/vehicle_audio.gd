class_name VehicleAudio
extends Node

var _engine: AudioStreamPlayer
var _road: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _effect: AudioStreamPlayer
var _electric: bool = false
var _muted: bool = false
const EFFECTS = {
	"horn":preload("res://assets/audio/horn.wav"),
	"board":preload("res://assets/audio/board.wav"),
	"fare":preload("res://assets/audio/fare.wav"),
	"brake":preload("res://assets/audio/brake.wav")
}

func _ready() -> void:
	_engine = _loop(preload("res://assets/audio/engine.wav"),-24.0)
	_road = _loop(preload("res://assets/audio/road.wav"),-50.0)
	_ambient = _loop(preload("res://assets/audio/ambience.wav"),-23.0)
	_effect = AudioStreamPlayer.new()
	_effect.volume_db = -7.0
	add_child(_effect)

func _loop(source: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var stream: AudioStreamWAV = source.duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
	var audio := AudioStreamPlayer.new()
	audio.stream = stream
	audio.volume_db = db
	add_child(audio)
	if DisplayServer.get_name() != "headless":
		audio.play()
	return audio

func update_speed(speed: float, throttle: bool, electric: bool, enabled: bool) -> void:
	if _engine == null:
		return
	if electric != _electric:
		_electric = electric
		var source: AudioStreamWAV = preload("res://assets/audio/electric.wav") if electric else preload("res://assets/audio/engine.wav")
		var stream: AudioStreamWAV = source.duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
		_engine.stream = stream
		if DisplayServer.get_name() != "headless":
			_engine.play()
	var load: float = clampf(absf(speed)/22.0,0,1)
	_engine.pitch_scale = lerpf(_engine.pitch_scale,0.8+load*1.15+(0.25 if throttle else 0),0.12)
	_engine.volume_db = -70.0 if _muted or not enabled else -22.0+load*10.0+(3.0 if throttle else 0.0)
	_road.volume_db = -70.0 if _muted else lerpf(-60.0,-20.0,load)
	_ambient.volume_db = -70.0 if _muted else -23.0

func effect(id: String) -> void:
	if DisplayServer.get_name() != "headless" and not _muted and EFFECTS.has(id) and _effect != null:
		_effect.stream = EFFECTS[id]
		_effect.play()

func set_muted(enabled: bool) -> void:
	_muted = enabled
	if enabled:
		_effect.stop()


func _exit_tree() -> void:
	for audio in [_engine,_road,_ambient,_effect]:
		if is_instance_valid(audio):
			audio.stop()
			audio.stream = null
