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
var vfx_pool: VfxPool3D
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
var _cam_base_pos: Vector3 = Vector3(0.0, 23.6, 17.6)
var _cam_target: Vector3 = Vector3(0.0, 0.0, 2.0)
var _zoom: float = 1.0
var _target_zoom: float = 1.0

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


func reset_zoom() -> void:
	_target_zoom = 1.0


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
	sub_viewport.msaa_3d = Viewport.MSAA_2X
	sub_viewport.own_world_3d = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub_container.add_child(sub_viewport)

	world_root = Node3D.new()
	sub_viewport.add_child(world_root)

	# Câmera 2.5D isométrica TFT (FOV 29°, inclinação ~56.5°, zoom suave no scroll)
	camera = Camera3D.new()
	camera.fov = 29.0
	camera.near = 0.5
	camera.far = 140.0
	camera.position = _cam_base_pos
	world_root.add_child(camera)
	camera.look_at(_cam_target, Vector3.UP)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.90
	sun.light_color = Color("#e8b88a")
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	world_root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.20
	fill.light_color = Color("#c28e64")
	fill.rotation_degrees = Vector3(-35.0, 150.0, 0.0)
	world_root.add_child(fill)

	# Céu Procedural Mad Max (reflexos metálicos reais) + Neblina de Deserto equilibrada
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#2c1812")
	sky_mat.sky_horizon_color = Color("#8c4d2e")
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color("#1e120d")
	sky_mat.ground_horizon_color = Color("#6b3c25")
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.15
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_color = Color("#8f6246")
	env.ambient_light_energy = 0.36
	env.fog_enabled = true
	env.fog_light_color = Color("#734229")
	env.fog_light_energy = 0.75
	env.fog_density = 0.0085
	env.fog_sky_affect = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	env.glow_enabled = true
	env.glow_intensity = 0.38
	env.glow_bloom = 0.10
	env.glow_hdr_threshold = 1.38
	env_node.environment = env
	world_root.add_child(env_node)

	units_root = Node3D.new()
	world_root.add_child(units_root)

	vfx_pool = VfxPool3D.new()
	world_root.add_child(vfx_pool)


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


func _make_tex_mat(tex_path: String, uv_scale: Vector3 = Vector3.ONE, normal_path: String = "", roughness: float = 0.85, metallic: float = 0.08) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t = load(tex_path)
	if t is Texture2D:
		m.albedo_texture = t
	m.uv1_scale = uv_scale
	m.roughness = roughness
	m.metallic = metallic
	if normal_path != "":
		var nt = load(normal_path)
		if nt is Texture2D:
			m.normal_enabled = true
			m.normal_texture = nt
	return m


