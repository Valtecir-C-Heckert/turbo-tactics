class_name TrackArena
extends Control

## Pista de corrida top-down + Pit Lane (Box) totalmente livre de elementos de UI por cima.
## Grid horizontal:
##  - Esquerda (cols 0..3): Grid de Largada do Jogador
##  - Centro: Linha de Chegada Quadriculada
##  - Direita (cols 4..7): Grid Adversário
##  - Abaixo do muro do box: Pit Lane com 8 boxes

signal unit_selected(uid: String)
signal unit_moved_to_grid(uid: String, col: int, row: int)
signal unit_moved_to_bench(uid: String, bench_idx: int)
signal unit_quick_toggled(uid: String)
signal unit_sold(uid: String)

var engine_ref = null

# Geometria responsiva calculada a cada resize
var track_rect: Rect2 = Rect2()
var grid_origin: Vector2 = Vector2.ZERO
var cell_size: Vector2 = Vector2(92, 74)
var pit_rect: Rect2 = Rect2()
var bench_slot_rects: Array[Rect2] = []
var sell_rect: Rect2 = Rect2()

var hover_cell: Vector2i = Vector2i(-1, -1)
var hover_bench: int = -1
var dragging_unit = null
var drag_pos: Vector2 = Vector2.ZERO
var drag_start_time: int = 0
var last_click_uid: String = ""
var last_click_time: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_recompute_layout)
	_recompute_layout()


func _recompute_layout() -> void:
	var w: float = maxf(480.0, size.x)
	var h: float = maxf(320.0, size.y)

	# Reserva 88px na parte inferior para a Pit Lane (Box) — dentro da pista, separado pelo muro!
	var pit_h: float = 82.0
	var margin_x: float = 28.0
	var margin_top: float = 28.0
	var gap_wall: float = 16.0

	var track_h: float = maxf(200.0, h - margin_top - pit_h - gap_wall - 12.0)
	var track_w: float = w - margin_x * 2.0

	# Centraliza o grid 8x4 confortavelmente dentro do asfalto
	var cw: float = floorf(clampf((track_w - 48.0) / float(GameData.GRID_COLS), 64.0, 118.0))
	var ch: float = floorf(clampf((track_h - 36.0) / float(GameData.GRID_ROWS), 56.0, 96.0))
	cell_size = Vector2(cw, ch)

	var grid_w: float = cw * GameData.GRID_COLS
	var grid_h: float = ch * GameData.GRID_ROWS

	var track_actual_h: float = grid_h + 34.0
	var track_y: float = margin_top + maxf(0.0, (track_h - track_actual_h) * 0.5)
	track_rect = Rect2(margin_x, track_y, track_w, track_actual_h)

	grid_origin = Vector2(
		track_rect.position.x + (track_rect.size.x - grid_w) * 0.5,
		track_rect.position.y + (track_rect.size.y - grid_h) * 0.5
	)

	# Pit Lane (8 boxes + zona de venda à direita)
	var pit_y: float = track_rect.end.y + gap_wall
	pit_rect = Rect2(margin_x, pit_y, track_w, pit_h)

	bench_slot_rects.clear()
	var sell_w: float = 112.0
	var slots_total_w: float = pit_rect.size.x - sell_w - 20.0
	var slot_gap: float = 8.0
	var slot_w: float = (slots_total_w - slot_gap * (GameData.BENCH_SIZE - 1)) / float(GameData.BENCH_SIZE)
	for i in range(GameData.BENCH_SIZE):
		var sx: float = pit_rect.position.x + 6.0 + i * (slot_w + slot_gap)
		bench_slot_rects.append(Rect2(sx, pit_rect.position.y + 10.0, slot_w, pit_h - 20.0))

	sell_rect = Rect2(
		pit_rect.end.x - sell_w - 6.0,
		pit_rect.position.y + 10.0,
		sell_w,
		pit_h - 20.0
	)

	if engine_ref != null:
		engine_ref.sync_positions_from_arena(self)
	queue_redraw()


func cell_to_world(col: int, row: int) -> Vector2:
	return Vector2(
		grid_origin.x + (col + 0.5) * cell_size.x,
		grid_origin.y + (row + 0.5) * cell_size.y
	)


