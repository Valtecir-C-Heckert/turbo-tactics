class_name TrackArena3D
extends Control

## Arena 2.5D em 3D real (câmera isométrica estilo TFT) com pista de corrida modelada,
## zebras 3D, barreiras de pneus, Pit Lane 3D, carros articulados (CarModel3D) e raycast drag-and-drop.

signal unit_selected(uid: String)
signal unit_moved_to_grid(uid: String, col: int, row: int)
signal unit_moved_to_bench(uid: String, bench_idx: int)
signal unit_quick_toggled(uid: String)
signal unit_sold(uid: String)

# Espaço lógico compatível com GameEngine (1 célula = 90 x 75 unidades lógicas = 1.8m x 1.5m em 3D)
const PX_TO_3D: float = 1.0 / 50.0
var cell_size: Vector2 = Vector2(90.0, 75.0)
var grid_origin: Vector2 = Vector2(-360.0, -150.0) # Centro do grid em (0, 0)
var track_rect: Rect2 = Rect2(-385.0, -172.0, 770.0, 344.0)

var engine_ref = null

var sub_container: SubViewportContainer
var sub_viewport: SubViewport
var world_root: Node3D
var camera: Camera3D
var overlay: Control

# Nós 3D dinâmicos
var units_root: Node3D
var vfx_root: Node3D
var grid_highlights: Array[MeshInstance3D] = []
var bench_highlights: Array[MeshInstance3D] = []
var sell_highlight: MeshInstance3D
var unit_models: Dictionary = {} # uid -> {node: CarModel3D, bp_id: String, star: int, last_pos: Vector2}
var drag_ghost: CarModel3D = null

# Interação 3D via raycast
var hover_cell: Vector2i = Vector2i(-1, -1)
var hover_bench: int = -1
var hover_sell: bool = false
var dragging_unit = null
var drag_world_3d: Vector3 = Vector3.ZERO
var drag_start_time: int = 0
var last_click_uid: String = ""
var last_click_time: int = 0

# Posições 3D dos 8 boxes da Pit Lane + área de venda
const BENCH_Z: float = 4.95
var bench_centers_3d: Array[Vector3] = []
var sell_center_3d: Vector3 = Vector3(7.1, 0.0, BENCH_Z)

# Materiais reutilizáveis para destaques do grid
var mat_hl_idle_player: StandardMaterial3D
var mat_hl_idle_enemy: StandardMaterial3D
var mat_hl_valid: StandardMaterial3D
var mat_hl_hover: StandardMaterial3D
var mat_hl_sell_idle: StandardMaterial3D
var mat_hl_sell_hover: StandardMaterial3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_viewport_and_scene()
	_build_racetrack_3d()
	_build_overlay()


func _make_mat(col: Color, metallic: float = 0.1, roughness: float = 0.65, emission: float = 0.0, alpha: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _build_viewport_and_scene() -> void:
	sub_container = SubViewportContainer.new()
	sub_container.stretch = true
	sub_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	sub_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub_container)

	sub_viewport = SubViewport.new()
	sub_viewport.msaa_3d = Viewport.MSAA_4X
	sub_viewport.own_world_3d = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub_container.add_child(sub_viewport)

	world_root = Node3D.new()
	sub_viewport.add_child(world_root)

	# Câmera 2.5D isométrica inclinada estilo TFT!
	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.5
	camera.far = 120.0
	camera.position = Vector3(0.0, 12.8, 12.4)
	world_root.add_child(camera)
	camera.look_at(Vector3(0.0, 0.0, 0.9), Vector3.UP)

	# Iluminação de estádio / autódromo com sombras reais 3D
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.45
	sun.light_color = Color("#fff7ed")
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	world_root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.45
	fill.light_color = Color("#bae6fd")
	fill.rotation_degrees = Vector3(-35.0, 145.0, 0.0)
	world_root.add_child(fill)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0c1410")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cbd5e1")
	env.ambient_light_energy = 0.55
	env_node.environment = env
	world_root.add_child(env_node)

	units_root = Node3D.new()
	world_root.add_child(units_root)

	vfx_root = Node3D.new()
	world_root.add_child(vfx_root)


