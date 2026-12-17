class_name GameEngine
extends RefCounted

signal state_changed
signal status_message(text: String, color: Color)
signal sfx_event(kind: String)
signal camera_shake_requested(intensity: float)
signal crowd_cheer(intensity: float)

var blueprints: Dictionary = {}
var traits: Dictionary = {}

var round_num: int = 1
var player_hp: int = 100
var max_player_hp: int = 100
var gold: int = 10
var level: int = 3
var xp: int = 0
var win_streak: int = 0
var lose_streak: int = 0

var shop: Array = [null, null, null, null, null]
var shop_locked: bool = false
var phase: String = "prep" # "prep", "combat", "round_end", "victory", "defeat"
var phase_timer: float = 0.0
var combat_time: float = 0.0
var combat_speed: int = 1

var bench: Array = []
var player_board: Array = []
var enemy_board: Array = []
var combat_units: Array = []

var projectiles: Array = []
var hazards: Array = []
var particles: Array = []
var shockwaves: Array = []
var hook_lines: Array = []
var tire_tracks: Array = []
var scorch_marks: Array = []
var floating_texts: Array = []

var selected_uid: String = ""
var _uid_counter: int = 1
var _arena_ref: Variant = null


func _init() -> void:
	blueprints = GameData.get_car_blueprints()
	traits = GameData.get_traits()
	reset()


func reset() -> void:
	round_num = 1
	player_hp = 100
	gold = 10
	level = 3
	xp = 0
	win_streak = 0
	lose_streak = 0
	shop_locked = false
	phase = "prep"
	combat_time = 0.0
	combat_speed = 1
	selected_uid = ""

	bench.clear()
	for i in range(GameData.BENCH_SIZE):
		bench.append(null)

	player_board.clear()
	enemy_board.clear()
	combat_units.clear()
	_clear_vfx()

	# Carro inicial já posicionado no grid hexagonal do jogador
	var starter := _create_unit("opala_ss", "player", 1, 3, 4, -1)
	player_board.append(starter)

	_roll_shop_internal()
	_spawn_enemy_wave(1)

	if _arena_ref != null:
		sync_positions_from_arena(_arena_ref)
	status_message.emit("Volta 1 — Monte seu time no grid hexagonal e clique em LARGADA", Color("#38bdf8"))
	state_changed.emit()


func sync_positions_from_arena(arena: Variant) -> void:
	_arena_ref = arena
	if phase != "prep":
		return
	for u in player_board:
		u["pos"] = arena.cell_to_world(u["col"], u["row"])
		u["angle"] = -PI * 0.5
		_reset_unit_to_base(u)
	for u in enemy_board:
		u["pos"] = arena.cell_to_world(u["col"], u["row"])
		u["angle"] = PI * 0.5
		_reset_unit_to_base(u)


func _next_uid(prefix: String) -> String:
	var id := "%s_%d" % [prefix, _uid_counter]
	_uid_counter += 1
	return id


func _create_unit(bp_id: String, owner: String, star: int, col: int, row: int, bench_idx: int) -> Dictionary:
	var u: Dictionary = {
		"uid": _next_uid("p" if owner == "player" else "e"),
		"blueprint_id": bp_id,
		"owner": owner,
		"star": star,
		"col": col,
		"row": row,
		"bench_idx": bench_idx,
		"pos": Vector2.ZERO,
		"angle": -PI * 0.5 if owner == "player" else PI * 0.5,
		"alive": true,
		"hp": 100.0,
		"max_hp": 100.0,
		"shield": 0.0,
		"mana": 0.0,
		"max_mana": 60.0,
		"atk": 40.0,
		"atk_speed": 0.8,
		"armor": 20.0,
		"range": 1,
		"move_speed": 110.0,
		"ability_power": 1.0,
		"dodge_chance": 0.0,
		"gunner_bonus": 0.0,
		"mana_regen": 0.0,
		"atk_cd": 0.25,
		"track_cd": 0.0,
		"stun_timer": 0.0,
		"boost_timer": 0.0,
		"boost_as": 0.0,
		"boost_ms": 0.0,
		"slow_timer": 0.0,
		"hit_flash": 0.0,
		"attack_anim": 0.0,
		"cast_anim": 0.0,
		"wheelie_anim": 0.0,
		"spin_anim": 0.0,
		"death_anim": 0.0,
		"pull_timer": 0.0,
		"pull_start": Vector2.ZERO,
		"pull_target": Vector2.ZERO,
		"jump_height": 0.0,
		"jump_timer": 0.0,
		"jump_start": Vector2.ZERO,
		"jump_target": Vector2.ZERO,
		"jump_damage": 0.0,
		"damage_dealt": 0.0,
		"rally_tier": -1,
		"drift_tier": -1,
		"classic_tier": -1,
		"proto_tier": -1,
		"tank_tier": -1,
		"tactical_tier": -1,
		"speedster_tier": -1,
		"gunner_tier": -1,
		"rally_triggered": false,
		"v8_hits": 0,
		"gunner_hits": 0,
		"temp_dodge_timer": 0.0,
		"temp_dodge_bonus": 0.0,
		"reflect_pct": 0.0,
	}
	_reset_unit_to_base(u)
	return u


func _reset_unit_to_base(u: Dictionary) -> void:
	var bp: Dictionary = blueprints[u["blueprint_id"]]
	var m: Dictionary = GameData.get_star_multipliers(u["star"])
	u["max_hp"] = roundf(bp["hp"] * m["hp"])
	u["hp"] = u["max_hp"]
	u["shield"] = 0.0
	u["mana"] = bp["start_mana"]
	u["max_mana"] = bp["max_mana"]
	u["atk"] = roundf(bp["atk"] * m["atk"])
	u["atk_speed"] = bp["atk_speed"]
	u["armor"] = bp["armor"]
	u["range"] = bp["range"]
	u["move_speed"] = bp["move_speed"]
	u["ability_power"] = m["ability"]
	u["dodge_chance"] = 0.0
	u["gunner_bonus"] = 0.0
	u["mana_regen"] = 0.0
	u["alive"] = true
	u["stun_timer"] = 0.0
	u["boost_timer"] = 0.0
	u["boost_as"] = 0.0
	u["boost_ms"] = 0.0
	u["slow_timer"] = 0.0
	u["hit_flash"] = 0.0
	u["attack_anim"] = 0.0
	u["cast_anim"] = 0.0
	u["wheelie_anim"] = 0.0
	u["spin_anim"] = 0.0
	u["death_anim"] = 0.0
	u["pull_timer"] = 0.0
	u["jump_height"] = 0.0
	u["jump_timer"] = 0.0
	u["damage_dealt"] = 0.0
	u["rally_tier"] = -1
	u["drift_tier"] = -1
	u["classic_tier"] = -1
	u["proto_tier"] = -1
	u["tank_tier"] = -1
	u["tactical_tier"] = -1
	u["speedster_tier"] = -1
	u["gunner_tier"] = -1
	u["rally_triggered"] = false
	u["v8_hits"] = 0
	u["gunner_hits"] = 0
	u["temp_dodge_timer"] = 0.0
	u["temp_dodge_bonus"] = 0.0
	u["reflect_pct"] = 0.0


# ================= LOJA & ECONOMIA =================

func _roll_shop_internal() -> void:
	var odds: Array = GameData.SHOP_ODDS.get(level, GameData.SHOP_ODDS[8])
	shop.clear()
	for i in range(5):
		var r: float = randf() * 100.0
		var tier: int = 1
		if r < odds[0]:
			tier = 1
		elif r < odds[0] + odds[1]:
			tier = 2
		elif r < odds[0] + odds[1] + odds[2]:
			tier = 3
		else:
			tier = 4

		var pool: Array = []
		for bp_id in blueprints.keys():
			if blueprints[bp_id]["cost"] == tier:
				pool.append(bp_id)
		shop.append(pool[randi() % pool.size()])


func reroll_shop() -> bool:
	if phase == "victory" or phase == "defeat" or gold < 2:
		return false
	gold -= 2
	shop_locked = false
	_roll_shop_internal()
	sfx_event.emit("reroll")
	state_changed.emit()
	return true


func toggle_shop_lock() -> void:
	shop_locked = not shop_locked
	state_changed.emit()


func buy_xp() -> bool:
	if phase == "victory" or phase == "defeat" or level >= 8 or gold < 4:
		return false
	gold -= 4
	_add_xp(4)
	sfx_event.emit("buy")
	state_changed.emit()
	return true


func _add_xp(amount: int) -> void:
	if level >= 8:
		return
	xp += amount
	while level < 8 and xp >= GameData.LEVEL_XP_TABLE[level]:
		xp -= GameData.LEVEL_XP_TABLE[level]
		level += 1
	if level >= 8:
		xp = 0


func count_owned_copies(bp_id: String) -> int:
	var total: int = 0
	for u in player_board:
		if u["blueprint_id"] == bp_id:
			total += 1 if u["star"] == 1 else (3 if u["star"] == 2 else 9)
	for bu in bench:
		if bu != null and bu["blueprint_id"] == bp_id:
			total += 1 if bu["star"] == 1 else (3 if bu["star"] == 2 else 9)
	return total