func world_to_cell(pos: Vector2) -> Vector2i:
	var rel: Vector2 = pos - grid_origin
	var c: int = int(floorf(rel.x / cell_size.x))
	var r: int = int(floorf(rel.y / cell_size.y))
	if c >= 0 and c < GameData.GRID_COLS and r >= 0 and r < GameData.GRID_ROWS:
		return Vector2i(c, r)
	return Vector2i(-1, -1)


func world_to_bench(pos: Vector2) -> int:
	for i in range(bench_slot_rects.size()):
		if bench_slot_rects[i].has_point(pos):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if engine_ref == null:
		return

	if event is InputEventMouseMotion:
		var mpos: Vector2 = event.position
		hover_cell = world_to_cell(mpos)
		hover_bench = world_to_bench(mpos)
		if dragging_unit != null:
			drag_pos = mpos
		queue_redraw()

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mpos: Vector2 = event.position
		if event.pressed:
			_handle_pointer_down(mpos)
		else:
			_handle_pointer_up(mpos)
		queue_redraw()


func _handle_pointer_down(mpos: Vector2) -> void:
	var now: int = Time.get_ticks_msec()

	# 1. Clicou em um Box da Pit Lane?
	var b_idx: int = world_to_bench(mpos)
	if b_idx != -1:
		var u = engine_ref.bench[b_idx]
		if u != null:
			unit_selected.emit(u["uid"])
			if last_click_uid == u["uid"] and (now - last_click_time) < 320:
				unit_quick_toggled.emit(u["uid"])
				last_click_uid = ""
				return
			last_click_uid = u["uid"]
			last_click_time = now
			dragging_unit = u
			drag_pos = mpos
			drag_start_time = now
		return

	# 2. Clicou na pista durante preparação?
	if engine_ref.phase == "prep":
		var cell: Vector2i = world_to_cell(mpos)
		if cell.x != -1:
			var u = engine_ref.get_board_unit_at(cell.x, cell.y)
			if u != null:
				unit_selected.emit(u["uid"])
				if u["owner"] == "player":
					if last_click_uid == u["uid"] and (now - last_click_time) < 320:
						unit_quick_toggled.emit(u["uid"])
						last_click_uid = ""
						return
					last_click_uid = u["uid"]
					last_click_time = now
					dragging_unit = u
					drag_pos = mpos
					drag_start_time = now
				return
	elif engine_ref.phase == "combat":
		# Permite inspecionar carros durante o combate
		var best = null
		var best_d: float = 34.0
		for u in engine_ref.combat_units:
			if not u["alive"]:
				continue
			var d: float = u["pos"].distance_to(mpos)
			if d < best_d:
				best_d = d
				best = u
		if best != null:
			unit_selected.emit(best["uid"])


func _handle_pointer_up(mpos: Vector2) -> void:
	if dragging_unit == null:
		return
	var u = dragging_unit
	dragging_unit = null

	# Clique rápido sem arrastar
	if Time.get_ticks_msec() - drag_start_time < 120:
		return

	# Soltou na zona de venda da Pit Lane?
	if sell_rect.has_point(mpos):
		unit_sold.emit(u["uid"])
		return

	# Soltou em um Box?
	var b_idx: int = world_to_bench(mpos)
	if b_idx != -1:
		unit_moved_to_bench.emit(u["uid"], b_idx)
		return

	# Soltou em uma posição de largada do jogador?
	var cell: Vector2i = world_to_cell(mpos)
	if cell.x >= 0 and cell.x <= GameData.PLAYER_MAX_COL and cell.y >= 0:
		unit_moved_to_grid.emit(u["uid"], cell.x, cell.y)