func _add_3d_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: StandardMaterial3D, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_racetrack_3d() -> void:
	var track_root := Node3D.new()
	world_root.add_child(track_root)

	# Materiais da pista
	var mat_grass_a := _make_mat(Color("#14261b"), 0.0, 0.95)
	var mat_grass_b := _make_mat(Color("#193022"), 0.0, 0.95)
	var mat_asphalt := _make_mat(Color("#222730"), 0.08, 0.78)
	var mat_asphalt_dark := _make_mat(Color("#1b2028"), 0.06, 0.82)
	var mat_red := _make_mat(Color("#dc2626"), 0.1, 0.55)
	var mat_white := _make_mat(Color("#f1f5f9"), 0.1, 0.55)
	var mat_black := _make_mat(Color("#0b0f16"), 0.05, 0.85)
	var mat_wall := _make_mat(Color("#475569"), 0.35, 0.55)
	var mat_rail := _make_mat(Color("#cbd5e1"), 0.75, 0.3)

	mat_hl_idle_player = _make_mat(Color("#38bdf8", 0.14), 0.0, 0.5, 0.4, true)
	mat_hl_idle_enemy = _make_mat(Color("#fb7185", 0.10), 0.0, 0.5, 0.25, true)
	mat_hl_valid = _make_mat(Color("#38bdf8", 0.26), 0.0, 0.4, 0.9, true)
	mat_hl_hover = _make_mat(Color("#38bdf8", 0.52), 0.0, 0.3, 1.8, true)
	mat_hl_sell_idle = _make_mat(Color("#ef4444", 0.22), 0.0, 0.5, 0.5, true)
	mat_hl_sell_hover = _make_mat(Color("#ef4444", 0.58), 0.0, 0.3, 1.8, true)

	# 1. Gramado de autódromo em faixas
	for i in range(-10, 11):
		var m := mat_grass_a if (i % 2 == 0) else mat_grass_b
		_add_3d_box(track_root, Vector3(2.2, 0.2, 30.0), Vector3(i * 2.2, -0.22, 1.0), m, false)

	# 2. Asfalto principal da pista (16.4m x 7.0m)
	_add_3d_box(track_root, Vector3(16.6, 0.18, 7.2), Vector3(0.0, -0.09, 0.0), mat_asphalt, false)
	# Faixa de borracha mais escura nas raias
	_add_3d_box(track_root, Vector3(16.2, 0.01, 5.8), Vector3(0.0, 0.005, 0.0), mat_asphalt_dark, false)

	# 3. Zebras 3D elevadas (vermelho e branco) nas bordas superior e inferior
	var curb_seg: float = 0.82
	var start_x: float = -8.2
	for i in range(20):
		var cm := mat_red if (i % 2 == 0) else mat_white
		var cx: float = start_x + (i + 0.5) * curb_seg
		_add_3d_box(track_root, Vector3(curb_seg, 0.10, 0.36), Vector3(cx, 0.04, -3.62), cm, true)
		_add_3d_box(track_root, Vector3(curb_seg, 0.10, 0.36), Vector3(cx, 0.04, 3.62), cm, true)

	# 4. Barreira de pneus 3D + Guardrail metálico na borda superior da pista
	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = 0.26
	tire_mesh.bottom_radius = 0.26
	tire_mesh.height = 0.38
	tire_mesh.radial_segments = 12
	for i in range(28):
		var tx: float = -8.1 + i * 0.60
		var tm := MeshInstance3D.new()
		tm.mesh = tire_mesh
		tm.position = Vector3(tx, 0.19, -4.35)
		tm.material_override = mat_black if (i % 4 != 0) else mat_red
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		track_root.add_child(tm)
	_add_3d_box(track_root, Vector3(17.2, 0.22, 0.12), Vector3(0.0, 0.32, -4.72), mat_rail, true)

	# Postes de iluminação do autódromo (fundo)
	for px in [-6.5, 0.0, 6.5]:
		_add_3d_box(track_root, Vector3(0.14, 2.2, 0.14), Vector3(px, 1.1, -5.0), mat_wall, true)
		_add_3d_box(track_root, Vector3(0.7, 0.12, 0.26), Vector3(px, 2.2, -4.75), _make_mat(Color("#fef9c3"), 0.0, 0.2, 2.5), false)

	# 5. Linhas tracejadas das 4 raias
	for r in range(1, GameData.GRID_ROWS):
		var lz: float = (grid_origin.y + r * cell_size.y) * PX_TO_3D
		for seg in range(14):
			var lx: float = -7.2 + seg * 1.1
			_add_3d_box(track_root, Vector3(0.55, 0.015, 0.05), Vector3(lx, 0.01, lz), _make_mat(Color(1, 1, 1, 0.28), 0.0, 0.5, 0.0, true), false)

	# 6. Linha de Chegada Quadriculada 3D no centro (x = 0)
	var sq: float = 0.34
	var rows_chk: int = int(6.8 / sq)
	for r_i in range(rows_chk):
		var cz: float = -3.4 + (r_i + 0.5) * sq
		for c_i in range(2):
			var cm := mat_white if ((r_i + c_i) % 2 == 0) else mat_black
			_add_3d_box(track_root, Vector3(sq, 0.018, sq), Vector3((c_i - 0.5) * sq, 0.012, cz), cm, false)

	# 7. Caixas de Largada 3D (8 colunas x 4 raias)
	grid_highlights.clear()
	for row in range(GameData.GRID_ROWS):
		for col in range(GameData.GRID_COLS):
			var wpos: Vector3 = logical_to_3d(cell_to_world(col, row))
			var is_player: bool = col <= GameData.PLAYER_MAX_COL
			var hl := _add_3d_box(
				track_root,
				Vector3(cell_size.x * PX_TO_3D * 0.84, 0.016, cell_size.y * PX_TO_3D * 0.78),
				Vector3(wpos.x, 0.014, wpos.z),
				mat_hl_idle_player if is_player else mat_hl_idle_enemy,
				false
			)
			grid_highlights.append(hl)

	# 8. Muro do Box (Pit Wall) + Pit Lane 3D (8 Boxes + Área de Venda)
	_add_3d_box(track_root, Vector3(16.8, 0.36, 0.24), Vector3(0.0, 0.18, 4.02), mat_wall, true)
	_add_3d_box(track_root, Vector3(16.8, 0.14, 1.95), Vector3(0.0, -0.07, BENCH_Z), mat_asphalt_dark, false)

	bench_centers_3d.clear()
	bench_highlights.clear()
	var bay_w: float = 1.62
	var start_bx: float = -7.35
	for i in range(GameData.BENCH_SIZE):
		var bx: float = start_bx + (i + 0.5) * (bay_w + 0.12)
		var bpos := Vector3(bx, 0.0, BENCH_Z)
		bench_centers_3d.append(bpos)
		var bhl := _add_3d_box(track_root, Vector3(bay_w, 0.02, 1.38), Vector3(bx, 0.012, BENCH_Z), mat_hl_idle_player, false)
		bench_highlights.append(bhl)

	sell_center_3d = Vector3(7.15, 0.0, BENCH_Z)
	sell_highlight = _add_3d_box(track_root, Vector3(1.85, 0.02, 1.38), Vector3(sell_center_3d.x, 0.014, BENCH_Z), mat_hl_sell_idle, false)


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)