func buy_from_shop(slot_idx: int) -> bool:
	if phase == "victory" or phase == "defeat":
		return false
	if slot_idx < 0 or slot_idx >= shop.size() or shop[slot_idx] == null:
		return false
	var bp_id: String = shop[slot_idx]
	var cost: int = blueprints[bp_id]["cost"]
	if gold < cost:
		return false

	var empty_idx: int = bench.find(null)
	var star1_matches: Array = _find_player_units(bp_id, 1)
	if empty_idx == -1 and star1_matches.size() < 2:
		status_message.emit("Box cheio! Venda ou posicione um carro na pista.", Color("#ef4444"))
		return false

	gold -= cost
	shop[slot_idx] = null

	if empty_idx != -1:
		bench[empty_idx] = _create_unit(bp_id, "player", 1, -1, -1, empty_idx)
	else:
		# Merge direto com 2 cópias existentes mesmo com box cheio
		var keeper: Dictionary = star1_matches[0]
		_remove_player_unit(star1_matches[1]["uid"])
		_upgrade_unit_star(keeper, 2)

	sfx_event.emit("buy")
	_try_auto_merge(bp_id)
	state_changed.emit()
	return true


func _find_player_units(bp_id: String, star: int) -> Array:
	var res: Array = []
	if phase == "prep":
		for u in player_board:
			if u["blueprint_id"] == bp_id and u["star"] == star:
				res.append(u)
	for bu in bench:
		if bu != null and bu["blueprint_id"] == bp_id and bu["star"] == star:
			res.append(bu)
	return res


func _try_auto_merge(bp_id: String) -> void:
	for target_star in [1, 2]:
		var merged: bool = true
		while merged:
			merged = false
			var matches: Array = _find_player_units(bp_id, target_star)
			if matches.size() >= 3:
				# Prioriza manter carro já na pista
				var keeper: Dictionary = matches[0]
				_remove_player_unit(matches[1]["uid"])
				_remove_player_unit(matches[2]["uid"])
				_upgrade_unit_star(keeper, target_star + 1)
				merged = true


func _upgrade_unit_star(unit: Dictionary, new_star: int) -> void:
	unit["star"] = new_star
	_reset_unit_to_base(unit)
	var bp: Dictionary = blueprints[unit["blueprint_id"]]
	var col := Color("#facc15") if new_star == 3 else Color("#38bdf8")
	status_message.emit("%s evoluiu para %s!" % [bp["name"], "★".repeat(new_star)], col)
	sfx_event.emit("star_up")
	camera_shake_requested.emit(0.45 if new_star == 3 else 0.22)
	crowd_cheer.emit(1.0)
	if unit["bench_idx"] == -1 and _arena_ref != null:
		var p: Vector2 = _arena_ref.cell_to_world(unit["col"], unit["row"])
		shockwaves.append({"pos": p, "radius": 8.0, "max_radius": 78.0, "color": col, "alpha": 1.0, "width": 3.5})
		_spawn_particles(p, col, 22, 145.0)


func sell_unit(uid: String) -> bool:
	var u = _find_player_unit_by_uid(uid)
	if u == null:
		return false
	if phase != "prep" and u["bench_idx"] == -1:
		return false
	var bp: Dictionary = blueprints[u["blueprint_id"]]
	var refund: int = GameData.get_sell_value(bp["cost"], u["star"])
	_remove_player_unit(uid)
	gold += refund
	if selected_uid == uid:
		selected_uid = ""
	sfx_event.emit("sell")
	state_changed.emit()
	return true


# ================= POSICIONAMENTO NA PISTA & BOX =================

func _find_player_unit_by_uid(uid: String) -> Variant:
	for u in player_board:
		if u["uid"] == uid:
			return u
	for bu in bench:
		if bu != null and bu["uid"] == uid:
			return bu
	return null


func find_visible_unit(uid: String) -> Variant:
	if phase == "combat" or phase == "round_end":
		for u in combat_units:
			if u["uid"] == uid:
				return u
	var p: Variant = _find_player_unit_by_uid(uid)
	if p != null:
		return p
	for e in enemy_board:
		if e["uid"] == uid:
			return e
	return null


func get_board_unit_at(col: int, row: int) -> Variant:
	for u in player_board:
		if u["col"] == col and u["row"] == row:
			return u
	for e in enemy_board:
		if e["col"] == col and e["row"] == row:
			return e
	return null


func _remove_player_unit(uid: String) -> void:
	for i in range(player_board.size()):
		if player_board[i]["uid"] == uid:
			player_board.remove_at(i)
			return
	for i in range(bench.size()):
		if bench[i] != null and bench[i]["uid"] == uid:
			bench[i] = null
			return


func move_unit_to_grid(uid: String, col: int, row: int) -> bool:
	if phase != "prep":
		return false
	if col < 0 or col >= GameData.GRID_COLS or row < GameData.PLAYER_MIN_ROW or row >= GameData.GRID_ROWS:
		return false
	var unit = _find_player_unit_by_uid(uid)
	if unit == null:
		return false

	var occ = null
	for u in player_board:
		if u["col"] == col and u["row"] == row:
			occ = u
			break
	if occ != null and occ["uid"] == unit["uid"]:
		return true

	var from_bench: bool = unit["bench_idx"] != -1
	if from_bench:
		var src_b: int = unit["bench_idx"]
		if occ != null:
			bench[src_b] = occ
			occ["bench_idx"] = src_b
			occ["col"] = -1
			occ["row"] = -1
			var idx: int = player_board.find(occ)
			player_board[idx] = unit
			unit["bench_idx"] = -1
			unit["col"] = col
			unit["row"] = row
		else:
			if player_board.size() >= level:
				status_message.emit("Limite de %d carros no grid! Compre XP para subir de nível." % level, Color("#f59e0b"))
				return false
			bench[src_b] = null
			unit["bench_idx"] = -1
			unit["col"] = col
			unit["row"] = row
			player_board.append(unit)
	else:
		if occ != null:
			var oc: int = unit["col"]
			var orow: int = unit["row"]
			unit["col"] = col
			unit["row"] = row
			occ["col"] = oc
			occ["row"] = orow
		else:
			unit["col"] = col
			unit["row"] = row

	if _arena_ref != null:
		sync_positions_from_arena(_arena_ref)
	state_changed.emit()
	return true


func move_unit_to_bench(uid: String, target_idx: int) -> bool:
	if target_idx < 0 or target_idx >= GameData.BENCH_SIZE:
		return false
	var unit = _find_player_unit_by_uid(uid)
	if unit == null:
		return false
	var from_bench: bool = unit["bench_idx"] != -1
	if not from_bench and phase != "prep":
		return false

	var occ = bench[target_idx]
	if occ != null and occ["uid"] == unit["uid"]:
		return true

	if from_bench:
		var src: int = unit["bench_idx"]
		bench[src] = occ
		if occ != null:
			occ["bench_idx"] = src
		bench[target_idx] = unit
		unit["bench_idx"] = target_idx
	else:
		var b_idx: int = player_board.find(unit)
		if occ != null:
			occ["bench_idx"] = -1
			occ["col"] = unit["col"]
			occ["row"] = unit["row"]
			player_board[b_idx] = occ
		else:
			player_board.remove_at(b_idx)
		unit["col"] = -1
		unit["row"] = -1
		unit["bench_idx"] = target_idx
		bench[target_idx] = unit

	if _arena_ref != null:
		sync_positions_from_arena(_arena_ref)
	state_changed.emit()
	return true


func quick_toggle_unit(uid: String) -> bool:
	if phase != "prep":
		return false
	var unit = _find_player_unit_by_uid(uid)
	if unit == null:
		return false
	if unit["bench_idx"] != -1:
		var bp: Dictionary = blueprints[unit["blueprint_id"]]
		# Tanques/melee na linha de frente (row 3), artilheiros atrás (row 5)
		var rows_order: Array = [3, 4, 5] if bp["range"] <= 1 else [5, 4, 3]
		for r in rows_order:
			for c in [3, 2, 4, 1, 5, 0, 6]:
				if get_board_unit_at(c, r) == null:
					return move_unit_to_grid(uid, c, r)
		return false
	else:
		var empty_b: int = bench.find(null)
		if empty_b == -1:
			return false
		return move_unit_to_bench(uid, empty_b)


# ================= SINERGIAS =================

func compute_synergies(units: Array) -> Array:
	var seen: Dictionary = {}
	var counts: Dictionary = {}
	for u in units:
		var bp_id: String = u["blueprint_id"]
		if seen.has(bp_id):
			continue
		seen[bp_id] = true
		var bp: Dictionary = blueprints[bp_id]
		counts[bp["origin"]] = counts.get(bp["origin"], 0) + 1
		counts[bp["role"]] = counts.get(bp["role"], 0) + 1

	var result: Array = []
	for tid in counts.keys():
		var tdef: Dictionary = traits[tid]
		var cnt: int = counts[tid]
		var active_tier: int = -1
		for idx in range(tdef["tiers"].size()):
			if cnt >= tdef["tiers"][idx]["count"]:
				active_tier = idx
		result.append({
			"trait": tdef,
			"count": cnt,
			"active_tier": active_tier,
		})

	result.sort_custom(func(a, b):
		if a["active_tier"] != b["active_tier"]:
			return a["active_tier"] > b["active_tier"]
		if a["count"] != b["count"]:
			return a["count"] > b["count"]
		return a["trait"]["name"] < b["trait"]["name"]
	)
	return result


