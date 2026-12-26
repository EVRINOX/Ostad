class_name StreetCalls
extends Node3D

# People calling out for a ride: "এই অটো!", "এই রিকশা!". Placed in the street, so they pass by the ear.
# The clips are synthetic speech (see tools/build_calls.py and the credits).
const FOLDER := "res://assets/audio/calls/"
const WORDS := {
	"cng":["auto_m1","auto_m4","auto_m3","auto_m5","cng_m1","auto_m6","going_m1","auto_m7","cng_m2","going_m2"],
	"rickshaw":["rickshaw_m1","rickshaw_m2","rickshaw_m3","rickshaw_m4","going_m1"],
	"cng_f":["auto_f1","auto_f2"],"rickshaw_f":["rickshaw_f1","rickshaw_f2"]}
const LINES := {"auto":"এই অটো!","cng":"এই সিএনজি!","going":"এই মামা, যাবেন?","rickshaw":"এই রিকশা!"}
const GAP: float = 1.6
var muted: bool = false
var heard: int = 0
var _voices: Array[AudioStreamPlayer3D] = []
var _next: int = 0
var _quiet: float = 0.0

func _ready() -> void:
	AudioMix.setup()
	for i in 3:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 7.0
		voice.max_distance = 70.0
		voice.max_db = 6.0
		voice.volume_db = 6.0
		voice.bus = "Voice"
		voice.attenuation_filter_cutoff_hz = 7000.0
		add_child(voice)
		_voices.append(voice)

func _process(delta: float) -> void:
	_quiet = maxf(0.0,_quiet-delta)
	AudioMix.duck(_voices.any(func(v: AudioStreamPlayer3D): return v.playing),delta)

func shout(at: Vector3, kind: String, model: int, take: int) -> String:
	# Returns the words, or nothing when the street is already loud enough.
	if _quiet > 0.0:
		return ""
	# Figure 2 of the pedestrian set is a woman.
	var pool: Array = WORDS[kind+"_f" if posmod(model,PassengerVisual.MODELS.size()) == 2 else kind]
	# Everyone keeps to a couple of phrases of their own.
	var clip: String = pool[posmod(model*3+take,pool.size())]
	_quiet = GAP
	heard += 1
	if not muted and DisplayServer.get_name() != "headless":
		var voice := _voices[_next]
		_next = (_next+1)%_voices.size()
		voice.stream = load(FOLDER+clip+".ogg")
		voice.position = at+Vector3.UP*1.55
		voice.pitch_scale = 0.96+0.02*float(posmod(model+take,5))
		voice.play()
	return LINES[clip.get_slice("_",0)]
