class_name AudioManager
extends Node

## Carrega efeitos sonoros Mad Max 44.1kHz (assets/audio/*.wav) com pool de 10 players.

const POOL_SIZE: int = 10

const SOUND_FILES: Dictionary = {
	"buy": "res://assets/audio/buy_coin.wav",
	"sell": "res://assets/audio/sell_coin.wav",
	"reroll": "res://assets/audio/reroll.wav",
	"place": "res://assets/audio/hit_metal.wav",
	"star_up": "res://assets/audio/star_up.wav",
	"combat_start": "res://assets/audio/v8_launch.wav",
	"hit": "res://assets/audio/hit_metal.wav",
	"ability": "res://assets/audio/flamethrower.wav",
	"harpoon": "res://assets/audio/harpoon.wav",
	"flamethrower": "res://assets/audio/flamethrower.wav",
	"emp": "res://assets/audio/emp_zap.wav",
	"rocket": "res://assets/audio/rocket_launch.wav",
	"explosion": "res://assets/audio/explosion.wav",
	"win": "res://assets/audio/victory_horn.wav",
	"lose": "res://assets/audio/defeat_horn.wav",
}

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _streams: Dictionary = {}


func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -5.0
		add_child(p)
		_players.append(p)

	for k in SOUND_FILES.keys():
		var res = load(SOUND_FILES[k])
		if res is AudioStream:
			_streams[k] = res


func play(kind: String) -> void:
	if muted or not _streams.has(kind):
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	p.stream = _streams[kind]
	p.pitch_scale = randf_range(0.94, 1.06) if kind in ["hit", "explosion", "rocket", "harpoon"] else 1.0
	p.play()