func _spawn_enemy_wave(r_num: int) -> void:
	enemy_board.clear()
	var wave: Array = GameData.get_enemy_wave(r_num)
	for item in wave:
		var e := _create_unit(item["id"], "enemy", item["star"], item["col"], item["row"], -1)
		enemy_board.append(e)


# ================= COMBATE EM TEMPO REAL =================

func start_combat() -> void:
	if phase != "prep":
		return

	# Auto-completa vagas livres do grid com carros do Box
	while player_board.size() < level:
		var found_uid: String = ""
		for bu in bench:
			if bu != null:
				found_uid = bu["uid"]
				break
		if found_uid == "":
			break
		if not quick_toggle_unit(found_uid):
			break

	if player_board.is_empty():
		status_message.emit("Compre e posicione pelo menos 1 carro antes da largada!", Color("#ef4444"))
		return

	phase = "combat"
	combat_time = 0.0
	_clear_vfx()

	var p_clones: Array = []
	for u in player_board:
		var c: Dictionary = u.duplicate(true)
		_reset_unit_to_base(c)
		c["pos"] = _arena_ref.cell_to_world(u["col"], u["row"]) if _arena_ref != null else u["pos"]
		c["angle"] = -PI * 0.5
		c["atk_cd"] = 0.2 + randf() * 0.2
		p_clones.append(c)

	var e_clones: Array = []
	for u in enemy_board:
		var c: Dictionary = u.duplicate(true)
		_reset_unit_to_base(c)
		c["pos"] = _arena_ref.cell_to_world(u["col"], u["row"]) if _arena_ref != null else u["pos"]
		c["angle"] = PI * 0.5
		c["atk_cd"] = 0.2 + randf() * 0.2
		e_clones.append(c)

	_apply_synergies(p_clones)
	_apply_synergies(e_clones)

	combat_units.clear()
	combat_units.append_array(p_clones)
	combat_units.append_array(e_clones)

	status_message.emit("LARGADA! Volta %d em andamento" % round_num, Color("#f97316"))
	sfx_event.emit("combat_start")
	camera_shake_requested.emit(0.18)
	crowd_cheer.emit(0.7)
	state_changed.emit()


func _apply_synergies(team: Array) -> void:
	var syns: Array = compute_synergies(team)
	var active: Dictionary = {}
	for s in syns:
		if s["active_tier"] >= 0:
			active[s["trait"]["id"]] = s["active_tier"]

	var tank_tier: int = active.get("tank", -1)
	for u in team:
		var bp: Dictionary = blueprints[u["blueprint_id"]]

		# 🛡 BLINDADO: Blindagem para todo o time + Carapaça de Espinhos (reflete dano)
		if tank_tier == 0:
			u["armor"] += 30.0 if bp["role"] == "tank" else 15.0
			if bp["role"] == "tank":
				u["tank_tier"] = 0
				u["reflect_pct"] = 0.22
		elif tank_tier == 1:
			u["armor"] += 70.0 if bp["role"] == "tank" else 35.0
			if bp["role"] == "tank":
				u["tank_tier"] = 1
				u["reflect_pct"] = 0.45

		# 🔧 SUCATEIROS: +HP e Overhaul de Sucata ao cair abaixo de 50% HP
		var rally_t: int = active.get("rally", -1)
		if bp["origin"] == "rally" and rally_t >= 0:
			u["rally_tier"] = rally_t
			var bonus_hp: float = 200.0 if rally_t == 0 else 480.0
			u["max_hp"] += bonus_hp
			u["hp"] += bonus_hp

		# 💨 DEMÔNIOS DRIFT: +Vel.Atk, +Esquiva e Contra-Drift ao esquivar
		var drift_t: int = active.get("drift", -1)
		if bp["origin"] == "drift" and drift_t >= 0:
			u["drift_tier"] = drift_t
			u["atk_speed"] *= 1.25 if drift_t == 0 else 1.55
			u["dodge_chance"] += 0.18 if drift_t == 0 else 0.35

		# 🔥 FÚRIA V8: ATK crescente por golpe + Explosão V8 no 4º ataque
		var classic_t: int = active.get("classic", -1)
		if bp["origin"] == "classic" and classic_t >= 0:
			u["classic_tier"] = classic_t

		# ⚡ CYBER-PROTO: +Poder, +Nitro/s e Raio em Cadeia ao conjurar habilidade
		var proto_t: int = active.get("proto", -1)
		if bp["origin"] == "proto" and proto_t >= 0:
			u["proto_tier"] = proto_t
			u["ability_power"] *= 1.25 if proto_t == 0 else 1.55
			u["mana_regen"] += 6.0 if proto_t == 0 else 14.0

		# ⚙ TÁTICO: Nitro inicial + Escudo ao aliado mais ferido + (3) 35% recarga Nitro
		var tac_t: int = active.get("tactical", -1)
		if bp["role"] == "tactical" and tac_t >= 0:
			u["tactical_tier"] = tac_t
			u["mana"] = minf(u["max_mana"], u["mana"] + (25.0 if tac_t == 0 else 50.0))

		# » VELOCISTA: Arrancada Turbo 6s + Caçada Turbo (abate renova + cura)
		var spd_t: int = active.get("speedster", -1)
		if bp["role"] == "speedster" and spd_t >= 0:
			u["speedster_tier"] = spd_t
			u["boost_timer"] = 6.0
			u["boost_as"] = 0.35 if spd_t == 0 else 0.75
			u["boost_ms"] = 0.35 if spd_t == 0 else 0.75

		# ◎ ARTILHEIRO: Dano por distância + 3º tiro perfurante explosivo
		var gun_t: int = active.get("gunner", -1)
		if bp["role"] == "gunner" and gun_t >= 0:
			u["gunner_tier"] = gun_t
			u["gunner_bonus"] = 0.12 if gun_t == 0 else 0.25


func toggle_combat_speed() -> void:
	combat_speed = 2 if combat_speed == 1 else 1
	state_changed.emit()


func tick(raw_dt: float) -> void:
	var dt: float = minf(raw_dt, 0.05)
	_update_vfx(dt)

	if phase == "round_end":
		phase_timer -= dt
		if phase_timer <= 0.0:
			_advance_to_next_prep()
		return

	if phase != "combat":
		return

	var sim_dt: float = dt * float(combat_speed)
	combat_time += sim_dt
	var overtime_mult: float = 2.0 if combat_time > 25.0 else 1.0
	var cell_w: float = _arena_ref.cell_size.x if _arena_ref != null else 88.0

	_update_hazards(sim_dt)

	for u in combat_units:
		if not u["alive"]:
			if u["death_anim"] > 0.0:
				u["death_anim"] = maxf(0.0, u["death_anim"] - sim_dt * 1.8)
			continue

		if u["hit_flash"] > 0.0:
			u["hit_flash"] = maxf(0.0, u["hit_flash"] - sim_dt * 4.0)
		if u["attack_anim"] > 0.0:
			u["attack_anim"] = maxf(0.0, u["attack_anim"] - sim_dt * 5.0)
		if u["cast_anim"] > 0.0:
			u["cast_anim"] = maxf(0.0, u["cast_anim"] - sim_dt * 3.0)
		if u["wheelie_anim"] > 0.0:
			u["wheelie_anim"] = maxf(0.0, u["wheelie_anim"] - sim_dt * 2.0)
		if u["spin_anim"] > 0.0:
			u["spin_anim"] = maxf(0.0, u["spin_anim"] - sim_dt * 2.2)
		if u["slow_timer"] > 0.0:
			u["slow_timer"] = maxf(0.0, u["slow_timer"] - sim_dt)
		if u["temp_dodge_timer"] > 0.0:
			u["temp_dodge_timer"] = maxf(0.0, u["temp_dodge_timer"] - sim_dt)
			if u["temp_dodge_timer"] <= 0.0:
				u["temp_dodge_bonus"] = 0.0
		if u["boost_timer"] > 0.0:
			u["boost_timer"] = maxf(0.0, u["boost_timer"] - sim_dt)
			if u["boost_timer"] <= 0.0:
				u["boost_as"] = 0.0
				u["boost_ms"] = 0.0

		if u["mana_regen"] > 0.0:
			u["mana"] = minf(u["max_mana"], u["mana"] + u["mana_regen"] * sim_dt)

		# Animação suave de puxão (Arpão do Guincho / Turbina de Vácuo do Bugatti!)
		if u["pull_timer"] > 0.0:
			u["pull_timer"] = maxf(0.0, u["pull_timer"] - sim_dt)
			var pt: float = clampf(1.0 - (u["pull_timer"] / 0.35), 0.0, 1.0)
			u["pos"] = u["pull_start"].lerp(u["pull_target"], pt * pt)
			continue

		# Animação de salto (Fusca Baja!)
		if u["jump_timer"] > 0.0:
			u["jump_timer"] -= sim_dt
			var t: float = clampf(1.0 - (u["jump_timer"] / 0.55), 0.0, 1.0)
			u["pos"] = u["jump_start"].lerp(u["jump_target"], t)
			u["jump_height"] = sin(t * PI)
			if u["jump_timer"] <= 0.0:
				u["jump_height"] = 0.0
				_on_jump_landed(u)
			continue

		if u["stun_timer"] > 0.0:
			u["stun_timer"] = maxf(0.0, u["stun_timer"] - sim_dt)
			continue

		var target = _find_nearest_enemy(u)
		if target == null:
			continue

		var to_target: Vector2 = target["pos"] - u["pos"]
		var dist_cells: float = to_target.length() / cell_w
		var desired_ang: float = to_target.angle()
		u["angle"] = lerp_angle(u["angle"], desired_ang, minf(1.0, sim_dt * 10.0))

		var eff_range: float = 0.85 if u["range"] <= 1 else float(u["range"]) + 0.1
		if dist_cells > eff_range:
			# Dirige na pista com separação suave entre carros
			var sep := Vector2.ZERO
			for other in combat_units:
				if not other["alive"] or other["uid"] == u["uid"]:
					continue
				var diff: Vector2 = u["pos"] - other["pos"]
				var d: float = diff.length()
				if d > 0.1 and d < 46.0:
					sep += diff.normalized() * ((46.0 - d) / 46.0) * 95.0

			var slow_mult: float = 0.55 if u["slow_timer"] > 0.0 else 1.0
			var spd: float = u["move_speed"] * (1.0 + u["boost_ms"]) * slow_mult
			var prev: Vector2 = u["pos"]
			u["pos"] += (to_target.normalized() * spd + sep) * sim_dt

			# Mantém dentro dos limites da pista
			if _arena_ref != null:
				var tr: Rect2 = _arena_ref.track_rect
				u["pos"].x = clampf(u["pos"].x, tr.position.x + 24.0, tr.end.x - 24.0)
				u["pos"].y = clampf(u["pos"].y, tr.position.y + 22.0, tr.end.y - 22.0)

			u["track_cd"] -= sim_dt
			if u["track_cd"] <= 0.0:
				u["track_cd"] = 0.08
				tire_tracks.append({"a": prev, "b": u["pos"], "alpha": 0.28})
				if tire_tracks.size() > 220:
					tire_tracks.pop_front()
		else:
			if u["mana"] >= u["max_mana"]:
				u["mana"] = 0.0
				_cast_ability(u, target, overtime_mult)
				u["atk_cd"] = 0.35
			else:
				var slow_mult: float = 0.55 if u["slow_timer"] > 0.0 else 1.0
				u["atk_cd"] -= sim_dt * overtime_mult * slow_mult
				if u["atk_cd"] <= 0.0:
					var eff_as: float = u["atk_speed"] * (1.0 + u["boost_as"])
					u["atk_cd"] = 1.0 / maxf(0.2, eff_as)
					_perform_basic_attack(u, target, overtime_mult, dist_cells)

	_update_projectiles(sim_dt)

	var p_alive: bool = false
	var e_alive: bool = false
	for u in combat_units:
		if u["alive"]:
			if u["owner"] == "player":
				p_alive = true
			else:
				e_alive = true

	if not p_alive or not e_alive:
		_resolve_combat(p_alive and not e_alive)