func _draw() -> void:
	# 1. Gramado / Área de escape externa da pista
	draw_rect(Rect2(Vector2.ZERO, size), Color("#132018"), true)
	# Faixas sutis de grama cortada estilo autódromo
	var stripe_w: float = 48.0
	var x_cursor: float = 0.0
	var toggle: bool = false
	while x_cursor < size.x:
		if toggle:
			draw_rect(Rect2(x_cursor, 0, stripe_w, size.y), Color("#17271d"), true)
		toggle = not toggle
		x_cursor += stripe_w

	# 2. Barreiras de pneus (Tire walls) acima da pista
	_draw_tire_wall(track_rect.position.x, track_rect.position.y - 16.0, track_rect.size.x)

	# 3. Asfalto principal da pista
	draw_rect(track_rect, Color("#1f242d"), true)
	# Faixa central de borracha/aderência
	draw_rect(
		Rect2(track_rect.position.x, track_rect.position.y + 18.0, track_rect.size.x, track_rect.size.y - 36.0),
		Color("#232933"),
		true
	)

	# 4. Zebras vermelhas e brancas (Curbs) nas bordas superior e inferior do asfalto
	_draw_curbs(track_rect.position.x, track_rect.position.y, track_rect.size.x, 9.0)
	_draw_curbs(track_rect.position.x, track_rect.end.y - 9.0, track_rect.size.x, 9.0)

	# 5. Linhas tracejadas das 4 raias da pista
	for r in range(1, GameData.GRID_ROWS):
		var ly: float = grid_origin.y + r * cell_size.y
		_draw_dashed_line(
			Vector2(track_rect.position.x + 16.0, ly),
			Vector2(track_rect.end.x - 16.0, ly),
			Color(1, 1, 1, 0.14),
			18.0,
			16.0,
			2.0
		)

	# 6. Linha de Chegada Quadriculada no centro dividindo os 2 grids!
	var mid_x: float = grid_origin.x + 4.0 * cell_size.x
	var sq: float = 10.0
	var y_c: float = track_rect.position.y + 9.0
	var row_i: int = 0
	while y_c < track_rect.end.y - 9.0:
		var h_sq: float = minf(sq, track_rect.end.y - 9.0 - y_c)
		for c_i in range(2):
			var is_white: bool = ((row_i + c_i) % 2) == 0
			draw_rect(
				Rect2(mid_x - sq + c_i * sq, y_c, sq, h_sq),
				Color("#f1f5f9", 0.72) if is_white else Color("#0b0f16", 0.85),
				true
			)
		y_c += sq
		row_i += 1

	# 7. Caixas de Largada (Starting Grid Boxes estilo F1)
	var is_prep: bool = engine_ref != null and engine_ref.phase == "prep"
	for row in range(GameData.GRID_ROWS):
		for col in range(GameData.GRID_COLS):
			var is_player_side: bool = col <= GameData.PLAYER_MAX_COL
			var center: Vector2 = cell_to_world(col, row)
			var box_w: float = cell_size.x * 0.76
			var box_h: float = cell_size.y * 0.64
			var rect := Rect2(center.x - box_w * 0.5, center.y - box_h * 0.5, box_w, box_h)

			var is_hover: bool = (hover_cell.x == col and hover_cell.y == row)
			var valid_drop: bool = (dragging_unit != null and is_prep and is_player_side)

			if is_hover and valid_drop:
				draw_rect(rect, Color("#38bdf8", 0.25), true)
			elif valid_drop:
				draw_rect(rect, Color("#38bdf8", 0.08), true)
			elif is_hover and is_prep:
				draw_rect(rect, Color(1, 1, 1, 0.07), true)

			# Desenha colchete de largada F1 voltado para o centro da pista
			var col_line: Color
			if is_hover and valid_drop:
				col_line = Color("#38bdf8", 0.95)
			elif is_player_side:
				col_line = Color("#38bdf8", 0.42 if valid_drop else 0.26)
			else:
				col_line = Color("#fb7185", 0.24)

			_draw_grid_bracket(rect, is_player_side, col_line)

	# 8. Muro do Box (Pit Wall) + Pit Lane (8 boxes + zona de venda)
	_draw_pit_lane()

	if engine_ref == null:
		return

	# 9. Marcas de pneu no asfalto
	for t in engine_ref.tire_tracks:
		draw_line(t["a"], t["b"], Color(0.03, 0.04, 0.06, t["alpha"]), 3.5)

	# 10. Zonas de perigo/efeito na pista (Óleo, Fogo, Pit-Stop, Fumaça)
	for hz in engine_ref.hazards:
		_draw_hazard(hz)

	# 11. Ondas de choque
	for sw in engine_ref.shockwaves:
		draw_arc(sw["pos"], sw["radius"], 0.0, TAU, 36, Color(sw["color"], sw["alpha"]), sw["width"])

	# 12. Correntes de Gancho (Guincho Pesado!)
	for hk in engine_ref.hook_lines:
		draw_line(hk["from"], hk["to"], Color("#facc15", hk["alpha"]), 3.5)
		draw_circle(hk["to"], 5.0, Color("#f59e0b", hk["alpha"]))

	# 13. Alcance do carro selecionado/arrastado na preparação
	var focus_u = dragging_unit
	if focus_u == null and engine_ref.selected_uid != "":
		focus_u = engine_ref.find_visible_unit(engine_ref.selected_uid)
	if focus_u != null and is_prep:
		var fpos: Vector2 = drag_pos if dragging_unit != null else focus_u["pos"]
		var rng_px: float = float(focus_u["range"]) * cell_size.x
		draw_arc(fpos, rng_px, 0.0, TAU, 48, Color("#38bdf8", 0.28), 1.6)

	# 14. Carros na pista
	var units_to_draw: Array = []
	if engine_ref.phase == "combat" or engine_ref.phase == "round_end":
		for u in engine_ref.combat_units:
			if u["alive"]:
				units_to_draw.append(u)
	else:
		units_to_draw.append_array(engine_ref.enemy_board)
		units_to_draw.append_array(engine_ref.player_board)

	var car_scale: float = clampf(cell_size.y / 70.0, 0.78, 1.15)
	for u in units_to_draw:
		if dragging_unit != null and dragging_unit["uid"] == u["uid"]:
			continue
		_draw_unit(u, car_scale, engine_ref.selected_uid == u["uid"])

	# 15. Carros estacionados na Pit Lane (Box)
	for i in range(GameData.BENCH_SIZE):
		var bu = engine_ref.bench[i]
		if bu == null:
			continue
		if dragging_unit != null and dragging_unit["uid"] == bu["uid"]:
			continue
		var r: Rect2 = bench_slot_rects[i]
		var bp: Dictionary = engine_ref.blueprints[bu["blueprint_id"]]
		CarVisual.draw_car(self, r.get_center() + Vector2(0, 2), -0.12, bp, 0.85, bu["star"], false, 0.0, 0.0, false)
		# Estrelas no canto do box
		var stars_txt: String = "★".repeat(bu["star"])
		var star_col := Color("#facc15") if bu["star"] == 3 else (Color("#38bdf8") if bu["star"] == 2 else Color("#cbd5e1"))
		draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 6, r.position.y + 14), stars_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, star_col)
		draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 6, r.end.y - 5), bp["name"], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10, 10, Color("#e2e8f0"))

	# 16. Projéteis
	for prj in engine_ref.projectiles:
		draw_circle(prj["pos"], prj["radius"] + 2.5, Color(prj["color"], 0.35))
		draw_circle(prj["pos"], prj["radius"], prj["color"])
		draw_circle(prj["pos"], prj["radius"] * 0.45, Color.WHITE)

	# 17. Partículas
	for pt in engine_ref.particles:
		draw_circle(pt["pos"], pt["size"], Color(pt["color"], pt["alpha"]))

	# 18. Textos flutuantes de dano / habilidade (compactos e legíveis)
	for ft in engine_ref.floating_texts:
		var a: float = clampf((ft["life"] / ft["max_life"]) * 1.6, 0.0, 1.0)
		draw_string(
			ThemeDB.fallback_font,
			ft["pos"] + Vector2(-36, 0),
			ft["text"],
			HORIZONTAL_ALIGNMENT_CENTER,
			72,
			ft["size"],
			Color(ft["color"], a)
		)

	# 19. Carro sendo arrastado sob o mouse
	if dragging_unit != null:
		var bp_d: Dictionary = engine_ref.blueprints[dragging_unit["blueprint_id"]]
		CarVisual.draw_car(self, drag_pos, 0.0, bp_d, car_scale * 1.12, dragging_unit["star"], false, 0.0, 0.25, true)


