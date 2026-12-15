class_name TrackArena3D
extends Control

## Arena 2.5D estilo TFT: Grid HEXAGONAL 7x6 em 3D real sobre pista de corrida,
## com zebras 3D, barreiras de pneus, Pit Lane 3D, VFX 3D elaborados de habilidades e hover tooltip.

signal unit_selected(uid: String)
signal unit_hovered(unit: Variant, screen_pos: Vector2)
signal unit_moved_to_grid(uid: String, col: int, row: int)
signal unit_moved_to_bench(uid: String, bench_idx: int)
signal unit_quick_toggled(uid: String)
signal unit_sold(uid: String)

# Geometria hexagonal pointy-top (odd-r offset, 7x6 igual TFT!)
# 1 unidade 3D = 50 unidades lógicas do GameEngine
const PX_TO_3D: float = 1.0 / 50.0
const HEX_RADIUS_3D: float = 0.96
const HEX_W_3D: float = 1.7320508 * HEX_RADIUS_3D # sqrt(3) * r
const HEX_ROW_STEP_3D: float = 1.5 * HEX_RADIUS_3D

var cell_size: Vector2 = Vector2(HEX_W_3D / PX_TO_3D, HEX_ROW_STEP_3D / PX_TO_3D)
var track_rect: Rect2 = Rect2(-360.0, -240.0, 720.0, 480.0)

var engine_ref = null

var sub_container: SubViewportContainer
var sub_viewport: SubViewport
var world_root: Node3D
var camera: Camera3D
var overlay: Control

var units_root: Node3D
var vfx_root: Node3D
var hex_rim_meshes: Array[MeshInstance3D] = []
var hex_centers_3d: Array[Vector3] = [] # row * GRID_COLS + col
var bench_highlights: Array[MeshInstance3D] = []
var sell_highlight: MeshInstance3D
var unit_models: Dictionary = {}
var drag_ghost: CarModel3D = null

var hover_cell: Vector2i = Vector2i(-1, -1)
var hover_bench: int = -1
var hover_sell: bool = false
var dragging_unit = null
var drag_world_3d: Vector3 = Vector3.ZERO
var drag_start_time: int = 0
var last_click_uid: String = ""
var last_click_time: int = 0
var _vfx_clock: float = 0.0
var _shake_trauma: float = 0.0
var _crowd_cheer_timer: float = 0.0
var _cam_base_pos: Vector3 = Vector3(0.0, 14.5, 13.8)
var _cam_target: Vector3 = Vector3(0.0, 0.0, 0.7)

var gantry_lights: Array[MeshInstance3D] = []
var crowd_nodes: Array[Dictionary] = [] # {node: MeshInstance3D, base_y: float, phase: float}
var mat_light_red: StandardMaterial3D
var mat_light_green: StandardMaterial3D

const BENCH_Z: float = 5.85
var bench_centers_3d: Array[Vector3] = []
var sell_center_3d: Vector3 = Vector3(6.95, 0.0, BENCH_Z)

# Materiais dos hexágonos
var mat_hex_player: StandardMaterial3D
var mat_hex_enemy: StandardMaterial3D
var mat_hex_valid: StandardMaterial3D
var mat_hex_hover: StandardMaterial3D
var mat_hl_sell_idle: StandardMaterial3D
var mat_hl_sell_hover: StandardMaterial3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_viewport_and_scene()
	_build_hex_racetrack_3d()
	_build_overlay()


func _make_mat(col: Color, metallic: float = 0.1, roughness: float = 0.6, emission: float = 0.0, alpha: bool = false) -> StandardMaterial3D:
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

	# Câmera 2.5D isométrica TFT olhando para o tabuleiro hexagonal 7x6 + Pit Lane
	camera = Camera3D.new()
	camera.fov = 39.0
	camera.near = 0.5
	camera.far = 120.0
	camera.position = Vector3(0.0, 14.5, 13.8)
	world_root.add_child(camera)
	camera.look_at(Vector3(0.0, 0.0, 0.7), Vector3.UP)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.45
	sun.light_color = Color("#fff7ed")
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-52.0, -25.0, 0.0)
	world_root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.5
	fill.light_color = Color("#bae6fd")
	fill.rotation_degrees = Vector3(-35.0, 150.0, 0.0)
	world_root.add_child(fill)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0a120e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cbd5e1")
	env.ambient_light_energy = 0.58
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.25
	env.glow_hdr_threshold = 0.88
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