func _find_nearest_enemy(u: Dictionary):
	var best = null
	var best_d: float = INF
	for other in combat_units:
		if not other["alive"] or other["owner"] == u["owner"]:
			continue
		var d: float = u["pos"].distance_to(other["pos"])
		if d < best_d:
			best_d = d
			best = other
	return best


func _find_farthest_enemy(u: Dictionary, exclude_uid: String = ""):
	var best = null
	var best_d: float = -1.0
	for other in combat_units:
		if not other["alive"] or other["owner"] == u["owner"] or other["uid"] == exclude_uid:
			continue
		var d: float = u["pos"].distance_to(other["pos"])
		if d > best_d:
			best_d = d
			best = other
	return best


func _perform_basic_attack(attacker: Dictionary, target: Dictionary, overtime_mult: float, dist_cells: float) -> void:
	var bp: Dictionary = blueprints[attacker["blueprint_id"]]

	# 🔥 FÚRIA V8: cada golpe aumenta ATK e o 4º golpe detona explosão flamejante em área!
	var v8_t: int = attacker["classic_tier"]
	var trigger_v8_blast: bool = false
	if v8_t >= 0:
		attacker["v8_hits"] += 1
		attacker["atk"] += (6.0 if v8_t == 0 else 14.0)
		if attacker["v8_hits"] % 4 == 0:
			trigger_v8_blast = true

	var gunner_mult: float = 1.0 + attacker["gunner_bonus"] * maxf(0.0, dist_cells - 1.0)
	var dmg: float = roundf(attacker["atk"] * gunner_mult * overtime_mult)
	attacker["mana"] = minf(attacker["max_mana"], attacker["mana"] + 12.0)
	attacker["attack_anim"] = 1.0

	# ◎ ARTILHEIRO (Calibre Pesado): a cada 3º ataque dispara projétil perfurante explosivo!
	var gun_t: int = attacker["gunner_tier"]
	var heavy_shot: bool = false
	if gun_t >= 0:
		attacker["gunner_hits"] += 1
		if attacker["gunner_hits"] % 3 == 0:
			heavy_shot = true

	if heavy_shot:
		var dir_h: Vector2 = (target["pos"] - attacker["pos"]).normalized()
		var h_mult: float = 1.30 if gun_t == 0 else 1.85
		projectiles.append({
			"owner": attacker["owner"],
			"source_uid": attacker["uid"],
			"target_uid": "",
			"pos": attacker["pos"] + dir_h * 18.0,
			"vel": dir_h * 640.0,
			"speed": 640.0,
			"damage": roundf(dmg * h_mult),
			"color": Color("#facc15"),
			"radius": 9.0,
			"style": "flame" if bp["origin"] == "classic" else "blade",
			"piercing": true,
			"hit_uids": [],
			"splash_radius": 48.0,
			"is_ability": false,
			"life": 1.3,
		})
		_spawn_particles(attacker["pos"], Color("#facc15"), 10, 125.0)
		floating_texts.append({
			"pos": attacker["pos"] + Vector2(0, -24),
			"vel": Vector2(0, -26),
			"text": "CALIBRE!",
			"color": Color("#facc15"),
			"size": 10,
			"life": 0.65,
			"max_life": 0.65,
		})
		sfx_event.emit("rocket")
	elif attacker["range"] <= 1:
		_apply_damage(attacker, target, dmg, false)
		_spawn_particles((attacker["pos"] + target["pos"]) * 0.5, Color("#facc15"), 6, 95.0)
		sfx_event.emit("hit")
	else:
		var dir: Vector2 = (target["pos"] - attacker["pos"]).normalized()
		projectiles.append({
			"owner": attacker["owner"],
			"source_uid": attacker["uid"],
			"target_uid": target["uid"],
			"pos": attacker["pos"] + dir * 18.0,
			"vel": dir * 480.0,
			"speed": 480.0,
			"damage": dmg,
			"color": bp["primary"],
			"radius": 4.5,
			"style": "bolt",
			"piercing": false,
			"hit_uids": [],
			"splash_radius": 0.0,
			"is_ability": false,
			"life": 1.8,
		})

	if trigger_v8_blast and target["alive"]:
		var blast_dmg: float = roundf(attacker["atk"] * (1.10 if v8_t == 0 else 1.80) * overtime_mult)
		shockwaves.append({"pos": target["pos"], "radius": 10.0, "max_radius": 92.0, "color": Color("#f97316"), "alpha": 1.0, "width": 4.0})
		_spawn_particles(target["pos"], Color("#f97316"), 16, 150.0)
		_spawn_particles(target["pos"], Color("#fde047"), 8, 120.0)
		floating_texts.append({
			"pos": attacker["pos"] + Vector2(0, -26),
			"vel": Vector2(0, -28),
			"text": "FÚRIA V8!",
			"color": Color("#f97316"),
			"size": 11,
			"life": 0.75,
			"max_life": 0.75,
		})
		sfx_event.emit("explosion")
		for foe in combat_units:
			if foe["alive"] and foe["owner"] != attacker["owner"] and foe["pos"].distance_to(target["pos"]) <= 92.0:
				_apply_damage(attacker, foe, blast_dmg, true)