func _draw_unit(u: Dictionary, scale_val: float, is_selected: bool) -> void:
	var bp: Dictionary = engine_ref.blueprints[u["blueprint_id"]]
	var pos: Vector2 = u["pos"]

	if is_selected:
		draw_arc(pos, 27.0 * scale_val, 0.0, TAU, 32, Color("#facc15"), 2.0)

	if u["shield"] > 0.0:
		draw_circle(pos, 25.0 * scale_val, Color("#38bdf8", 0.14))
		draw_arc(pos, 25.0 * scale_val, 0.0, TAU, 28, Color("#38bdf8", 0.8), 2.0)

	CarVisual.draw_car(
		self,
		pos,
		u["angle"],
		bp,
		scale_val * (1.14 if u["star"] == 3 else (1.06 if u["star"] == 2 else 1.0)),
		u["star"],
		u["boost_timer"] > 0.0,
		u["hit_flash"],
		u["jump_height"],
		true
	)

	if u["stun_timer"] > 0.0:
		draw_arc(pos, 21.0 * scale_val, 0.0, TAU, 16, Color("#fde047", 0.9), 2.0)

	# Barra limpa de Vida + Escudo + Nitro acima do carro
	var bar_w: float = 46.0 * scale_val
	var bar_h: float = 5.5
	var bx: float = pos.x - bar_w * 0.5
	var by: float = pos.y - 28.0 * scale_val - u["jump_height"] * 22.0

	draw_rect(Rect2(bx - 1, by - 1, bar_w + 2, bar_h + 5), Color(0.04, 0.06, 0.1, 0.88), true)
	var hp_ratio: float = clampf(u["hp"] / maxf(1.0, u["max_hp"]), 0.0, 1.0)
	var hp_col := Color("#22c55e") if u["owner"] == "player" else Color("#ef4444")
	draw_rect(Rect2(bx, by, bar_w * hp_ratio, bar_h), hp_col, true)

	if u["shield"] > 0.0:
		var sh_ratio: float = clampf(u["shield"] / maxf(1.0, u["max_hp"]), 0.0, 1.0)
		draw_rect(Rect2(bx, by, bar_w * sh_ratio, 2.5), Color("#e0f2fe"), true)

	var mana_ratio: float = clampf(u["mana"] / maxf(1.0, u["max_mana"]), 0.0, 1.0)
	draw_rect(Rect2(bx, by + bar_h + 1, bar_w * mana_ratio, 2.5), Color("#38bdf8"), true)

	# Estrelas
	var star_txt: String = "★".repeat(u["star"])
	var star_col := Color("#facc15") if u["star"] == 3 else (Color("#38bdf8") if u["star"] == 2 else Color("#e2e8f0"))
	draw_string(ThemeDB.fallback_font, Vector2(bx, by - 3), star_txt, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 10, star_col)