func _build_hex_racetrack_3d() -> void:
	var track_root := Node3D.new()
	world_root.add_child(track_root)

	var mat_grass_a := _make_mat(Color("#13261a"), 0.0, 0.95)
	var mat_grass_b := _make_mat(Color("#183021"), 0.0, 0.95)
	var mat_asphalt := _make_mat(Color("#1e232c"), 0.08, 0.80)
	var mat_hex_fill := _make_mat(Color("#252c38"), 0.12, 0.72)
	var mat_red := _make_mat(Color("#dc2626"), 0.1, 0.55)
	var mat_white := _make_mat(Color("#f1f5f9"), 0.1, 0.55)
	var mat_black := _make_mat(Color("#0b0f16"), 0.05, 0.85)
	var mat_wall := _make_mat(Color("#475569"), 0.35, 0.55)
	var mat_rail := _make_mat(Color("#cbd5e1"), 0.75, 0.3)

	mat_hex_player = _make_mat(Color("#38bdf8", 0.55), 0.2, 0.35, 0.7, true)
	mat_hex_enemy = _make_mat(Color("#fb7185", 0.42), 0.2, 0.35, 0.45, true)
	mat_hex_valid = _make_mat(Color("#38bdf8", 0.82), 0.1, 0.3, 1.3, true)
	mat_hex_hover = _make_mat(Color("#facc15", 0.95), 0.1, 0.2, 2.2, true)
	mat_hl_sell_idle = _make_mat(Color("#ef4444", 0.24), 0.0, 0.5, 0.5, true)
	mat_hl_sell_hover = _make_mat(Color("#ef4444", 0.65), 0.0, 0.3, 1.8, true)

	# 1. Gramado de autódromo em faixas
	for i in range(-10, 11):
		var m := mat_grass_a if (i % 2 == 0) else mat_grass_b
		_add_3d_box(track_root, Vector3(2.2, 0.2, 34.0), Vector3(i * 2.2, -0.22, 1.0), m, false)

	# 2. Asfalto principal da pista (envolve todo o grid hexagonal 7x6)
	_add_3d_box(track_root, Vector3(15.8, 0.18, 10.2), Vector3(0.0, -0.09, 0.0), mat_asphalt, false)

	# 3. Zebras 3D elevadas nas laterais esquerda e direita da pista
	var curb_seg: float = 0.85
	for i in range(12):
		var cm := mat_red if (i % 2 == 0) else mat_white
		var cz: float = -5.1 + (i + 0.5) * curb_seg
		_add_3d_box(track_root, Vector3(0.38, 0.11, curb_seg), Vector3(-7.9, 0.04, cz), cm, true)
		_add_3d_box(track_root, Vector3(0.38, 0.11, curb_seg), Vector3(7.9, 0.04, cz), cm, true)

	# 4. Barreira de pneus 3D + Guardrail + Postes no fundo (topo da pista)
	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = 0.26
	tire_mesh.bottom_radius = 0.26
	tire_mesh.height = 0.38
	tire_mesh.radial_segments = 12
	for i in range(26):
		var tx: float = -7.6 + i * 0.61
		var tm := MeshInstance3D.new()
		tm.mesh = tire_mesh
		tm.position = Vector3(tx, 0.19, -5.55)
		tm.material_override = mat_black if (i % 4 != 0) else mat_red
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		track_root.add_child(tm)
	_add_3d_box(track_root, Vector3(16.6, 0.22, 0.14), Vector3(0.0, 0.32, -5.92), mat_rail, true)

	for px in [-6.4, 0.0, 6.4]:
		_add_3d_box(track_root, Vector3(0.14, 2.3, 0.14), Vector3(px, 1.15, -6.2), mat_wall, true)
		_add_3d_box(track_root, Vector3(0.75, 0.12, 0.26), Vector3(px, 2.3, -5.95), _make_mat(Color("#fef9c3"), 0.0, 0.2, 2.5), false)

	# 4B. Pórtico de Largada F1 com 5 luzes (vermelho na preparação -> verde na largada!)
	mat_light_red = _make_mat(Color("#ef4444"), 0.1, 0.2, 2.8)
	mat_light_green = _make_mat(Color("#22c55e"), 0.1, 0.2, 3.2)
	_add_3d_box(track_root, Vector3(0.22, 2.6, 0.22), Vector3(-8.25, 1.3, 0.0), mat_wall, true)
	_add_3d_box(track_root, Vector3(0.22, 2.6, 0.22), Vector3(8.25, 1.3, 0.0), mat_wall, true)
	_add_3d_box(track_root, Vector3(16.7, 0.26, 0.34), Vector3(0.0, 2.55, 0.0), _make_mat(Color("#0f172a"), 0.4, 0.4), true)
	gantry_lights.clear()
	for li in range(5):
		var lx: float = -2.0 + li * 1.0
		var light_box := _add_3d_box(track_root, Vector3(0.38, 0.22, 0.40), Vector3(lx, 2.48, 0.0), mat_light_red, false)
		gantry_lights.append(light_box)

	# 4C. Arquibancada 3D ao fundo com torcida colorida animada!
	var mat_stand := _make_mat(Color("#1e293b"), 0.2, 0.75)
	var crowd_colors: Array[Color] = [
		Color("#f43f5e"), Color("#38bdf8"), Color("#facc15"),
		Color("#22c55e"), Color("#f97316"), Color("#e2e8f0"),
	]
	crowd_nodes.clear()
	for tier in range(3):
		var tz: float = -7.0 - tier * 0.78
		var ty: float = 0.38 + tier * 0.46
		_add_3d_box(track_root, Vector3(15.2, 0.35, 0.74), Vector3(0.0, ty, tz), mat_stand, true)
		for si in range(16):
			var sx: float = -6.8 + si * 0.90 + randf_range(-0.15, 0.15)
			var col: Color = crowd_colors[(si + tier * 3) % crowd_colors.size()]
			var spec := _add_3d_box(track_root, Vector3(0.24, 0.34, 0.22), Vector3(sx, ty + 0.34, tz), _make_mat(col, 0.1, 0.6), false)
			crowd_nodes.append({"node": spec, "base_y": ty + 0.34, "phase": randf() * TAU})

	# 5. Linha de Chegada Quadriculada horizontal dividindo Adversário (rows 0-2) e Jogador (rows 3-5)!
	var sq: float = 0.36
	var cols_chk: int = int(15.0 / sq)
	for c_i in range(cols_chk):
		var cx: float = -7.5 + (c_i + 0.5) * sq
		for r_i in range(2):
			var cm := mat_white if ((r_i + c_i) % 2 == 0) else mat_black
			_add_3d_box(track_root, Vector3(sq, 0.015, sq), Vector3(cx, 0.008, (r_i - 0.5) * sq), cm, false)

	# 6. GRID HEXAGONAL 3D (7x6 igual TFT!)
	# Cada hexágono = aro externo brilhante (CylinderMesh 6 lados) + miolo escuro de asfalto elevado
	var hex_outer := CylinderMesh.new()
	hex_outer.top_radius = HEX_RADIUS_3D * 0.94
	hex_outer.bottom_radius = HEX_RADIUS_3D * 0.96
	hex_outer.height = 0.045
	hex_outer.radial_segments = 6

	var hex_inner := CylinderMesh.new()
	hex_inner.top_radius = HEX_RADIUS_3D * 0.84
	hex_inner.bottom_radius = HEX_RADIUS_3D * 0.84
	hex_inner.height = 0.055
	hex_inner.radial_segments = 6

	hex_centers_3d.clear()
	hex_rim_meshes.clear()
	var total_w: float = (GameData.GRID_COLS - 0.5) * HEX_W_3D
	var total_h: float = (GameData.GRID_ROWS - 1) * HEX_ROW_STEP_3D

	for row in range(GameData.GRID_ROWS):
		var is_player: bool = row >= GameData.PLAYER_MIN_ROW
		var row_offset_x: float = (HEX_W_3D * 0.5) if (row % 2 == 1) else 0.0
		var z_pos: float = -total_h * 0.5 + row * HEX_ROW_STEP_3D
		for col in range(GameData.GRID_COLS):
			var x_pos: float = -total_w * 0.5 + col * HEX_W_3D + row_offset_x
			var center := Vector3(x_pos, 0.0, z_pos)
			hex_centers_3d.append(center)

			var rim := MeshInstance3D.new()
			rim.mesh = hex_outer
			rim.position = Vector3(x_pos, 0.022, z_pos)
			rim.material_override = mat_hex_player if is_player else mat_hex_enemy
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			track_root.add_child(rim)
			hex_rim_meshes.append(rim)

			var inner := MeshInstance3D.new()
			inner.mesh = hex_inner
			inner.position = Vector3(x_pos, 0.025, z_pos)
			inner.material_override = mat_hex_fill
			inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			track_root.add_child(inner)

	# 7. Muro do Box + Pit Lane 3D (8 Boxes + Área de Venda) logo abaixo do grid
	_add_3d_box(track_root, Vector3(16.0, 0.34, 0.22), Vector3(0.0, 0.17, 5.02), mat_wall, true)
	_add_3d_box(track_root, Vector3(16.0, 0.14, 1.85), Vector3(0.0, -0.07, BENCH_Z), _make_mat(Color("#161b22"), 0.06, 0.85), false)

	bench_centers_3d.clear()
	bench_highlights.clear()
	var bay_w: float = 1.54
	var start_bx: float = -7.05
	for i in range(GameData.BENCH_SIZE):
		var bx: float = start_bx + (i + 0.5) * (bay_w + 0.12)
		bench_centers_3d.append(Vector3(bx, 0.0, BENCH_Z))
		var bhl := _add_3d_box(track_root, Vector3(bay_w, 0.025, 1.32), Vector3(bx, 0.015, BENCH_Z), mat_hex_player, false)
		bench_highlights.append(bhl)

	sell_center_3d = Vector3(6.95, 0.0, BENCH_Z)
	sell_highlight = _add_3d_box(track_root, Vector3(1.75, 0.025, 1.32), Vector3(sell_center_3d.x, 0.016, BENCH_Z), mat_hl_sell_idle, false)


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)