func _cast_ability(caster: Dictionary, target: Dictionary, overtime_mult: float) -> void:
	var bp: Dictionary = blueprints[caster["blueprint_id"]]
	var power: float = roundf(bp["ability_power"] * caster["ability_power"] * overtime_mult)
	var ab_type: String = bp["ability_type"]
	var star: int = caster["star"]
	caster["cast_anim"] = 1.0
	sfx_event.emit("ability")
	camera_shake_requested.emit(0.32 if star == 3 else 0.24)

	var star_tag: String = " ★★★" if star == 3 else (" ★★" if star == 2 else "")
	floating_texts.append({
		"pos": caster["pos"] + Vector2(0, -28),
		"vel": Vector2(0, -24),
		"text": bp["ability_name"].to_upper() + star_tag,
		"color": Color("#facc15") if star == 3 else bp["primary"],
		"size": 12 if star == 3 else 10,
		"life": 0.95,
		"max_life": 0.95,
	})

	match ab_type:
		"pit_stop_heal":
			# Kombi Oficina: 1★ zona 115 | 2★ zona 145 | 3★ zona 170 + Escudo em todos aliados!
			var pit_r: float = 170.0 if star == 3 else (145.0 if star == 2 else 115.0)
			hazards.append({
				"type": "pit_stop",
				"owner": caster["owner"],
				"source_uid": caster["uid"],
				"pos": caster["pos"],
				"radius": pit_r,
				"power": power / 7.5,
				"life": 4.2,
				"tick_cd": 0.0,
			})
			shockwaves.append({"pos": caster["pos"], "radius": 10.0, "max_radius": pit_r, "color": Color("#22c55e"), "alpha": 0.95, "width": 3.5})
			if star == 3:
				for ally in combat_units:
					if ally["alive"] and ally["owner"] == caster["owner"] and ally["pos"].distance_to(caster["pos"]) <= pit_r:
						ally["shield"] += roundf(power * 0.65)
						_spawn_particles(ally["pos"], Color("#84cc16"), 8, 90.0)

		"backline_jump":
			# Fusca Baja: 1★ stun 1.2s | 2★ onda maior + stun 1.6s | 3★ aterrissa disparando 3 foguetes radiais!
			var far = _find_farthest_enemy(caster)
			if far == null:
				far = target
			caster["jump_start"] = caster["pos"]
			var land_offset: Vector2 = (caster["pos"] - far["pos"]).normalized() * 34.0
			caster["jump_target"] = far["pos"] + land_offset
			caster["jump_timer"] = 0.55
			caster["jump_damage"] = power

		"oil_slick":
			# Opala SS: 1★ 1 barril (r=92) | 2★ poça maior (r=118) | 3★ arremessa 2 barris!
			# Sinergia Fúria V8: incendeia o óleo ao estourar!
			var oil_r: float = 128.0 if star == 3 else (118.0 if star == 2 else 92.0)
			var ignite: bool = caster["classic_tier"] >= 0
			var targets_pos: Array[Vector2] = [target["pos"]]
			if star == 3:
				var far2 = _find_farthest_enemy(caster, target["uid"])
				if far2 != null:
					targets_pos.append(far2["pos"])
				else:
					targets_pos.append(target["pos"] + Vector2(65.0, -35.0))
			for dst in targets_pos:
				var aim_dir: Vector2 = (dst - caster["pos"]).normalized()
				projectiles.append({
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"target_uid": "",
					"pos": caster["pos"],
					"vel": aim_dir * 320.0,
					"speed": 320.0,
					"damage": 0.0,
					"color": Color("#334155"),
					"radius": 10.0,
					"style": "oil_barrel",
					"piercing": false,
					"hit_uids": [],
					"splash_radius": 0.0,
					"is_ability": true,
					"life": 1.0,
					"is_arc": true,
					"arc_start": caster["pos"],
					"arc_target": dst,
					"arc_t": 0.0,
					"arc_dur": 0.46,
					"arc_height": 2.4,
					"height": 0.0,
					"oil_power": power / 5.0,
					"oil_radius": oil_r,
					"ignite_oil": ignite,
				})
			_spawn_particles(caster["pos"], Color("#64748b"), 10, 105.0)

		"gravel_cone":
			# Lancer Evo: 1★ 5 estilhaços | 2★ 7 estilhaços + lentidão | 3★ 9 estilhaços pesados em leque!
			var base_ang: float = (target["pos"] - caster["pos"]).angle()
			var half_n: int = 4 if star == 3 else (3 if star == 2 else 2)
			var step_ang: float = 0.14 if star == 3 else 0.16
			for i in range(-half_n, half_n + 1):
				var ang: float = base_ang + float(i) * step_ang
				projectiles.append({
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"target_uid": "",
					"pos": caster["pos"],
					"vel": Vector2.from_angle(ang) * 460.0,
					"speed": 460.0,
					"damage": roundf(power * (0.70 if star == 3 else 0.62)),
					"color": Color("#d6d3d1"),
					"radius": 6.5 if star == 3 else 5.5,
					"style": "gravel",
					"piercing": false,
					"hit_uids": [],
					"splash_radius": 0.0,
					"apply_slow": star >= 2,
					"is_ability": true,
					"life": 0.8,
				})
			_spawn_particles(caster["pos"], Color("#a8a29e"), 16, 145.0)

		"tow_hook":
			# Guincho Pesado: 1★ puxa 1 | 2★ ganha Escudo de sucata | 3★ dispara 2 arpões puxando 2 inimigos!
			if star >= 2:
				caster["shield"] += roundf(power * 1.05)
			var first_far = _find_farthest_enemy(caster)
			if first_far == null:
				first_far = target
			var hook_targets: Array = [first_far]
			if star == 3:
				var second_far = _find_farthest_enemy(caster, first_far["uid"])
				if second_far != null:
					hook_targets.append(second_far)
			sfx_event.emit("harpoon")
			for idx_h in range(hook_targets.size()):
				var far = hook_targets[idx_h]
				var pull_dir: Vector2 = (far["pos"] - caster["pos"]).normalized()
				var side_off: Vector2 = Vector2(-pull_dir.y, pull_dir.x) * (float(idx_h) * 28.0)
				var dest: Vector2 = caster["pos"] + pull_dir * 46.0 + side_off
				hook_lines.append({"from": caster["pos"], "to": far["pos"], "alpha": 1.0})
				far["pull_start"] = far["pos"]
				far["pull_target"] = dest
				far["pull_timer"] = 0.35
				far["stun_timer"] = maxf(far["stun_timer"], 2.2 if star == 3 else 1.8)
				_apply_damage(caster, far, power, true)
				shockwaves.append({"pos": dest, "radius": 8.0, "max_radius": 72.0, "color": Color("#facc15"), "alpha": 1.0, "width": 4.0})
				_spawn_particles(far["pos"], Color("#facc15"), 18, 150.0)

		"fire_drift":
			# Supra MK4: 1★ 1 anel | 2★ raio maior + 35% Esquiva (3s) | 3★ 2 anéis incendiários!
			var dir: Vector2 = (target["pos"] - caster["pos"]).normalized()
			var start_p: Vector2 = caster["pos"]
			caster["pos"] += dir * 34.0
			caster["spin_anim"] = 1.0
			sfx_event.emit("flamethrower")
			if star >= 2:
				caster["temp_dodge_timer"] = 3.0
				caster["temp_dodge_bonus"] = 0.35
			var fire_r: float = 118.0 if star == 3 else (106.0 if star == 2 else 85.0)
			hazards.append({
				"type": "fire",
				"owner": caster["owner"],
				"source_uid": caster["uid"],
				"pos": target["pos"],
				"radius": fire_r,
				"power": power / 4.2,
				"life": 4.5,
				"tick_cd": 0.0,
			})
			if star == 3:
				hazards.append({
					"type": "fire",
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"pos": start_p,
					"radius": 95.0,
					"power": power / 4.8,
					"life": 4.5,
					"tick_cd": 0.0,
				})
			_apply_damage(caster, target, roundf(power * 0.65), true)
			shockwaves.append({"pos": target["pos"], "radius": 10.0, "max_radius": fire_r, "color": Color("#f97316"), "alpha": 1.0, "width": 4.5})
			_spawn_particles(target["pos"], Color("#f97316"), 22, 155.0)

		"flame_line":
			# Camaro Dragster: 1★ 1 jato | 2★ deixa poça de fogo no alvo | 3★ 3 jatos em leque!
			caster["wheelie_anim"] = 1.0
			sfx_event.emit("flamethrower")
			var base_ang_f: float = (target["pos"] - caster["pos"]).angle()
			var fan_angles: Array = [-0.24, 0.0, 0.24] if star == 3 else [0.0]
			for fa in fan_angles:
				var fdir: Vector2 = Vector2.from_angle(base_ang_f + float(fa))
				projectiles.append({
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"target_uid": "",
					"pos": caster["pos"],
					"vel": fdir * 650.0,
					"speed": 650.0,
					"damage": power,
					"color": Color("#f97316"),
					"radius": 15.0 if star >= 2 else 12.0,
					"style": "flame",
					"piercing": true,
					"hit_uids": [],
					"splash_radius": 0.0,
					"is_ability": true,
					"life": 1.4,
				})
			if star >= 2:
				hazards.append({
					"type": "fire",
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"pos": target["pos"],
					"radius": 82.0,
					"power": power / 6.0,
					"life": 3.5,
					"tick_cd": 0.0,
				})
			_spawn_particles(caster["pos"], Color("#fde047"), 18, 140.0)

		"emp_blink":
			# DeLorean 88: 1★ r=155 stun 1.6s | 2★ r=185 + drena 20 Nitro | 3★ duplo pulso gigante r=225 stun 2.4s!
			sfx_event.emit("emp")
			var emp_r: float = 225.0 if star == 3 else (185.0 if star == 2 else 155.0)
			var stun_d: float = 2.4 if star == 3 else (1.8 if star == 2 else 1.6)
			shockwaves.append({"pos": caster["pos"], "radius": 12.0, "max_radius": emp_r, "color": Color("#06b6d4"), "alpha": 1.0, "width": 5.0, "style": "emp_dome"})
			if star == 3:
				shockwaves.append({"pos": caster["pos"], "radius": 38.0, "max_radius": emp_r * 1.12, "color": Color("#a855f7"), "alpha": 0.95, "width": 5.0, "style": "emp_dome"})
			_spawn_particles(caster["pos"], Color("#67e8f9"), 20, 165.0)
			for foe in combat_units:
				if not foe["alive"] or foe["owner"] == caster["owner"]:
					continue
				if foe["pos"].distance_to(caster["pos"]) <= emp_r:
					_apply_damage(caster, foe, power * (1.25 if star == 3 else 1.0), true)
					foe["stun_timer"] = maxf(foe["stun_timer"], stun_d)
					if star >= 2:
						foe["mana"] = maxf(0.0, foe["mana"] - 20.0)
					_spawn_particles(foe["pos"], Color("#22d3ee"), 14, 135.0)
					_spawn_particles(foe["pos"], Color("#e0f2fe"), 6, 95.0)

		"smoke_boost":
			# Skyline R34: 1★ 2 tiros | 2★ 3 tiros + aliados ganham Esquiva | 3★ 4 tiros + cortina gigante!
			var smk_r: float = 185.0 if star == 3 else (150.0 if star == 2 else 120.0)
			hazards.append({
				"type": "smoke",
				"owner": caster["owner"],
				"source_uid": caster["uid"],
				"pos": caster["pos"],
				"radius": smk_r,
				"power": 0.0,
				"life": 3.8,
				"tick_cd": 0.0,
			})
			shockwaves.append({"pos": caster["pos"], "radius": 10.0, "max_radius": smk_r, "color": Color("#38bdf8"), "alpha": 0.9, "width": 3.5})
			for ally in combat_units:
				if ally["alive"] and ally["owner"] == caster["owner"] and ally["pos"].distance_to(caster["pos"]) <= smk_r + 30.0:
					ally["boost_timer"] = 4.2
					ally["boost_as"] = maxf(ally["boost_as"], 0.65 if star == 3 else 0.50)
					if star >= 2:
						ally["temp_dodge_timer"] = 3.5
						ally["temp_dodge_bonus"] = maxf(ally["temp_dodge_bonus"], 0.25)
			var shots: int = 4 if star == 3 else (3 if star == 2 else 2)
			var bdir: Vector2 = (target["pos"] - caster["pos"]).normalized()
			for s_i in range(shots):
				var spread_s: float = (float(s_i) - float(shots - 1) * 0.5) * 0.14
				projectiles.append({
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"target_uid": target["uid"],
					"pos": caster["pos"] + Vector2.from_angle(bdir.angle() + spread_s) * 18.0,
					"vel": Vector2.from_angle(bdir.angle() + spread_s) * 620.0,
					"speed": 620.0,
					"damage": roundf(power * (0.58 if star == 3 else 0.55)),
					"color": Color("#f43f5e"),
					"radius": 6.0,
					"style": "bolt",
					"piercing": false,
					"hit_uids": [],
					"splash_radius": 0.0,
					"is_ability": true,
					"life": 1.6,
				})

		"homing_missiles":
			# Interceptor V12: 1★ 3 foguetes | 2★ 4 foguetes | 3★ 6 foguetes teleguiados!
			sfx_event.emit("rocket")
			var m_count: int = 6 if star == 3 else (4 if star == 2 else 3)
			var foes: Array = []
			for f in combat_units:
				if f["alive"] and f["owner"] != caster["owner"]:
					foes.append(f)
			for i in range(m_count):
				var pick = foes[i % maxi(1, foes.size())] if not foes.is_empty() else target
				var spread: float = (float(i) - float(m_count - 1) * 0.5) * 0.28
				var ang: float = (pick["pos"] - caster["pos"]).angle() + spread
				projectiles.append({
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"target_uid": pick["uid"],
					"pos": caster["pos"],
					"vel": Vector2.from_angle(ang) * 410.0,
					"speed": 410.0,
					"damage": roundf(power * (0.85 if star == 3 else 1.0)),
					"color": Color("#ef4444"),
					"radius": 8.0,
					"style": "rocket",
					"piercing": false,
					"hit_uids": [],
					"splash_radius": 72.0 if star == 3 else 65.0,
					"is_ability": true,
					"life": 2.4,
				})

		"drs_barrage":
			# F1 Monoposto: 1★ 2 lâminas | 2★ 3 lâminas em leque | 3★ DRS máximo + 4 lâminas supersônicas!
			caster["boost_timer"] = 4.5 if star == 3 else 4.0
			caster["boost_as"] = maxf(caster["boost_as"], 1.25 if star == 3 else 0.85)
			sfx_event.emit("emp")
			var base_ang_b: float = (target["pos"] - caster["pos"]).angle()
			var b_count: int = 4 if star == 3 else (3 if star == 2 else 2)
			for bi in range(b_count):
				var frac: float = float(bi) - float(b_count - 1) * 0.5
				var ang_b: float = base_ang_b + frac * (0.15 if b_count >= 3 else 0.0)
				var bdir2: Vector2 = Vector2.from_angle(ang_b)
				var perp: Vector2 = Vector2(-bdir2.y, bdir2.x) * (frac * 10.0)
				projectiles.append({
					"owner": caster["owner"],
					"source_uid": caster["uid"],
					"target_uid": "",
					"pos": caster["pos"] + perp,
					"vel": bdir2 * 740.0,
					"speed": 740.0,
					"damage": roundf(power * (0.62 if star == 3 else 0.65)),
					"color": Color("#06b6d4"),
					"radius": 9.0,
					"style": "blade",
					"piercing": true,
					"hit_uids": [],
					"splash_radius": 0.0,
					"is_ability": true,
					"life": 1.4,
				})

		"vacuum_nova":
			# Bugatti Hyper: 1★ r=168 | 2★ r=210 | 3★ Vórtice Titânico r=280 + stun 2.0s!
			var vac_r: float = 280.0 if star == 3 else (210.0 if star == 2 else 168.0)
			var vac_stun: float = 2.0 if star == 3 else (1.4 if star == 2 else 1.0)
			caster["shield"] += power * (1.25 if star >= 2 else 1.0)
			sfx_event.emit("emp")
			shockwaves.append({"pos": caster["pos"], "radius": 14.0, "max_radius": vac_r, "color": Color("#38bdf8"), "alpha": 1.0, "width": 4.5, "style": "vacuum_dome"})
			_spawn_particles(caster["pos"], Color("#38bdf8"), 22, 175.0)
			for foe in combat_units:
				if not foe["alive"] or foe["owner"] == caster["owner"]:
					continue
				if foe["pos"].distance_to(caster["pos"]) <= vac_r:
					foe["pull_start"] = foe["pos"]
					foe["pull_target"] = foe["pos"].lerp(caster["pos"], 0.60 if star == 3 else 0.50)
					foe["pull_timer"] = 0.34
					_apply_damage(caster, foe, roundf(power * 0.92), true)
					foe["stun_timer"] = maxf(foe["stun_timer"], vac_stun)
					_spawn_particles(foe["pos"], Color("#60a5fa"), 10, 120.0)

	# ⚡ SINERGIA CYBER-PROTO: Raio em Cadeia ao conjurar habilidade (1 alvo / 3 alvos) + drena 20% blindagem!
	var proto_t: int = caster["proto_tier"]
	if proto_t >= 0:
		var chain_max: int = 1 if proto_t == 0 else 3
		var chain_dmg: float = roundf(power * (0.35 if proto_t == 0 else 0.55))
		var hits: int = 0
		for foe in combat_units:
			if hits >= chain_max:
				break
			if foe["alive"] and foe["owner"] != caster["owner"]:
				foe["armor"] = maxf(0.0, foe["armor"] * 0.80)
				_apply_damage(caster, foe, chain_dmg, true)
				shockwaves.append({"pos": foe["pos"], "radius": 6.0, "max_radius": 52.0, "color": Color("#06b6d4"), "alpha": 0.9, "width": 3.0})
				_spawn_particles(foe["pos"], Color("#67e8f9"), 10, 130.0)
				hits += 1
		if hits > 0:
			floating_texts.append({
				"pos": caster["pos"] + Vector2(0, -40),
				"vel": Vector2(0, -24),
				"text": "RAIO x%d!" % hits,
				"color": Color("#06b6d4"),
				"size": 10,
				"life": 0.7,
				"max_life": 0.7,
			})

	# ⚙ SINERGIA TÁTICO: Escudo ao aliado com menos HP + (3 peças) recarrega 35% do Nitro!
	var tac_t: int = caster["tactical_tier"]
	if tac_t >= 0:
		var weakest = null
		var low_ratio: float = 2.0
		for ally in combat_units:
			if ally["alive"] and ally["owner"] == caster["owner"]:
				var r_hp: float = ally["hp"] / maxf(1.0, ally["max_hp"])
				if r_hp < low_ratio:
					low_ratio = r_hp
					weakest = ally
		if weakest != null:
			weakest["shield"] += 140.0 if tac_t == 0 else 300.0
			_spawn_particles(weakest["pos"], Color("#a855f7"), 10, 95.0)
		if tac_t >= 1:
			caster["mana"] = minf(caster["max_mana"], caster["mana"] + caster["max_mana"] * 0.35)