func _draw_hazard(hz: Dictionary) -> void:
	var pos: Vector2 = hz["pos"]
	var rad: float = hz["radius"]
	var alpha: float = clampf(hz["life"] / 1.0, 0.25, 0.85)
	match hz["type"]:
		"oil":
			draw_circle(pos, rad, Color(0.04, 0.05, 0.07, alpha * 0.85))
			draw_arc(pos, rad * 0.72, 0.0, TAU, 24, Color("#a855f7", alpha * 0.35), 2.0)
		"fire":
			draw_circle(pos, rad, Color("#f97316", alpha * 0.35))
			draw_arc(pos, rad, 0.0, TAU, 24, Color("#fde047", alpha * 0.75), 2.5)
		"pit_stop":
			draw_circle(pos, rad, Color("#22c55e", alpha * 0.22))
			draw_arc(pos, rad, 0.0, TAU, 28, Color("#4ade80", alpha * 0.85), 2.5)
			# Cruz de pit-stop no asfalto
			draw_rect(Rect2(pos.x - 10, pos.y - 3, 20, 6), Color("#4ade80", alpha * 0.75), true)
			draw_rect(Rect2(pos.x - 3, pos.y - 10, 6, 20), Color("#4ade80", alpha * 0.75), true)
		"smoke":
			draw_circle(pos, rad, Color("#cbd5e1", alpha * 0.24))