# ================= CONVERSÕES DE COORDENADAS =================

func cell_to_world(col: int, row: int) -> Vector2:
	return Vector2(
		grid_origin.x + (col + 0.5) * cell_size.x,
		grid_origin.y + (row + 0.5) * cell_size.y
	)


func logical_to_3d(pos2d: Vector2) -> Vector3:
	return Vector3(pos2d.x * PX_TO_3D, 0.0, pos2d.y * PX_TO_3D)


func world3d_to_logical(pos3d: Vector3) -> Vector2:
	return Vector2(pos3d.x / PX_TO_3D, pos3d.z / PX_TO_3D)


func _screen_to_ground_3d(screen_pos: Vector2) -> Vector3:
	var vp_size: Vector2 = sub_viewport.size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0 or size.x <= 1.0 or size.y <= 1.0:
		return Vector3.ZERO
	var vp_pos := Vector2(screen_pos.x * (vp_size.x / size.x), screen_pos.y * (vp_size.y / size.y))
	var ray_orig: Vector3 = camera.project_ray_origin(vp_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(vp_pos)
	var plane := Plane(Vector3.UP, 0.0)
	var hit = plane.intersects_ray(ray_orig, ray_dir)
	if hit == null:
		return Vector3.ZERO
	return hit


func _project_3d_to_screen(pos3d: Vector3) -> Vector2:
	var vp_pos: Vector2 = camera.unproject_position(pos3d)
	var vp_size: Vector2 = sub_viewport.size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return vp_pos
	return Vector2(vp_pos.x * (size.x / vp_size.x), vp_pos.y * (size.y / vp_size.y))


func _world3d_to_cell(p3: Vector3) -> Vector2i:
	var p2: Vector2 = world3d_to_logical(p3)
	var rel: Vector2 = p2 - grid_origin
	var c: int = int(floorf(rel.x / cell_size.x))
	var r: int = int(floorf(rel.y / cell_size.y))
	if c >= 0 and c < GameData.GRID_COLS and r >= 0 and r < GameData.GRID_ROWS:
		return Vector2i(c, r)
	return Vector2i(-1, -1)


func _world3d_to_bench(p3: Vector3) -> int:
	if absf(p3.z - BENCH_Z) > 0.85:
		return -1
	for i in range(bench_centers_3d.size()):
		if absf(p3.x - bench_centers_3d[i].x) <= 0.85:
			return i
	return -1


func _is_over_sell_3d(p3: Vector3) -> bool:
	return absf(p3.z - BENCH_Z) <= 0.85 and absf(p3.x - sell_center_3d.x) <= 1.0


# ================= INPUT 3D (DRAG & CLICK) =================

func _gui_input(event: InputEvent) -> void:
	if engine_ref == null:
		return

	if event is InputEventMouseMotion:
		var p3: Vector3 = _screen_to_ground_3d(event.position)
		hover_cell = _world3d_to_cell(p3)
		hover_bench = _world3d_to_bench(p3)
		hover_sell = _is_over_sell_3d(p3)
		if dragging_unit != null:
			drag_world_3d = p3

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p3: Vector3 = _screen_to_ground_3d(event.position)
		if event.pressed:
			_handle_pointer_down(p3)
		else:
			_handle_pointer_up(p3)


func _handle_pointer_down(p3: Vector3) -> void:
	var now: int = Time.get_ticks_msec()

	var b_idx: int = _world3d_to_bench(p3)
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
			_start_drag(u, p3, now)
		return

	if engine_ref.phase == "prep":
		var cell: Vector2i = _world3d_to_cell(p3)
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
					_start_drag(u, p3, now)
				return
	elif engine_ref.phase == "combat":
		var p2: Vector2 = world3d_to_logical(p3)
		var best = null
		var best_d: float = 44.0
		for u in engine_ref.combat_units:
			if not u["alive"]:
				continue
			var d: float = u["pos"].distance_to(p2)
			if d < best_d:
				best_d = d
				best = u
		if best != null:
			unit_selected.emit(best["uid"])


func _start_drag(u: Dictionary, p3: Vector3, now: int) -> void:
	dragging_unit = u
	drag_world_3d = p3
	drag_start_time = now
	if drag_ghost != null:
		drag_ghost.queue_free()
	var bp: Dictionary = engine_ref.blueprints[u["blueprint_id"]]
	drag_ghost = CarModel3D.create_for_blueprint(bp, u["star"])
	units_root.add_child(drag_ghost)


func _handle_pointer_up(p3: Vector3) -> void:
	if dragging_unit == null:
		return
	var u = dragging_unit
	dragging_unit = null
	if drag_ghost != null:
		drag_ghost.queue_free()
		drag_ghost = null

	if Time.get_ticks_msec() - drag_start_time < 120:
		return

	if _is_over_sell_3d(p3):
		unit_sold.emit(u["uid"])
		return

	var b_idx: int = _world3d_to_bench(p3)
	if b_idx != -1:
		unit_moved_to_bench.emit(u["uid"], b_idx)
		return

	var cell: Vector2i = _world3d_to_cell(p3)
	if cell.x >= 0 and cell.x <= GameData.PLAYER_MAX_COL and cell.y >= 0:
		unit_moved_to_grid.emit(u["uid"], cell.x, cell.y)


# ================= SINCRONIZAÇÃO 3D A CADA FRAME =================

func sync_3d_scene(dt: float) -> void:
	if engine_ref == null:
		return

	# 1. Atualiza destaques das células do grid e Pit Lane
	var is_prep: bool = engine_ref.phase == "prep"
	var is_dragging: bool = dragging_unit != null
	for row in range(GameData.GRID_ROWS):
		for col in range(GameData.GRID_COLS):
			var idx: int = row * GameData.GRID_COLS + col
			var hl: MeshInstance3D = grid_highlights[idx]
			var is_player: bool = col <= GameData.PLAYER_MAX_COL
			var is_hov: bool = (hover_cell.x == col and hover_cell.y == row)
			if is_hov and is_dragging and is_prep and is_player:
				hl.material_override = mat_hl_hover
			elif is_dragging and is_prep and is_player:
				hl.material_override = mat_hl_valid
			else:
				hl.material_override = mat_hl_idle_player if is_player else mat_hl_idle_enemy

	for i in range(bench_highlights.size()):
		var bh: MeshInstance3D = bench_highlights[i]
		if hover_bench == i and is_dragging:
			bh.material_override = mat_hl_hover
		elif hover_bench == i:
			bh.material_override = mat_hl_valid
		else:
			bh.material_override = mat_hl_idle_player

	sell_highlight.material_override = mat_hl_sell_hover if (hover_sell and is_dragging) else mat_hl_sell_idle

	# 2. Sincroniza modelos 3D dos carros na pista e na Pit Lane
	var active_uids: Dictionary = {}

	var track_units: Array = []
	if engine_ref.phase == "combat" or engine_ref.phase == "round_end":
		for u in engine_ref.combat_units:
			if u["alive"]:
				track_units.append(u)
	else:
		track_units.append_array(engine_ref.enemy_board)
		track_units.append_array(engine_ref.player_board)

	for u in track_units:
		if is_dragging and dragging_unit["uid"] == u["uid"]:
			continue
		var uid: String = u["uid"]
		active_uids[uid] = true
		var model: CarModel3D = _ensure_car_model(u)
		var target_3d: Vector3 = logical_to_3d(u["pos"])
		var prev_pos: Vector2 = unit_models[uid]["last_pos"]
		var moving: bool = prev_pos.distance_to(u["pos"]) > 0.35
		unit_models[uid]["last_pos"] = u["pos"]

		model.position = target_3d
		# Em 3D (Godot): rotação Y = -angle2D para frente +X apontar corretamente em XZ!
		model.rotation.y = -u["angle"]
		model.sync_visual_state(
			dt,
			moving,
			u["boost_timer"] > 0.0,
			u["shield"] > 0.0,
			u["stun_timer"] > 0.0,
			u["hit_flash"],
			u["jump_height"]
		)

	for i in range(GameData.BENCH_SIZE):
		var bu = engine_ref.bench[i]
		if bu == null:
			continue
		if is_dragging and dragging_unit["uid"] == bu["uid"]:
			continue
		var uid: String = bu["uid"]
		active_uids[uid] = true
		var model: CarModel3D = _ensure_car_model(bu)
		model.position = bench_centers_3d[i]
		model.rotation.y = 0.25
		model.sync_visual_state(dt, false, false, false, false, 0.0, 0.0)

	# Remove modelos de carros vendidos/eliminados
	var to_remove: Array = []
	for uid in unit_models.keys():
		if not active_uids.has(uid):
			to_remove.append(uid)
	for uid in to_remove:
		unit_models[uid]["node"].queue_free()
		unit_models.erase(uid)

	# Atualiza fantasma 3D do carro sendo arrastado
	if drag_ghost != null:
		drag_ghost.position = Vector3(drag_world_3d.x, 0.75, drag_world_3d.z)
		drag_ghost.rotation.y = 0.0

	# 3. Reconstrói VFX 3D leves (hazards, projéteis, ondas, gancho, partículas)
	_rebuild_vfx_3d()

	# 4. Redesenha overlay 2D (barras de HP/Nitro projetadas acima de cada carro 3D)
	overlay.queue_redraw()


func _ensure_car_model(u: Dictionary) -> CarModel3D:
	var uid: String = u["uid"]
	if unit_models.has(uid):
		var entry: Dictionary = unit_models[uid]
		if entry["star"] == u["star"] and entry["bp_id"] == u["blueprint_id"]:
			return entry["node"]
		entry["node"].queue_free()

	var bp: Dictionary = engine_ref.blueprints[u["blueprint_id"]]
	var model := CarModel3D.create_for_blueprint(bp, u["star"])
	units_root.add_child(model)
	unit_models[uid] = {
		"node": model,
		"bp_id": u["blueprint_id"],
		"star": u["star"],
		"last_pos": u["pos"],
	}
	return model


func _rebuild_vfx_3d() -> void:
	for child in vfx_root.get_children():
		child.queue_free()

	# Zonas de efeito na pista (Óleo, Fogo, Pit-Stop, Fumaça)
	for hz in engine_ref.hazards:
		var p3: Vector3 = logical_to_3d(hz["pos"])
		var rad3: float = hz["radius"] * PX_TO_3D
		var col: Color
		var em: float = 0.6
		match hz["type"]:
			"oil":
				col = Color(0.06, 0.04, 0.12, 0.85)
				em = 0.2
			"fire":
				col = Color("#f97316", 0.65)
				em = 2.0
			"pit_stop":
				col = Color("#22c55e", 0.45)
				em = 1.6
			_:
				col = Color("#cbd5e1", 0.32)
				em = 0.3

		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = rad3
		cyl.bottom_radius = rad3
		cyl.height = 0.04
		cyl.radial_segments = 20
		mi.mesh = cyl
		mi.position = Vector3(p3.x, 0.025, p3.z)
		mi.material_override = _make_mat(col, 0.1, 0.3, em, true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(mi)

	# Projéteis 3D brilhantes
	for prj in engine_ref.projectiles:
		var p3: Vector3 = logical_to_3d(prj["pos"])
		var mi := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = prj["radius"] * PX_TO_3D * 1.4
		sph.height = sph.radius * 2.0
		mi.mesh = sph
		mi.position = Vector3(p3.x, 0.38, p3.z)
		mi.material_override = _make_mat(prj["color"], 0.0, 0.2, 2.8)
		vfx_root.add_child(mi)

	# Corrente 3D do Gancho de Reboque!
	for hk in engine_ref.hook_lines:
		var a3: Vector3 = logical_to_3d(hk["from"]) + Vector3(0, 0.42, 0)
		var b3: Vector3 = logical_to_3d(hk["to"]) + Vector3(0, 0.42, 0)
		var dist: float = a3.distance_to(b3)
		if dist > 0.05:
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(dist, 0.08, 0.08)
			mi.mesh = box
			mi.position = (a3 + b3) * 0.5
			mi.rotation.y = -atan2(b3.z - a3.z, b3.x - a3.x)
			mi.material_override = _make_mat(Color("#facc15"), 0.5, 0.2, 2.0)
			vfx_root.add_child(mi)

	# Partículas 3D
	for pt in engine_ref.particles:
		var p3: Vector3 = logical_to_3d(pt["pos"])
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		var s: float = pt["size"] * PX_TO_3D * 1.6
		box.size = Vector3(s, s, s)
		mi.mesh = box
		mi.position = Vector3(p3.x, 0.28 + (1.0 - pt["alpha"]) * 0.6, p3.z)
		mi.material_override = _make_mat(Color(pt["color"], pt["alpha"]), 0.0, 0.3, 2.0, true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(mi)


# ================= OVERLAY 2D PROJETADO (BARRAS HP/NITRO E TEXTOS) =================

func _draw_overlay() -> void:
	if engine_ref == null:
		return

	# Rótulos discretos dos Boxes na Pit Lane
	for i in range(bench_centers_3d.size()):
		var scr: Vector2 = _project_3d_to_screen(bench_centers_3d[i] + Vector3(0, 0.05, 0.52))
		var bu = engine_ref.bench[i]
		if bu == null:
			overlay.draw_string(ThemeDB.fallback_font, scr + Vector2(-24, 4), "BOX %d" % (i + 1), HORIZONTAL_ALIGNMENT_CENTER, 48, 10, Color("#64748b"))
		else:
			var bp: Dictionary = engine_ref.blueprints[bu["blueprint_id"]]
			var st_txt: String = "★".repeat(bu["star"])
			var st_col := Color("#facc15") if bu["star"] == 3 else (Color("#38bdf8") if bu["star"] == 2 else Color("#e2e8f0"))
			var top_scr: Vector2 = _project_3d_to_screen(bench_centers_3d[i] + Vector3(0, 0.85, 0))
			overlay.draw_string(ThemeDB.fallback_font, top_scr + Vector2(-24, 0), st_txt, HORIZONTAL_ALIGNMENT_CENTER, 48, 11, st_col)
			overlay.draw_string(ThemeDB.fallback_font, scr + Vector2(-36, 6), bp["name"], HORIZONTAL_ALIGNMENT_CENTER, 72, 10, Color("#e2e8f0"))

	var sell_scr: Vector2 = _project_3d_to_screen(sell_center_3d + Vector3(0, 0.05, 0))
	overlay.draw_string(ThemeDB.fallback_font, sell_scr + Vector2(-32, 4), "VENDER", HORIZONTAL_ALIGNMENT_CENTER, 64, 12, Color("#fca5a5"))

	# Barras de Vida / Escudo / Nitro projetadas sobre cada carro 3D na pista
	var track_units: Array = []
	if engine_ref.phase == "combat" or engine_ref.phase == "round_end":
		for u in engine_ref.combat_units:
			if u["alive"]:
				track_units.append(u)
	else:
		track_units.append_array(engine_ref.enemy_board)
		track_units.append_array(engine_ref.player_board)

	for u in track_units:
		if dragging_unit != null and dragging_unit["uid"] == u["uid"]:
			continue
		var p3: Vector3 = logical_to_3d(u["pos"]) + Vector3(0, 0.95 + u["jump_height"] * 2.2, 0)
		var scr: Vector2 = _project_3d_to_screen(p3)
		var bar_w: float = 48.0
		var bar_h: float = 5.5
		var bx: float = scr.x - bar_w * 0.5
		var by: float = scr.y - 10.0

		if engine_ref.selected_uid == u["uid"]:
			overlay.draw_rect(Rect2(bx - 3, by - 3, bar_w + 6, bar_h + 10), Color("#facc15"), false, 1.5)

		overlay.draw_rect(Rect2(bx - 1, by - 1, bar_w + 2, bar_h + 5), Color(0.04, 0.06, 0.1, 0.88), true)
		var hp_r: float = clampf(u["hp"] / maxf(1.0, u["max_hp"]), 0.0, 1.0)
		overlay.draw_rect(Rect2(bx, by, bar_w * hp_r, bar_h), Color("#22c55e") if u["owner"] == "player" else Color("#ef4444"), true)

		if u["shield"] > 0.0:
			var sh_r: float = clampf(u["shield"] / maxf(1.0, u["max_hp"]), 0.0, 1.0)
			overlay.draw_rect(Rect2(bx, by, bar_w * sh_r, 2.5), Color("#e0f2fe"), true)

		var m_r: float = clampf(u["mana"] / maxf(1.0, u["max_mana"]), 0.0, 1.0)
		overlay.draw_rect(Rect2(bx, by + bar_h + 1, bar_w * m_r, 2.5), Color("#38bdf8"), true)

		var st_txt: String = "★".repeat(u["star"])
		var st_col := Color("#facc15") if u["star"] == 3 else (Color("#38bdf8") if u["star"] == 2 else Color("#e2e8f0"))
		overlay.draw_string(ThemeDB.fallback_font, Vector2(bx, by - 3), st_txt, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 10, st_col)

	# Textos flutuantes de dano/habilidade projetados no 3D
	for ft in engine_ref.floating_texts:
		var p3: Vector3 = logical_to_3d(ft["pos"]) + Vector3(0, 1.25, 0)
		var scr: Vector2 = _project_3d_to_screen(p3)
		var a: float = clampf((ft["life"] / ft["max_life"]) * 1.6, 0.0, 1.0)
		overlay.draw_string(ThemeDB.fallback_font, scr + Vector2(-42, 0), ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 84, ft["size"], Color(ft["color"], a))