func _on_jump_landed(u: Dictionary) -> void:
	var star: int = u["star"]
	var land_r: float = 130.0 if star == 3 else (110.0 if star == 2 else 85.0)
	var stun_d: float = 1.8 if star == 3 else (1.6 if star == 2 else 1.2)
	shockwaves.append({"pos": u["pos"], "radius": 8.0, "max_radius": land_r, "color": Color("#84cc16"), "alpha": 1.0, "width": 4.0})
	_spawn_particles(u["pos"], Color("#eab308"), 18, 140.0)
	for foe in combat_units:
		if not foe["alive"] or foe["owner"] == u["owner"]:
			continue
		if foe["pos"].distance_to(u["pos"]) <= land_r:
			_apply_damage(u, foe, u["jump_damage"], true)
			foe["stun_timer"] = maxf(foe["stun_timer"], stun_d)
	# 3★ Fusca Baja: dispara 3 foguetes radiais ao aterrissar!
	if star == 3:
		sfx_event.emit("rocket")
		var foes: Array = []
		for f in combat_units:
			if f["alive"] and f["owner"] != u["owner"]:
				foes.append(f)
		for k in range(3):
			var ang: float = float(k) * (TAU / 3.0)
			var tgt_uid: String = foes[k % foes.size()]["uid"] if not foes.is_empty() else ""
			projectiles.append({
				"owner": u["owner"],
				"source_uid": u["uid"],
				"target_uid": tgt_uid,
				"pos": u["pos"],
				"vel": Vector2.from_angle(ang) * 390.0,
				"speed": 390.0,
				"damage": roundf(u["jump_damage"] * 0.55),
				"color": Color("#84cc16"),
				"radius": 7.5,
				"style": "rocket",
				"piercing": false,
				"hit_uids": [],
				"splash_radius": 52.0,
				"is_ability": true,
				"life": 1.8,
			})