func _draw_pit_lane() -> void:
	# Muro divisório entre pista e Pit Lane
	draw_rect(Rect2(pit_rect.position.x, pit_rect.position.y - 10.0, pit_rect.size.x, 6.0), Color("#64748b"), true)
	# Asfalto da Pit Lane
	draw_rect(pit_rect, Color("#171c24"), true)
	draw_rect(pit_rect, Color("#334155"), false, 1.5)

	# 8 Boxes numerados
	for i in range(bench_slot_rects.size()):
		var r: Rect2 = bench_slot_rects[i]
		var is_hov: bool = (hover_bench == i)
		var is_sel: bool = (
			engine_ref != null
			and engine_ref.bench[i] != null
			and engine_ref.selected_uid == engine_ref.bench[i]["uid"]
		)
		var bg := Color("#1e293b") if not is_hov else Color("#28374f")
		draw_rect(r, bg, true)
		var border := Color("#facc15") if is_sel else (Color("#38bdf8") if is_hov else Color("#334155"))
		draw_rect(r, border, false, 1.8 if (is_sel or is_hov) else 1.0)
		if engine_ref == null or engine_ref.bench[i] == null:
			draw_string(ThemeDB.fallback_font, Vector2(r.position.x, r.get_center().y + 4), "BOX %d" % (i + 1), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color("#475569"))

	# Área de venda à direita da Pit Lane
	var sell_hl: bool = dragging_unit != null and sell_rect.has_point(drag_pos)
	draw_rect(sell_rect, Color("#7f1d1d", 0.55 if sell_hl else 0.25), true)
	draw_rect(sell_rect, Color("#ef4444", 0.9 if sell_hl else 0.5), false, 1.6)
	draw_string(ThemeDB.fallback_font, Vector2(sell_rect.position.x, sell_rect.get_center().y + 4), "VENDER", HORIZONTAL_ALIGNMENT_CENTER, sell_rect.size.x, 12, Color("#fca5a5"))


func _draw_curbs(x: float, y: float, w: float, h: float) -> void:
	var seg: float = 22.0
	var cx: float = x
	var red: bool = true
	while cx < x + w:
		var sw: float = minf(seg, x + w - cx)
		draw_rect(Rect2(cx, y, sw, h), Color("#dc2626") if red else Color("#f1f5f9"), true)
		red = not red
		cx += seg


func _draw_tire_wall(x: float, y: float, w: float) -> void:
	var step: float = 16.0
	var cx: float = x + 8.0
	while cx < x + w - 8.0:
		draw_circle(Vector2(cx, y + 6.0), 6.5, Color("#0f172a"))
		draw_circle(Vector2(cx, y + 6.0), 3.0, Color("#334155"))
		cx += step


func _draw_grid_bracket(rect: Rect2, facing_right: bool, col: Color) -> void:
	var w: float = 2.0
	if facing_right:
		# Colchete ']' apontando para a direita (linha de chegada)
		draw_line(Vector2(rect.end.x - 12, rect.position.y), Vector2(rect.end.x, rect.position.y), col, w)
		draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.end.y), col, w)
		draw_line(Vector2(rect.end.x - 12, rect.end.y), Vector2(rect.end.x, rect.end.y), col, w)
	else:
		# Colchete '[' apontando para a esquerda
		draw_line(Vector2(rect.position.x + 12, rect.position.y), Vector2(rect.position.x, rect.position.y), col, w)
		draw_line(Vector2(rect.position.x, rect.position.y), Vector2(rect.position.x, rect.end.y), col, w)
		draw_line(Vector2(rect.position.x + 12, rect.end.y), Vector2(rect.position.x, rect.end.y), col, w)


func _draw_dashed_line(a: Vector2, b: Vector2, col: Color, dash: float, gap: float, width: float) -> void:
	var dist: float = a.distance_to(b)
	var dir: Vector2 = (b - a).normalized()
	var d: float = 0.0
	while d < dist:
		var end_d: float = minf(d + dash, dist)
		draw_line(a + dir * d, a + dir * end_d, col, width)
		d += dash + gap