# ================= CONVERSÕES HEX <-> 3D =================

func cell_to_world(col: int, row: int) -> Vector2:
	var idx: int = row * GameData.GRID_COLS + col
	if idx >= 0 and idx < hex_centers_3d.size():
		var c3: Vector3 = hex_centers_3d[idx]
		return Vector2(c3.x / PX_TO_3D, c3.z / PX_TO_3D)
	return Vector2.ZERO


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


func _world3d_to_hex(p3: Vector3) -> Vector2i:
	var best_col: int = -1
	var best_row: int = -1
	var best_d: float = HEX_RADIUS_3D * 0.96
	for row in range(GameData.GRID_ROWS):
		for col in range(GameData.GRID_COLS):
			var c3: Vector3 = hex_centers_3d[row * GameData.GRID_COLS + col]
			var d: float = Vector2(p3.x - c3.x, p3.z - c3.z).length()
			if d < best_d:
				best_d = d
				best_col = col
				best_row = row
	return Vector2i(best_col, best_row)


func _world3d_to_bench(p3: Vector3) -> int:
	if absf(p3.z - BENCH_Z) > 0.85:
		return -1
	for i in range(bench_centers_3d.size()):
		if absf(p3.x - bench_centers_3d[i].x) <= 0.82:
			return i
	return -1