func _update_hazards(dt: float) -> void:
	for i in range(hazards.size() - 1, -1, -1):
		var hz: Dictionary = hazards[i]
		hz["life"] -= dt
		if hz["life"] <= 0.0:
			hazards.remove_at(i)
			continue

		hz["tick_cd"] -= dt
		if hz["tick_cd"] > 0.0:
			continue
		hz["tick_cd"] = 0.5

		var src = _find_combat_unit(hz["source_uid"])
		for u in combat_units:
			if not u["alive"]:
				continue
			if u["pos"].distance_to(hz["pos"]) > hz["radius"]:
				continue

			if hz["type"] == "pit_stop" and u["owner"] == hz["owner"]:
				u["hp"] = minf(u["max_hp"], u["hp"] + hz["power"])
				u["mana"] = minf(u["max_mana"], u["mana"] + 4.5)
				_spawn_particles(u["pos"], Color("#4ade80"), 3, 45.0)
			elif hz["type"] == "oil" and u["owner"] != hz["owner"]:
				u["slow_timer"] = 0.95
				_apply_damage(src, u, hz["power"] * 0.5, true)
			elif hz["type"] == "fire" and u["owner"] != hz["owner"]:
				_apply_damage(src, u, hz["power"] * 0.55, true)
				_spawn_particles(u["pos"], Color("#f97316"), 3, 55.0)


func _update_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]

		# Projétil em arco parabólico (barril de óleo do Opala SS!)
		if p.get("is_arc", false):
			p["arc_t"] = minf(1.0, p["arc_t"] + dt / maxf(0.05, p["arc_dur"]))
			p["pos"] = p["arc_start"].lerp(p["arc_target"], p["arc_t"])
			p["height"] = sin(p["arc_t"] * PI) * p["arc_height"]
			if p["arc_t"] >= 1.0:
				var dest: Vector2 = p["arc_target"]
				var r_oil: float = p.get("oil_radius", 92.0)
				hazards.append({
					"type": "oil",
					"owner": p["owner"],
					"source_uid": p["source_uid"],
					"pos": dest,
					"radius": r_oil,
					"power": p.get("oil_power", 20.0),
					"life": 5.0,
					"tick_cd": 0.0,
				})
				# Sinergia Fúria V8: incendeia o óleo formando fogo vivo junto da poça!
				if p.get("ignite_oil", false):
					hazards.append({
						"type": "fire",
						"owner": p["owner"],
						"source_uid": p["source_uid"],
						"pos": dest,
						"radius": r_oil * 0.85,
						"power": p.get("oil_power", 20.0) * 0.9,
						"life": 4.0,
						"tick_cd": 0.0,
					})
					_spawn_particles(dest, Color("#f97316"), 16, 135.0)
				shockwaves.append({"pos": dest, "radius": 10.0, "max_radius": r_oil, "color": Color("#f97316") if p.get("ignite_oil", false) else Color("#2dd4bf"), "alpha": 0.85, "width": 3.0})
				_spawn_particles(dest, Color("#1e293b"), 18, 125.0)
				_spawn_particles(dest, Color("#7c3aed"), 8, 95.0)
				sfx_event.emit("explosion" if p.get("ignite_oil", false) else "hit")
				camera_shake_requested.emit(0.20)
				projectiles.remove_at(i)
			continue

		p["life"] -= dt
		if p["life"] <= 0.0:
			projectiles.remove_at(i)
			continue

		if p["target_uid"] != "" and not p["piercing"]:
			var tgt = _find_combat_unit(p["target_uid"])
			if tgt != null and tgt["alive"]:
				p["vel"] = (tgt["pos"] - p["pos"]).normalized() * p["speed"]

		p["pos"] += p["vel"] * dt

		var src = _find_combat_unit(p["source_uid"])
		var remove: bool = false
		for foe in combat_units:
			if not foe["alive"] or foe["owner"] == p["owner"]:
				continue
			if p["hit_uids"].has(foe["uid"]):
				continue
			if foe["pos"].distance_to(p["pos"]) <= 20.0 + p["radius"]:
				p["hit_uids"].append(foe["uid"])
				_apply_damage(src, foe, p["damage"], p["is_ability"])
				if p.get("apply_slow", false):
					foe["slow_timer"] = maxf(foe["slow_timer"], 1.5)
				_spawn_particles(p["pos"], p["color"], 10 if p["is_ability"] else 5, 100.0)
				if p["splash_radius"] > 0.0:
					# Explosão em camadas para mísseis/foguetes e tiro Calibre Pesado
					shockwaves.append({"pos": foe["pos"], "radius": 8.0, "max_radius": p["splash_radius"], "color": Color("#f97316"), "alpha": 0.95, "width": 3.5})
					_spawn_particles(foe["pos"], Color("#fde047"), 10, 140.0)
					_spawn_particles(foe["pos"], Color("#1e293b"), 10, 85.0)
					scorch_marks.append({"pos": foe["pos"], "radius": 26.0, "alpha": 0.65})
					sfx_event.emit("explosion")
					camera_shake_requested.emit(0.24)
					for near in combat_units:
						if near["alive"] and near["owner"] != p["owner"] and near["uid"] != foe["uid"]:
							if near["pos"].distance_to(foe["pos"]) <= p["splash_radius"]:
								_apply_damage(src, near, roundf(p["damage"] * 0.5), true)
				if not p["piercing"]:
					remove = true
					break
		if remove:
			projectiles.remove_at(i)


func _find_combat_unit(uid: String):
	for u in combat_units:
		if u["uid"] == uid:
			return u
	return null


