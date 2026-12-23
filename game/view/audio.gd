extends Node
## Sound effects with voice limits, and music that crossfades between phases.
## Volume is set per player: the web build plays baked samples without bus effects.

const Assets := preload("res://view/assets.gd")

const VOICES := 16
const MAX_SAME := 3
const GAP := 0.05  # seconds between two starts of the same sound
const FADE := 0.8
const MUSIC := ["music_calm", "music_fight", "music_boss"]
const LOUD := {
	"cast": -11.0, "blend": -12.0, "explode": -8.0, "foe_die": -9.0, "foe_block": -13.0, "hover": -16.0, "dash": -8.0,
	"hurt": -4.0, "down": -2.0, "revive": -3.0}

var master := 0.8
var music := 0.6
var _voices: Array[AudioStreamPlayer] = []
var _names: Array[String] = []
var _streams := {}
var _last := {}
var _tracks := {}
var _levels := {}
var _current := ""


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		_names.append("")
	for id: String in MUSIC:
		var s := Assets.load_or_null("res://assets/audio/%s.ogg" % id) as AudioStreamOggVorbis
		if s:
			s.loop = true
			var p := AudioStreamPlayer.new()
			p.stream = s
			add_child(p)
			_tracks[id] = p
			_levels[id] = 0.0


func sound(id: String, pitch := 1.0) -> void:
	if master <= 0.001:
		return
	if not _streams.has(id):
		_streams[id] = Assets.load_or_null("res://assets/audio/%s.wav" % id)
	var stream := _streams[id] as AudioStream
	var now := Time.get_ticks_msec() / 1000.0
	if not stream or now - _last.get(id, -1.0) < GAP:
		return
	var free := -1
	var same := 0
	for i in VOICES:
		if not _voices[i].playing:
			free = i
		elif _names[i] == id:
			same += 1
	if free < 0 or same >= MAX_SAME:
		return
	_last[id] = now
	_names[free] = id
	var p := _voices[free]
	p.stream = stream
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	# Crowded moments get quieter instead of louder.
	p.volume_db = LOUD.get(id, LOUD.get(id.get_slice("_", 0), -6.0)) + linear_to_db(master) - 2.5 * same
	p.play()


func play_music(id: String) -> void:
	_current = id


## All tracks share tempo, length and chords, so a new one joins where the old one is.
func _position() -> float:
	for id: String in _tracks:
		if _tracks[id].playing:
			return _tracks[id].get_playback_position()
	return 0.0


func _process(delta: float) -> void:
	for id: String in _tracks:
		var p: AudioStreamPlayer = _tracks[id]
		var level: float = move_toward(_levels[id], 1.0 if id == _current else 0.0, delta / FADE)
		_levels[id] = level
		var volume := level * music * master
		if volume > 0.001:
			p.volume_db = linear_to_db(volume) - 6.0
			if not p.playing:
				p.play(_position())
		elif level <= 0.0:
			p.stop()
		else:
			p.volume_db = -80.0  # muted, but still in step with the other tracks