func _is_over_sell_3d(p3: Vector3) -> bool:
	return absf(p3.z - BENCH_Z) <= 0.85 and absf(p3.x - sell_center_3d.x) <= 0.95


# ================= INPUT 3D (HOVER + DRAG + CLICK) =================

func _gui_input(event: InputEvent) -> void:
	if engine_ref == null:
		return

	if event is InputEventMouseMotion:
		var p3: Vector3 = _screen_to_ground_3d(event.position)
		hover_cell = _world3d_to_hex(p3)
		hover_bench = _world3d_to_bench(p3)
		hover_sell = _is_over_sell_3d(p3)
		if dragging_unit != null:
			drag_world_3d = p3
			unit_hovered.emit(null, event.global_position)
		else:
			_emit_hover_unit(p3, event.global_position)

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p3: Vector3 = _screen_to_ground_3d(event.position)
		if event.pressed:
			_handle_pointer_down(p3)
		else:
			_handle_pointer_up(p3)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover_cell = Vector2i(-1, -1)
		hover_bench = -1
		hover_sell = false
		unit_hovered.emit(null, Vector2.ZERO)


func _emit_hover_unit(p3: Vector3, global_pos: Vector2) -> void:
	var b_idx: int = _world3d_to_bench(p3)
	if b_idx != -1 and engine_ref.bench[b_idx] != null:
		unit_hovered.emit(engine_ref.bench[b_idx], global_pos)
		return

	if engine_ref.phase == "prep":
		if hover_cell.x != -1:
			var u = engine_ref.get_board_unit_at(hover_cell.x, hover_cell.y)
			if u != null:
				unit_hovered.emit(u, global_pos)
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
			unit_hovered.emit(best, global_pos)
			return

	unit_hovered.emit(null, global_pos)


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
		var cell: Vector2i = _world3d_to_hex(p3)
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

	var cell: Vector2i = _world3d_to_hex(p3)
	if cell.x >= 0 and cell.x < GameData.GRID_COLS and cell.y >= GameData.PLAYER_MIN_ROW:
		unit_moved_to_grid.emit(u["uid"], cell.x, cell.y)