func _apply_damage(attacker, target: Dictionary, raw_dmg: float, is_ability: bool, is_reflect: bool = false) -> void:
	if not target["alive"]:
		return
	var total_dodge: float = clampf(target["dodge_chance"] + target["temp_dodge_bonus"], 0.0, 0.75)
	if not is_ability and not is_reflect and total_dodge > 0.0 and randf() < total_dodge:
		floating_texts.append({
			"pos": target["pos"] + Vector2(0, -18),
			"vel": Vector2(0, -28),
			"text": "DRIFT!",
			"color": Color("#f43f5e"),
			"size": 11,
			"life": 0.65,
			"max_life": 0.65,
		})
		# 💨 SINERGIA DEMÔNIOS DRIFT: contra-ataque crítico imediato ao esquivar!
		var d_tier: int = target["drift_tier"]
		if d_tier >= 0 and attacker != null and attacker["alive"]:
			var counter_dmg: float = roundf(target["atk"] * (1.35 if d_tier == 0 else 1.85))
			_spawn_particles(attacker["pos"], Color("#f43f5e"), 12, 130.0)
			floating_texts.append({
				"pos": target["pos"] + Vector2(0, -32),
				"vel": Vector2(0, -26),
				"text": "CONTRA-DRIFT!",
				"color": Color("#fb7185"),
				"size": 10,
				"life": 0.7,
				"max_life": 0.7,
			})
			_apply_damage(target, attacker, counter_dmg, true, true)
		return

	var armor_factor: float = 100.0 / (100.0 + maxf(0.0, target["armor"]))
	var dmg: float = maxf(8.0, roundf(raw_dmg * ((0.5 + 0.5 * armor_factor) if is_ability else armor_factor)))

	var rem: float = dmg
	if target["shield"] > 0.0:
		var abs_sh: float = minf(target["shield"], rem)
		target["shield"] -= abs_sh
		rem -= abs_sh

	target["hp"] = maxf(0.0, target["hp"] - rem)
	target["hit_flash"] = 1.0
	target["mana"] = minf(target["max_mana"], target["mana"] + 6.0)
	if attacker != null:
		attacker["damage_dealt"] += dmg

	floating_texts.append({
		"pos": target["pos"] + Vector2(randf_range(-10, 10), -14),
		"vel": Vector2(0, -32),
		"text": str(int(dmg)),
		"color": Color("#60a5fa") if is_reflect else (Color("#fde047") if is_ability else Color.WHITE),
		"size": 12 if is_ability else 10,
		"life": 0.6,
		"max_life": 0.6,
	})

	# 🛡 SINERGIA BLINDADO (Carapaça de Espinhos): reflete parte do dano ao atacante!
	if not is_reflect and target["reflect_pct"] > 0.0 and attacker != null and attacker["alive"] and attacker["uid"] != target["uid"]:
		var refl_dmg: float = roundf(raw_dmg * target["reflect_pct"])
		if refl_dmg >= 6.0:
			_spawn_particles(attacker["pos"], Color("#60a5fa"), 6, 90.0)
			_apply_damage(target, attacker, refl_dmg, false, true)

	# 🔧 SINERGIA SUCATEIROS (Overhaul de Sucata): ao cair abaixo de 50% HP (1x), repara + ganha blindagem!
	if target["hp"] > 0.0 and target["rally_tier"] >= 0 and not target["rally_triggered"] and target["hp"] < target["max_hp"] * 0.5:
		target["rally_triggered"] = true
		var rt: int = target["rally_tier"]
		var heal_amt: float = roundf(target["max_hp"] * (0.22 if rt == 0 else 0.40))
		target["hp"] = minf(target["max_hp"], target["hp"] + heal_amt)
		target["armor"] += 25.0 if rt == 0 else 55.0
		shockwaves.append({"pos": target["pos"], "radius": 8.0, "max_radius": 115.0 if rt >= 1 else 78.0, "color": Color("#84cc16"), "alpha": 0.95, "width": 3.5})
		_spawn_particles(target["pos"], Color("#84cc16"), 16, 120.0)
		floating_texts.append({
			"pos": target["pos"] + Vector2(0, -28),
			"vel": Vector2(0, -26),
			"text": "OVERHAUL +%d" % int(heal_amt),
			"color": Color("#84cc16"),
			"size": 11,
			"life": 0.85,
			"max_life": 0.85,
		})
		if rt >= 1:
			for ally in combat_units:
				if ally["alive"] and ally["owner"] == target["owner"] and ally["uid"] != target["uid"] and ally["pos"].distance_to(target["pos"]) <= 135.0:
					ally["hp"] = minf(ally["max_hp"], ally["hp"] + roundf(ally["max_hp"] * 0.18))
					_spawn_particles(ally["pos"], Color("#84cc16"), 8, 80.0)

	if target["hp"] <= 0.0:
		target["alive"] = false
		target["death_anim"] = 1.0
		_spawn_particles(target["pos"], Color("#ef4444"), 22, 165.0)
		_spawn_particles(target["pos"], Color("#facc15"), 12, 120.0)
		_spawn_particles(target["pos"], Color("#1e293b"), 14, 75.0)
		shockwaves.append({"pos": target["pos"], "radius": 8.0, "max_radius": 68.0, "color": Color("#f97316"), "alpha": 1.0, "width": 4.0})
		scorch_marks.append({"pos": target["pos"], "radius": 34.0, "alpha": 0.78})
		sfx_event.emit("explosion")
		camera_shake_requested.emit(0.42)
		# » SINERGIA VELOCISTA (Caçada Turbo): abate renova Turbo por +4s e cura o Velocista!
		if attacker != null and attacker["alive"] and attacker["speedster_tier"] >= 0:
			var st: int = attacker["speedster_tier"]
			attacker["boost_timer"] = maxf(attacker["boost_timer"], 4.0)
			attacker["boost_as"] = maxf(attacker["boost_as"], 0.35 if st == 0 else 0.75)
			attacker["boost_ms"] = maxf(attacker["boost_ms"], 0.35 if st == 0 else 0.75)
			var s_heal: float = roundf(attacker["max_hp"] * (0.15 if st == 0 else 0.30))
			attacker["hp"] = minf(attacker["max_hp"], attacker["hp"] + s_heal)
			_spawn_particles(attacker["pos"], Color("#10b981"), 12, 115.0)
			floating_texts.append({
				"pos": attacker["pos"] + Vector2(0, -28),
				"vel": Vector2(0, -26),
				"text": "TURBO RESET!",
				"color": Color("#10b981"),
				"size": 11,
				"life": 0.8,
				"max_life": 0.8,
			})
		if target["owner"] == "enemy":
			crowd_cheer.emit(0.85)


func _resolve_combat(player_won: bool) -> void:
	phase = "round_end"
	phase_timer = 2.4

	if player_won:
		win_streak += 1
		lose_streak = 0
		gold += 1
		sfx_event.emit("win")
		crowd_cheer.emit(1.2)
		if round_num >= GameData.MAX_ROUNDS:
			phase = "victory"
			status_message.emit("🏆 CAMPEÃO DA PISTA! Você venceu todas as 10 voltas!", Color("#facc15"))
			state_changed.emit()
			return
		status_message.emit("Vitória na Volta %d! (+1g vitória • Sequência: %d)" % [round_num, win_streak], Color("#22c55e"))
	else:
		lose_streak += 1
		win_streak = 0
		sfx_event.emit("lose")
		var surv: int = 0
		for u in combat_units:
			if u["owner"] == "enemy" and u["alive"]:
				surv += 1
		var loss: int = 4 + surv * 3 + int(round_num / 2)
		player_hp = maxi(0, player_hp - loss)
		if player_hp <= 0:
			phase = "defeat"
			status_message.emit("Motor fundido na Volta %d de %d." % [round_num, GameData.MAX_ROUNDS], Color("#ef4444"))
			state_changed.emit()
			return
		status_message.emit("Derrota na Volta %d (-%d HP • %d rivais sobreviveram)" % [round_num, loss, surv], Color("#ef4444"))

	state_changed.emit()


func _advance_to_next_prep() -> void:
	var interest: int = mini(5, int(gold / 10))
	var streak: int = maxi(win_streak, lose_streak)
	var streak_g: int = 3 if streak >= 5 else (2 if streak >= 3 else (1 if streak >= 2 else 0))
	var income: int = 5 + interest + streak_g

	gold += income
	round_num += 1
	_add_xp(2)

	if not shop_locked:
		_roll_shop_internal()

	phase = "prep"
	combat_units.clear()
	_clear_vfx()
	_spawn_enemy_wave(round_num)
	if _arena_ref != null:
		sync_positions_from_arena(_arena_ref)

	for bp_id in blueprints.keys():
		_try_auto_merge(bp_id)

	status_message.emit("Volta %d / %d — +%dg (+5 base, +%d juros%s)" % [
		round_num, GameData.MAX_ROUNDS, income, interest,
		(", +%d seq" % streak_g) if streak_g > 0 else ""
	], Color("#38bdf8"))
	state_changed.emit()


func _clear_vfx() -> void:
	projectiles.clear()
	hazards.clear()
	particles.clear()
	shockwaves.clear()
	hook_lines.clear()
	tire_tracks.clear()
	scorch_marks.clear()
	floating_texts.clear()


func _spawn_particles(pos: Vector2, color: Color, count: int, speed: float) -> void:
	for i in range(count):
		var ang: float = randf() * TAU
		var spd: float = speed * randf_range(0.3, 1.0)
		var life: float = randf_range(0.22, 0.5)
		particles.append({
			"pos": pos,
			"vel": Vector2.from_angle(ang) * spd,
			"size": randf_range(2.0, 4.5),
			"color": color,
			"alpha": 1.0,
			"life": life,
			"max_life": life,
		})


func _update_vfx(dt: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var pt: Dictionary = particles[i]
		pt["life"] -= dt
		if pt["life"] <= 0.0:
			particles.remove_at(i)
			continue
		pt["pos"] += pt["vel"] * dt
		pt["vel"] *= 0.93
		pt["alpha"] = pt["life"] / pt["max_life"]

	for i in range(shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = shockwaves[i]
		sw["radius"] += (sw["max_radius"] - sw["radius"]) * minf(1.0, dt * 10.0) + 55.0 * dt
		sw["alpha"] = maxf(0.0, 1.0 - sw["radius"] / sw["max_radius"])
		if sw["radius"] >= sw["max_radius"] or sw["alpha"] <= 0.02:
			shockwaves.remove_at(i)

	for i in range(hook_lines.size() - 1, -1, -1):
		hook_lines[i]["alpha"] -= dt * 2.2
		if hook_lines[i]["alpha"] <= 0.02:
			hook_lines.remove_at(i)

	for i in range(floating_texts.size() - 1, -1, -1):
		var ft: Dictionary = floating_texts[i]
		ft["life"] -= dt
		if ft["life"] <= 0.0:
			floating_texts.remove_at(i)
			continue
		ft["pos"] += ft["vel"] * dt

	for i in range(tire_tracks.size() - 1, -1, -1):
		tire_tracks[i]["alpha"] -= dt * 0.08
		if tire_tracks[i]["alpha"] <= 0.01:
			tire_tracks.remove_at(i)
