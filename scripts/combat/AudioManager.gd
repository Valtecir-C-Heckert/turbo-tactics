class_name AudioManager
extends Node

## Gerenciador de áudio com gravações reais CC0 (Kenney Impact + Sci-Fi Foley)
## com variações aleatórias por evento e corte suave para sons de motor/propulsor.

const POOL_SIZE: int = 12

const SOUND_BANKS: Dictionary = {
	"buy": ["res://assets/audio/buy_0.ogg"],
	"sell": ["res://assets/audio/sell_0.ogg"],
	"reroll": ["res://assets/audio/reroll_0.ogg"],
	"place": ["res://assets/audio/hit_2.ogg"],
	"star_up": ["res://assets/audio/star_up_0.ogg"],
	"combat_start": ["res://assets/audio/v8_launch_0.ogg"],
	"hit": ["res://assets/audio/hit_0.ogg", "res://assets/audio/hit_1.ogg", "res://assets/audio/hit_2.ogg"],
	"ability": ["res://assets/audio/ability_0.ogg"],
	"harpoon": ["res://assets/audio/harpoon_0.ogg", "res://assets/audio/harpoon_1.ogg"],
	"flamethrower": ["res://assets/audio/flamethrower_0.ogg"],
	"emp": ["res://assets/audio/emp_0.ogg"],
	"rocket": ["res://assets/audio/rocket_0.ogg"],
	"explosion": ["res://assets/audio/explosion_0.ogg", "res://assets/audio/explosion_1.ogg", "res://assets/audio/explosion_2.ogg"],
	"win": ["res://assets/audio/win_0.ogg"],
	"lose": ["res://assets/audio/lose_0.ogg"],
}

# Limite de duração para gravações longas de motor/thruster
const MAX_DURATION: Dictionary = {
	"combat_start": 0.95,
	"flamethrower": 0.70,
	"rocket": 0.55,
}

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _timers: Array[float] = []
var _next_player: int = 0
var _banks: Dictionary = {}


func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -5.0
		add_child(p)
		_players.append(p)
		_timers.append(-1.0)

	for k in SOUND_BANKS.keys():
		var loaded: Array = []
		for path in SOUND_BANKS[k]:
			var res = load(path)
			if res is AudioStream:
				loaded.append(res)
		if not loaded.is_empty():
			_banks[k] = loaded


func _process(delta: float) -> void:
	for i in range(POOL_SIZE):
		if _timers[i] > 0.0:
			_timers[i] -= delta
			if _timers[i] <= 0.0:
				_players[i].stop()
				_timers[i] = -1.0


func play(kind: String) -> void:
	if muted or not _banks.has(kind):
		return
	var arr: Array = _banks[kind]
	var stream: AudioStream = arr[randi() % arr.size()]
	var idx: int = _next_player
	_next_player = (_next_player + 1) % POOL_SIZE
	var p: AudioStreamPlayer = _players[idx]
	p.stream = stream
	p.pitch_scale = randf_range(0.92, 1.08) if kind in ["hit", "explosion", "harpoon", "rocket", "flamethrower"] else 1.0
	p.play()
	_timers[idx] = MAX_DURATION.get(kind, -1.0)