func _build_hex_racetrack_3d() -> void:
	var track_root := Node3D.new()
	world_root.add_child(track_root)

	var mat_sand := _make_tex_mat("res://assets/textures/desert_sand.png", Vector3(6, 6, 1), "", 0.96, 0.0)
	var mat_asphalt := _make_tex_mat("res://assets/textures/wasteland_asphalt.png", Vector3(4, 3, 1), "res://assets/textures/asphalt_normal.png", 0.82, 0.08)
	var mat_rust := _make_tex_mat("res://assets/textures/rusted_steel.png", Vector3(3, 1, 1), "", 0.62, 0.65)
	var mat_hazard := _make_tex_mat("res://assets/textures/hazard_stripe.png", Vector3(1, 12, 1), "", 0.68, 0.25)
	var mat_hex_fill := _make_mat(Color("#24201e"), 0.15, 0.78)
	var mat_red := _make_mat(Color("#991b1b"), 0.2, 0.6)
	var mat_white := _make_mat(Color("#d6d3d1"), 0.1, 0.7)
	var mat_black := _make_mat(Color("#121010"), 0.08, 0.88)
	var mat_wall := mat_rust
	var mat_rail := _make_mat(Color("#78716c"), 0.75, 0.4)

	mat_hex_player = _make_mat(Color("#f59e0b", 0.62), 0.2, 0.35, 0.8, true)
	mat_hex_enemy = _make_mat(Color("#ef4444", 0.48), 0.2, 0.35, 0.55, true)
	mat_hex_valid = _make_mat(Color("#38bdf8", 0.85), 0.1, 0.3, 1.4, true)
	mat_hex_hover = _make_mat(Color("#facc15", 0.95), 0.1, 0.2, 2.2, true)
	mat_hl_sell_idle = _make_mat(Color("#ef4444", 0.28), 0.0, 0.5, 0.5, true)
	mat_hl_sell_hover = _make_mat(Color("#ef4444", 0.70), 0.0, 0.3, 1.8, true)

	# 1. Deserto Mad Max (areia avermelhada de cânion!)
	_add_3d_box(track_root, Vector3(48.0, 0.2, 38.0), Vector3(0.0, -0.22, 1.0), mat_sand, false)

	# 2. Asfalto rachado do deserto com normal map PBR
	_add_3d_box(track_root, Vector3(15.8, 0.18, 10.2), Vector3(0.0, -0.09, 0.0), mat_asphalt, false)

	# 3. Bordas com faixas de alerta (Hazard Stripes) enferrujadas nas laterais
	_add_3d_box(track_root, Vector3(0.42, 0.12, 10.2), Vector3(-7.9, 0.04, 0.0), mat_hazard, true)
	_add_3d_box(track_root, Vector3(0.42, 0.12, 10.2), Vector3(7.9, 0.04, 0.0), mat_hazard, true)

	# 4. Barreira de pneus + Barricada de aço enferrujado + Barris em chamas Mad Max!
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
	_add_3d_box(track_root, Vector3(16.6, 0.28, 0.16), Vector3(0.0, 0.34, -5.92), mat_rust, true)

	# Barris de óleo em chamas nos 4 cantos da arena com shader GLSL + OmniLight3D!
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.28
	barrel_mesh.bottom_radius = 0.28
	barrel_mesh.height = 0.72
	barrel_mesh.radial_segments = 10

	var mat_b_fire := ShaderMaterial.new()
	mat_b_fire.shader = load("res://assets/shaders/fire_dissolve.gdshader")
	var flame_tex = load("res://assets/textures/vfx_flame_jet.png")
	if flame_tex is Texture2D:
		mat_b_fire.set_shader_parameter("tex", flame_tex)
	mat_b_fire.set_shader_parameter("tint", Color(1.15, 0.9, 0.7, 0.95))
	mat_b_fire.set_shader_parameter("scroll_speed", 2.0)

	var flame_q := QuadMesh.new()
	flame_q.size = Vector2(0.82, 0.95)
	for bp in [Vector3(-8.6, 0.36, -5.1), Vector3(8.6, 0.36, -5.1), Vector3(-8.6, 0.36, 4.4), Vector3(8.6, 0.36, 4.4)]:
		var bm := MeshInstance3D.new()
		bm.mesh = barrel_mesh
		bm.position = bp
		bm.material_override = mat_rust
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		track_root.add_child(bm)
		# Dois planos cruzados verticais com shader de fogo fluido
		for ang_deg in [0.0, 90.0]:
			var fm := MeshInstance3D.new()
			fm.mesh = flame_q
			fm.position = bp + Vector3(0.0, 0.72, 0.0)
			fm.rotation_degrees = Vector3(0.0, ang_deg, 90.0)
			fm.material_override = mat_b_fire
			fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			track_root.add_child(fm)
		var ol := OmniLight3D.new()
		ol.position = bp + Vector3(0.0, 0.85, 0.0)
		ol.light_color = Color("#ff8a3c")
		ol.light_energy = 1.15
		ol.omni_range = 6.2
		track_root.add_child(ol)

	# 4B. Formações rochosas de cânion nas bordas do deserto + pilhas de pneus
	var mat_rock_a := _make_mat(Color("#6b3b24"), 0.02, 0.96)
	var mat_rock_b := _make_mat(Color("#4f2a1a"), 0.02, 0.98)
	var canyon_specs: Array = [
		[Vector3(-12.6, 0.95, -6.4), Vector3(3.4, 2.2, 2.8), Vector3(4, 18, -6), true],
		[Vector3(-11.2, 0.55, -4.4), Vector3(2.2, 1.3, 2.0), Vector3(-5, -14, 3), false],
		[Vector3(-12.4, 0.75, 1.8), Vector3(2.8, 1.7, 3.6), Vector3(2, 11, 5), true],
		[Vector3(-11.6, 0.50, 5.2), Vector3(2.0, 1.1, 2.2), Vector3(-3, 25, -4), false],
		[Vector3(12.6, 1.05, -6.0), Vector3(3.6, 2.4, 3.0), Vector3(-4, -22, 6), true],
		[Vector3(11.3, 0.52, -3.6), Vector3(2.1, 1.2, 1.9), Vector3(3, 16, -2), false],
		[Vector3(12.5, 0.80, 1.5), Vector3(3.0, 1.8, 3.4), Vector3(-2, -12, -5), true],
		[Vector3(11.8, 0.48, 5.4), Vector3(2.1, 1.1, 2.0), Vector3(4, -28, 3), false],
		[Vector3(-6.2, 0.90, -10.8), Vector3(4.6, 2.1, 2.6), Vector3(3, 8, -3), true],
		[Vector3(0.4, 1.15, -11.4), Vector3(5.4, 2.6, 2.8), Vector3(-2, -6, 2), false],
		[Vector3(6.8, 0.95, -10.6), Vector3(4.4, 2.2, 2.5), Vector3(4, -14, 4), true],
	]
	for spec in canyon_specs:
		var rock := _add_3d_box(track_root, spec[1], spec[0], mat_rock_a if spec[3] else mat_rock_b, true)
		rock.rotation_degrees = spec[2]

	# Pilhas extras de pneus nas laterais da arena
	for stack_pos in [Vector3(-9.2, 0.19, -1.6), Vector3(-9.5, 0.19, 1.2), Vector3(9.2, 0.19, -1.6), Vector3(9.5, 0.19, 1.2)]:
		for h_i in range(2):
			var tm_s := MeshInstance3D.new()
			tm_s.mesh = tire_mesh
			tm_s.position = stack_pos + Vector3(0.0, h_i * 0.37, 0.0)
			tm_s.material_override = mat_black if h_i == 0 else mat_red
			tm_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			track_root.add_child(tm_s)

	# 4C. Arquibancada de sucata/aço ao fundo
	for tier in range(3):
		var tz: float = -7.0 - tier * 0.78
		var ty: float = 0.38 + tier * 0.46
		_add_3d_box(track_root, Vector3(15.2, 0.35, 0.74), Vector3(0.0, ty, tz), mat_rust, false)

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

	# 7. Muro do Box + Pit Lane 3D (8 Boxes + Área de Venda) + detalhes metálicos laterais
	_add_3d_box(track_root, Vector3(16.0, 0.34, 0.22), Vector3(0.0, 0.17, 5.02), mat_wall, true)
	_add_3d_box(track_root, Vector3(16.2, 0.05, 0.26), Vector3(0.0, 0.36, 5.02), mat_rail, false)
	_add_3d_box(track_root, Vector3(16.2, 0.14, 1.92), Vector3(0.0, -0.07, BENCH_Z), _make_mat(Color("#161b22"), 0.06, 0.85), false)
	# Pilares metálicos e toldos curtos de sucata nas pontas da Pit Lane (sem tampar os carros)
	for side_x in [-8.25, 8.25]:
		_add_3d_box(track_root, Vector3(0.22, 1.35, 0.22), Vector3(side_x, 0.68, BENCH_Z - 0.72), mat_rust, true)
		_add_3d_box(track_root, Vector3(0.22, 1.25, 0.22), Vector3(side_x, 0.62, BENCH_Z + 0.72), mat_rust, true)
		var canopy := _add_3d_box(track_root, Vector3(0.95, 0.08, 1.85), Vector3(side_x, 1.34, BENCH_Z), mat_rust, true)
		canopy.rotation_degrees = Vector3(4.0, 0.0, -8.0 if side_x < 0.0 else 8.0)

	bench_centers_3d.clear()
	bench_highlights.clear()
	var bay_w: float = 1.54
	var start_bx: float = -7.05
	for i in range(GameData.BENCH_SIZE):
		var bx: float = start_bx + (i + 0.5) * (bay_w + 0.12)
		bench_centers_3d.append(Vector3(bx, 0.0, BENCH_Z))
		var bhl := _add_3d_box(track_root, Vector3(bay_w, 0.025, 1.32), Vector3(bx, 0.015, BENCH_Z), mat_hex_player, false)
		bench_highlights.append(bhl)
		if i < GameData.BENCH_SIZE - 1:
			_add_3d_box(track_root, Vector3(0.06, 0.06, 1.34), Vector3(bx + (bay_w + 0.12) * 0.5, 0.03, BENCH_Z), mat_rail, false)

	sell_center_3d = Vector3(6.95, 0.0, BENCH_Z)
	sell_highlight = _add_3d_box(track_root, Vector3(1.75, 0.025, 1.32), Vector3(sell_center_3d.x, 0.016, BENCH_Z), mat_hl_sell_idle, false)
	# Balizador de alerta separando os Boxes da Área de Venda
	_add_3d_box(track_root, Vector3(0.14, 0.22, 1.42), Vector3(5.98, 0.11, BENCH_Z), mat_hazard, true)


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

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_zoom = clampf(_target_zoom + 0.08, 0.65, 1.4)
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_zoom = clampf(_target_zoom - 0.08, 0.65, 1.4)
			return
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_target_zoom = 1.0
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
			return

	# Clique em área vazia fecha o card flutuante de telemetria
	unit_selected.emit("")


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
	# Shake sutil apenas para explosões fortes
	if intensity >= 0.35:
		_shake_trauma = minf(0.55, _shake_trauma + intensity * 0.6)