# ================= SINCRONIZAÇÃO 3D E VFX ELABORADOS =================

func add_camera_shake(intensity: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + intensity)


func trigger_crowd_cheer(intensity: float) -> void:
	_crowd_cheer_timer = maxf(_crowd_cheer_timer, 1.4 * intensity)


func sync_3d_scene(dt: float) -> void:
	if engine_ref == null:
		return
	_vfx_clock += dt

	# 0. Câmera dinâmica (zoom sutil no combate + Camera Shake 3D!)
	var desired_cam: Vector3 = Vector3(0.0, 13.4, 12.6) if engine_ref.phase == "combat" else _cam_base_pos
	var cur_base: Vector3 = camera.position.lerp(desired_cam, minf(1.0, dt * 3.5))
	var shake_off := Vector3.ZERO
	if _shake_trauma > 0.0:
		_shake_trauma = maxf(0.0, _shake_trauma - dt * 2.4)
		var mag: float = _shake_trauma * _shake_trauma * 0.48
		shake_off = Vector3(randf_range(-mag, mag), randf_range(-mag * 0.5, mag * 0.5), randf_range(-mag, mag))
	camera.position = cur_base + shake_off
	camera.look_at(_cam_target, Vector3.UP)

	# 0B. Semáforo F1 (vermelho na preparação -> verde brilhante na largada!)
	var g_mat: StandardMaterial3D = mat_light_green if engine_ref.phase == "combat" else mat_light_red
	for lb in gantry_lights:
		lb.material_override = g_mat

	# 0C. Torcida animada na arquibancada (pula alto nas explosões e vitórias!)
	if _crowd_cheer_timer > 0.0:
		_crowd_cheer_timer = maxf(0.0, _crowd_cheer_timer - dt)
	var cheer_amp: float = 0.22 if _crowd_cheer_timer > 0.0 else 0.03
	var cheer_spd: float = 14.0 if _crowd_cheer_timer > 0.0 else 3.2
	for entry in crowd_nodes:
		var n: MeshInstance3D = entry["node"]
		n.position.y = entry["base_y"] + absf(sin(_vfx_clock * cheer_spd + entry["phase"])) * cheer_amp

	# 1. Atualiza destaques dos hexágonos 3D
	var is_prep: bool = engine_ref.phase == "prep"
	var is_dragging: bool = dragging_unit != null
	for row in range(GameData.GRID_ROWS):
		var is_player: bool = row >= GameData.PLAYER_MIN_ROW
		for col in range(GameData.GRID_COLS):
			var idx: int = row * GameData.GRID_COLS + col
			var rim: MeshInstance3D = hex_rim_meshes[idx]
			var is_hov: bool = (hover_cell.x == col and hover_cell.y == row)
			if is_hov and is_dragging and is_prep and is_player:
				rim.material_override = mat_hex_hover
			elif is_dragging and is_prep and is_player:
				rim.material_override = mat_hex_valid
			elif is_hov and is_prep:
				rim.material_override = mat_hex_valid
			else:
				rim.material_override = mat_hex_player if is_player else mat_hex_enemy

	for i in range(bench_highlights.size()):
		var bh: MeshInstance3D = bench_highlights[i]
		if hover_bench == i and is_dragging:
			bh.material_override = mat_hex_hover
		elif hover_bench == i:
			bh.material_override = mat_hex_valid
		else:
			bh.material_override = mat_hex_player

	sell_highlight.material_override = mat_hl_sell_hover if (hover_sell and is_dragging) else mat_hl_sell_idle

	# 2. Sincroniza modelos 3D dos carros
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
		model.rotation.y = -u["angle"]
		model.sync_visual_state(
			dt,
			moving,
			u["boost_timer"] > 0.0,
			u["shield"] > 0.0,
			u["stun_timer"] > 0.0,
			u["hit_flash"],
			u["jump_height"],
			u.get("attack_anim", 0.0),
			u.get("cast_anim", 0.0),
			u["range"] <= 1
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
		model.rotation.y = PI * 0.42
		model.sync_visual_state(dt, false, false, false, false, 0.0, 0.0)

	var to_remove: Array = []
	for uid in unit_models.keys():
		if not active_uids.has(uid):
			to_remove.append(uid)
	for uid in to_remove:
		unit_models[uid]["node"].queue_free()
		unit_models.erase(uid)

	if drag_ghost != null:
		drag_ghost.position = Vector3(drag_world_3d.x, 0.8, drag_world_3d.z)
		drag_ghost.rotation.y = PI * 0.5

	# 3. VFX 3D de alta qualidade para todas as habilidades!
	_rebuild_vfx_3d()

	# 4. Overlay 2D (barras HP/Nitro projetadas)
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

	# 0. Marcas de pneu 3D e marcas de queimado de explosões no asfalto
	for t in engine_ref.tire_tracks:
		var a3: Vector3 = logical_to_3d(t["a"])
		var b3: Vector3 = logical_to_3d(t["b"])
		var dist: float = a3.distance_to(b3)
		if dist > 0.04:
			var mark := _add_3d_box(vfx_root, Vector3(dist, 0.012, 0.14), (a3 + b3) * 0.5 + Vector3(0, 0.02, 0), _make_mat(Color(0.03, 0.04, 0.06, t["alpha"]), 0.0, 0.95, 0.0, true), false)
			mark.rotation.y = -atan2(b3.z - a3.z, b3.x - a3.x)

	for sc in engine_ref.scorch_marks:
		var p3: Vector3 = logical_to_3d(sc["pos"])
		var sm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = sc["radius"] * PX_TO_3D
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.02
		sm.mesh = cyl
		sm.position = Vector3(p3.x, 0.022, p3.z)
		sm.material_override = _make_mat(Color(0.04, 0.03, 0.03, sc["alpha"]), 0.0, 0.98, 0.0, true)
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(sm)

	# 1. Zonas de efeito 3D elaboradas na pista
	for hz in engine_ref.hazards:
		var p3: Vector3 = logical_to_3d(hz["pos"])
		var rad3: float = hz["radius"] * PX_TO_3D
		var fade: float = clampf(hz["life"], 0.25, 1.0)
		match hz["type"]:
			"fire":
				# Anel de brasa + 6 cones de chamas 3D tremeluzindo!
				var base := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = rad3
				cyl.bottom_radius = rad3
				cyl.height = 0.04
				base.mesh = cyl
				base.position = Vector3(p3.x, 0.03, p3.z)
				base.material_override = _make_mat(Color("#ea580c", 0.45 * fade), 0.0, 0.3, 1.6, true)
				vfx_root.add_child(base)

				for k in range(6):
					var ang: float = k * (TAU / 6.0) + _vfx_clock * 1.4
					var dist: float = rad3 * (0.35 + 0.35 * sin(_vfx_clock * 5.0 + k))
					var flame := MeshInstance3D.new()
					var cone := CylinderMesh.new()
					cone.top_radius = 0.02
					cone.bottom_radius = 0.22
					cone.height = 0.55 + 0.25 * sin(_vfx_clock * 9.0 + k * 1.7)
					cone.radial_segments = 6
					flame.mesh = cone
					flame.position = Vector3(p3.x + cos(ang) * dist, cone.height * 0.5, p3.z + sin(ang) * dist)
					flame.material_override = _make_mat(Color("#fde047" if k % 2 == 0 else "#f97316", 0.85 * fade), 0.0, 0.2, 2.6, true)
					vfx_root.add_child(flame)

			"oil":
				# Mancha de óleo iridescente multi-lóbulos + bolhas brilhantes
				for k in range(4):
					var off := Vector3(cos(k * 1.6) * rad3 * 0.28, 0.03, sin(k * 1.6) * rad3 * 0.28)
					var lobe := MeshInstance3D.new()
					var cyl := CylinderMesh.new()
					cyl.top_radius = rad3 * (0.78 if k == 0 else 0.52)
					cyl.bottom_radius = cyl.top_radius
					cyl.height = 0.035
					lobe.mesh = cyl
					lobe.position = p3 + off
					lobe.material_override = _make_mat(Color("#090612", 0.90 * fade), 0.85, 0.12, 0.15, true)
					vfx_root.add_child(lobe)
				# Aro roxo iridescente
				var ring := MeshInstance3D.new()
				var tor := TorusMesh.new()
				tor.inner_radius = rad3 * 0.82
				tor.outer_radius = rad3 * 0.94
				ring.mesh = tor
				ring.position = Vector3(p3.x, 0.04, p3.z)
				ring.material_override = _make_mat(Color("#a855f7", 0.55 * fade), 0.5, 0.2, 1.2, true)
				vfx_root.add_child(ring)

			"pit_stop":
				# Plataforma holográfica verde + cruz 3D giratória flutuante!
				var ring := MeshInstance3D.new()
				var tor := TorusMesh.new()
				tor.inner_radius = rad3 * 0.88
				tor.outer_radius = rad3
				ring.mesh = tor
				ring.position = Vector3(p3.x, 0.05, p3.z)
				ring.material_override = _make_mat(Color("#22c55e", 0.85 * fade), 0.1, 0.2, 2.2, true)
				vfx_root.add_child(ring)

				var cross_root := Node3D.new()
				cross_root.position = Vector3(p3.x, 0.65 + sin(_vfx_clock * 4.0) * 0.14, p3.z)
				cross_root.rotation.y = _vfx_clock * 2.2
				vfx_root.add_child(cross_root)
				var gmat := _make_mat(Color("#4ade80", 0.9 * fade), 0.1, 0.2, 2.6, true)
				_add_3d_box(cross_root, Vector3(0.62, 0.16, 0.16), Vector3.ZERO, gmat, false)
				_add_3d_box(cross_root, Vector3(0.16, 0.62, 0.16), Vector3.ZERO, gmat, false)

			"smoke":
				# Nuvem volumétrica de fumaça de pneu (esferas translúcidas)
				for k in range(5):
					var ang: float = k * (TAU / 5.0) + _vfx_clock * 0.7
					var puff := MeshInstance3D.new()
					var sph := SphereMesh.new()
					sph.radius = rad3 * 0.42
					sph.height = sph.radius * 1.4
					puff.mesh = sph
					puff.position = Vector3(p3.x + cos(ang) * rad3 * 0.38, 0.38, p3.z + sin(ang) * rad3 * 0.38)
					puff.material_override = _make_mat(Color("#e2e8f0", 0.24 * fade), 0.0, 0.9, 0.2, true)
					vfx_root.add_child(puff)

	# 2. Ondas de choque 3D (TorusMesh brilhantes se expandindo!)
	for sw in engine_ref.shockwaves:
		var p3: Vector3 = logical_to_3d(sw["pos"])
		var r3: float = maxf(0.15, sw["radius"] * PX_TO_3D)
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = maxf(0.05, r3 - 0.14)
		tor.outer_radius = r3
		ring.mesh = tor
		ring.position = Vector3(p3.x, 0.14, p3.z)
		ring.material_override = _make_mat(Color(sw["color"], sw["alpha"]), 0.0, 0.2, 2.6, true)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(ring)

	# 3. Projéteis 3D com geometria própria por habilidade!
	for prj in engine_ref.projectiles:
		var p3: Vector3 = logical_to_3d(prj["pos"])
		var ang_y: float = -atan2(prj["vel"].y, prj["vel"].x)
		var style: String = prj.get("style", "bolt")
		var holder := Node3D.new()
		holder.position = Vector3(p3.x, 0.42, p3.z)
		holder.rotation.y = ang_y
		vfx_root.add_child(holder)

		match style:
			"rocket":
				# Míssil 3D: corpo branco/vermelho + bico cônico + fogo traseiro!
				var body := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.09
				cyl.bottom_radius = 0.09
				cyl.height = 0.52
				body.mesh = cyl
				body.rotation_degrees = Vector3(0, 0, -90)
				body.material_override = _make_mat(Color("#f8fafc"), 0.4, 0.3, 0.4)
				holder.add_child(body)

				var tip := MeshInstance3D.new()
				var cone := CylinderMesh.new()
				cone.top_radius = 0.01
				cone.bottom_radius = 0.095
				cone.height = 0.20
				tip.mesh = cone
				tip.position = Vector3(0.35, 0, 0)
				tip.rotation_degrees = Vector3(0, 0, -90)
				tip.material_override = _make_mat(Color("#ef4444"), 0.2, 0.3, 1.5)
				holder.add_child(tip)

				_add_3d_box(holder, Vector3(0.28, 0.10, 0.10), Vector3(-0.36, 0, 0), _make_mat(Color("#facc15"), 0.0, 0.2, 3.0), false)

			"flame":
				# Jato flamejante alongado do Camaro Dragster
				_add_3d_box(holder, Vector3(0.95, 0.22, 0.38), Vector3.ZERO, _make_mat(Color("#f97316", 0.85), 0.0, 0.2, 2.8, true), false)
				_add_3d_box(holder, Vector3(0.65, 0.14, 0.20), Vector3(0.1, 0, 0), _make_mat(Color("#fef08a"), 0.0, 0.2, 3.2), false)

			"blade":
				# Lâmina aerodinâmica supersônica do F1 Monoposto
				_add_3d_box(holder, Vector3(0.75, 0.08, 0.42), Vector3.ZERO, _make_mat(Color("#06b6d4", 0.9), 0.1, 0.2, 3.0, true), false)
				_add_3d_box(holder, Vector3(0.55, 0.05, 0.16), Vector3(0.08, 0, 0), _make_mat(Color.WHITE), false)

			"gravel":
				# Pedras de cascalho girando no ar
				var rock := _add_3d_box(holder, Vector3(0.18, 0.15, 0.16), Vector3.ZERO, _make_mat(Color("#a8a29e"), 0.05, 0.9), false)
				rock.rotation = Vector3(_vfx_clock * 8.0, _vfx_clock * 6.0, 0)

			_:
				# Disparo básico estilizado
				_add_3d_box(holder, Vector3(0.36, 0.10, 0.10), Vector3.ZERO, _make_mat(prj["color"], 0.0, 0.2, 2.6), false)

	# 4. Corrente 3D segmentada + Garra do Gancho de Reboque!
	for hk in engine_ref.hook_lines:
		var a3: Vector3 = logical_to_3d(hk["from"]) + Vector3(0, 0.45, 0)
		var b3: Vector3 = logical_to_3d(hk["to"]) + Vector3(0, 0.45, 0)
		var dist: float = a3.distance_to(b3)
		if dist > 0.1:
			var links: int = clampi(int(dist / 0.28), 3, 24)
			var link_mat := _make_mat(Color("#facc15", hk["alpha"]), 0.7, 0.25, 1.8, true)
			for k in range(links):
				var t: float = float(k) / float(links)
				var lp: Vector3 = a3.lerp(b3, t)
				_add_3d_box(vfx_root, Vector3(0.16, 0.10, 0.10), lp, link_mat, false)
			# Garra metálica na ponta
			_add_3d_box(vfx_root, Vector3(0.34, 0.16, 0.34), b3, _make_mat(Color("#f59e0b", hk["alpha"]), 0.6, 0.2, 2.4, true), false)

	# 5. Partículas 3D
	for pt in engine_ref.particles:
		var p3: Vector3 = logical_to_3d(pt["pos"])
		var s: float = pt["size"] * PX_TO_3D * 1.65
		_add_3d_box(
			vfx_root,
			Vector3(s, s, s),
			Vector3(p3.x, 0.26 + (1.0 - pt["alpha"]) * 0.7, p3.z),
			_make_mat(Color(pt["color"], pt["alpha"]), 0.0, 0.3, 2.2, true),
			false
		)


# ================= OVERLAY 2D PROJETADO (BARRAS HP/NITRO E TEXTOS) =================

func _draw_overlay() -> void:
	if engine_ref == null:
		return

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

	for ft in engine_ref.floating_texts:
		var p3: Vector3 = logical_to_3d(ft["pos"]) + Vector3(0, 1.25, 0)
		var scr: Vector2 = _project_3d_to_screen(p3)
		var a: float = clampf((ft["life"] / ft["max_life"]) * 1.6, 0.0, 1.0)
		overlay.draw_string(ThemeDB.fallback_font, scr + Vector2(-42, 0), ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 84, ft["size"], Color(ft["color"], a))
