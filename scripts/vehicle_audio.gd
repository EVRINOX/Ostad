class_name VehicleAudio
extends Node

const ENGINES := {
	"cng": preload("res://assets/audio/cng_engine.ogg"),
	"bus": preload("res://assets/audio/bus_engine.ogg"),
	"dump_truck": preload("res://assets/audio/diesel_engine.ogg")
}
const DIESEL := preload("res://assets/audio/diesel_engine.ogg")
const IMPACT := preload("res://assets/audio/impact.ogg")
# Recorded horns without a silent start; the loop inside the note holds it while the button is down.
const HORNS := {"horn_small":preload("res://assets/audio/horn_small.wav"),"horn_large":preload("res://assets/audio/horn_large.wav")}
const HORN_LOOPS := {"horn_small":[7052,22725],"horn_large":[9610,51537]}
# Which recording each vehicle has, and its pitch.
const HORN_OF := {"cng":["horn_small",1.12],"bus":["horn_large",0.80],"dump_truck":["horn_large",0.66]}
var honking: bool = false
var _horn: AudioStreamPlayer
var _horn_fade: Tween
var _engine: AudioStreamPlayer
var _road: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _effect: AudioStreamPlayer
var _vehicle_id := ""
var _muted: bool = false

func _ready() -> void:
	AudioMix.setup()
	_engine = _loop(ENGINES["cng"],-55.0)
	_road = _loop(preload("res://assets/audio/road_recording.ogg"),-65.0)
	_ambient = _loop(preload("res://assets/audio/street_traffic.ogg"),-20.0)
	_effect = AudioStreamPlayer.new()
	_effect.volume_db = -6.0
	_effect.bus = "Vehicle"
	add_child(_effect)
	_horn = AudioStreamPlayer.new()
	add_child(_horn)

func _stream(source: AudioStreamOggVorbis) -> AudioStreamOggVorbis:
	var stream: AudioStreamOggVorbis = source.duplicate()
	stream.loop = true
	return stream

func _loop(source: AudioStreamOggVorbis, db: float) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.stream = _stream(source)
	audio.volume_db = db
	audio.bus = "Vehicle"
	add_child(audio)
	if DisplayServer.get_name() != "headless":
		audio.play()
	return audio

func update_speed(speed: float, throttle: bool, id: String, enabled: bool) -> void:
	if _engine == null:
		return
	if id != _vehicle_id:
		_vehicle_id = id
		_engine.stream = _stream(ENGINES.get(id,DIESEL))
		if DisplayServer.get_name() != "headless":
			_engine.play()
	var load: float = clampf(absf(speed)/22.0,0,1)
	_engine.pitch_scale = lerpf(_engine.pitch_scale,0.88+load*0.72+(0.16 if throttle else 0.0),0.12)
	_engine.volume_db = -80.0 if _muted or not enabled or id in ["electric_sedan","rickshaw"] else -13.0+load*5.0+(2.0 if throttle else 0.0)
	_road.volume_db = -80.0 if _muted else lerpf(-70.0,-24.0,load)
	_ambient.volume_db = -80.0 if _muted else -19.0

func effect(id: String) -> void:
	# Recorded sounds only. Avoid synthetic beeps masquerading as real-world sounds.
	if id == "horn":
		sound_horn(true)

func sound_horn(on: bool) -> void:
	# Starts with the press itself and stops with the release.
	if on == honking:
		return
	honking = on
	if _horn == null or DisplayServer.get_name() == "headless":
		return
	if _horn_fade != null:
		_horn_fade.kill()
	if on and not _muted:
		var voice: Array = HORN_OF.get(_vehicle_id,HORN_OF["cng"])
		var note: AudioStreamWAV = HORNS[voice[0]]
		note.loop_mode = AudioStreamWAV.LOOP_FORWARD
		note.loop_begin = HORN_LOOPS[voice[0]][0]
		note.loop_end = HORN_LOOPS[voice[0]][1]
		_horn.stream = note
		_horn.pitch_scale = voice[1]
		_horn.volume_db = -5.0
		_horn.play()
	elif _horn.playing:
		# A tap still gives a proper short beep.
		_horn_fade = create_tween()
		_horn_fade.tween_interval(maxf(0.0,0.14-_horn.get_playback_position()))
		_horn_fade.tween_property(_horn,"volume_db",-50.0,0.09)
		_horn_fade.tween_callback(_horn.stop)

func play_impact(severity: float) -> void:
	if DisplayServer.get_name() == "headless" or _muted or _effect == null:
		return
	_effect.stream=IMPACT
	_effect.volume_db=lerpf(-17.0,-3.0,clampf(severity/12.0,0,1))
	_effect.pitch_scale=lerpf(1.1,.86,clampf(severity/12.0,0,1))
	_effect.play()

func set_muted(enabled: bool) -> void:
	_muted = enabled
	if enabled:
		_effect.stop()
		_horn.stop()
		for audio in [_engine,_road,_ambient]:
			audio.volume_db = -80.0

func _exit_tree() -> void:
	for audio in [_engine,_road,_ambient,_effect,_horn]:
		if is_instance_valid(audio):
			audio.stop()
			audio.stream = null