func trigger_crowd_cheer(_intensity: float) -> void:
	pass


func sync_3d_scene(dt: float) -> void:
	if engine_ref == null:
		return
	_vfx_clock += dt

	# 0. Câmera estilo TFT com zoom suave (roda do mouse) e shake leve em explosões
	_zoom = lerpf(_zoom, _target_zoom, clampf(dt * 8.0, 0.0, 1.0))
	var cam_pos: Vector3 = _cam_target + (_cam_base_pos - _cam_target) / _zoom
	if _shake_trauma > 0.0:
		_shake_trauma = maxf(0.0, _shake_trauma - dt * 3.0)
		var mag: float = _shake_trauma * _shake_trauma * 0.32
		cam_pos += Vector3(randf_range(-mag, mag), 0.0, randf_range(-mag, mag))
	if cam_pos != camera.position:
		camera.position = cam_pos
		camera.look_at(_cam_target, Vector3.UP)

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

	# 2. Sincroniza modelos 3D dos carros (inclui carros em animação de destruição!)
	var active_uids: Dictionary = {}
	var track_units: Array = []
	if engine_ref.phase == "combat" or engine_ref.phase == "round_end":
		for u in engine_ref.combat_units:
			if u["alive"] or u.get("death_anim", 0.0) > 0.0:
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
			u["range"] <= 1,
			u.get("wheelie_anim", 0.0),
			u.get("spin_anim", 0.0),
			u.get("death_anim", 0.0)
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

	# 3. VFX 3D via Pool + MultiMesh (zero alocações por frame!)
	vfx_pool.sync_from_engine(engine_ref, PX_TO_3D, dt)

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
		var bar_w: float = 52.0
		var bar_h: float = 6.5
		var bx: float = scr.x - bar_w * 0.5
		var by: float = scr.y - 11.0

		if engine_ref.selected_uid == u["uid"]:
			overlay.draw_rect(Rect2(bx - 3, by - 3, bar_w + 6, bar_h + 11), Color("#facc15"), false, 1.8)

		# Moldura escura da barra
		overlay.draw_rect(Rect2(bx - 1.5, by - 1.5, bar_w + 3.0, bar_h + 6.0), Color(0.03, 0.04, 0.07, 0.92), true)
		var max_hp: float = maxf(1.0, u["max_hp"])
		var hp_r: float = clampf(u["hp"] / max_hp, 0.0, 1.0)
		var hp_col := Color("#22c55e") if u["owner"] == "player" else Color("#ef4444")
		overlay.draw_rect(Rect2(bx, by, bar_w * hp_r, bar_h), hp_col, true)

		if u["shield"] > 0.0:
			var sh_r: float = clampf(u["shield"] / max_hp, 0.0, 1.0)
			overlay.draw_rect(Rect2(bx, by, bar_w * sh_r, 3.0), Color("#e0f2fe"), true)

		# Divisões segmentadas estilo TFT (traço fino a cada 250 HP, grosso a cada 1000 HP)
		var seg_hp: float = 250.0
		var tick_hp: float = seg_hp
		while tick_hp < max_hp:
			var tx: float = bx + (tick_hp / max_hp) * bar_w
			var is_major: bool = (int(roundf(tick_hp)) % 1000 == 0)
			var lw: float = 1.8 if is_major else 1.0
			var lh: float = bar_h if is_major else (bar_h * 0.72)
			overlay.draw_line(Vector2(tx, by), Vector2(tx, by + lh), Color(0.02, 0.03, 0.05, 0.85), lw)
			tick_hp += seg_hp

		# Barra de Nitro/Mana logo abaixo
		var m_r: float = clampf(u["mana"] / maxf(1.0, u["max_mana"]), 0.0, 1.0)
		overlay.draw_rect(Rect2(bx, by + bar_h + 1.0, bar_w * m_r, 2.8), Color("#38bdf8"), true)

		var st_txt: String = "★".repeat(u["star"])
		var st_col := Color("#facc15") if u["star"] == 3 else (Color("#38bdf8") if u["star"] == 2 else Color("#e2e8f0"))
		overlay.draw_string(ThemeDB.fallback_font, Vector2(bx + 1.0, by - 2.0), st_txt, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 10, Color(0, 0, 0, 0.85))
		overlay.draw_string(ThemeDB.fallback_font, Vector2(bx, by - 3.0), st_txt, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 10, st_col)

	for ft in engine_ref.floating_texts:
		var p3: Vector3 = logical_to_3d(ft["pos"]) + Vector3(0, 1.25, 0)
		var scr: Vector2 = _project_3d_to_screen(p3)
		var a: float = clampf((ft["life"] / ft["max_life"]) * 1.6, 0.0, 1.0)
		var pos_txt: Vector2 = scr + Vector2(-46, 0)
		# Sombra escura nítida atrás dos números flutuantes de dano
		overlay.draw_string(ThemeDB.fallback_font, pos_txt + Vector2(1.5, 1.5), ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 92, ft["size"], Color(0.02, 0.02, 0.04, a * 0.92))
		overlay.draw_string(ThemeDB.fallback_font, pos_txt + Vector2(-1.0, -1.0), ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 92, ft["size"], Color(0.02, 0.02, 0.04, a * 0.65))
		overlay.draw_string(ThemeDB.fallback_font, pos_txt, ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 92, ft["size"], Color(ft["color"], a))
