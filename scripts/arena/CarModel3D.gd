class_name CarModel3D
extends Node3D

## Modelos 3D esculpidos para os 12 carros icônicos (com PrismMesh para para-brisas inclinados,
## pintura automotiva com clearcoat, retrovisores, escapamentos, rodas com aros e movimentação limpa).
## Orientação local: frente = +X, altura = +Y, largura = Z.

var chassis_root: Node3D
var wheels: Array[MeshInstance3D] = []
var shield_mesh: MeshInstance3D
var stun_ring: MeshInstance3D
var flame_l: MeshInstance3D
var flame_r: MeshInstance3D
var body_meshes: Array[MeshInstance3D] = []
var base_materials: Array[StandardMaterial3D] = []

var _wheel_spin: float = 0.0
var _base_star_scale: float = 1.0

# Cache estático de materiais compartilhados para performance máxima
static var _mat_glass: StandardMaterial3D
static var _mat_dark: StandardMaterial3D
static var _mat_chrome: StandardMaterial3D
static var _mat_tire: StandardMaterial3D
static var _mat_headlight: StandardMaterial3D
static var _mat_taillight: StandardMaterial3D
static var _mat_flash: StandardMaterial3D
static var _mat_flame: StandardMaterial3D
static var _mat_shield: StandardMaterial3D
static var _mat_stun: StandardMaterial3D


static func _ensure_shared_mats() -> void:
	if _mat_glass != null:
		return
	_mat_glass = _create_mat(Color("#0b1320"), 0.85, 0.08, 0.0, false, true)
	_mat_dark = _create_mat(Color("#18202c"), 0.25, 0.65)
	_mat_chrome = _create_mat(Color("#e2e8f0"), 0.92, 0.14)
	_mat_tire = _create_mat(Color("#090c11"), 0.05, 0.88)
	_mat_headlight = _create_mat(Color("#fef9c3"), 0.0, 0.15, 2.4)
	_mat_taillight = _create_mat(Color("#ef4444"), 0.0, 0.2, 2.0)
	_mat_flash = _create_mat(Color.WHITE, 0.0, 0.2, 1.4)
	_mat_flame = _create_mat(Color("#38bdf8"), 0.0, 0.2, 2.8, true)
	_mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_shield = _create_mat(Color("#38bdf8", 0.22), 0.1, 0.15, 0.9, true)
	_mat_shield.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_stun = _create_mat(Color("#fde047"), 0.0, 0.2, 2.0)


static func _create_mat(col: Color, metallic: float = 0.45, roughness: float = 0.25, emission: float = 0.0, alpha: bool = false, clearcoat: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	if clearcoat:
		m.clearcoat_enabled = true
		m.clearcoat = 0.85
		m.clearcoat_roughness = 0.14
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func create_for_blueprint(bp: Dictionary, star: int = 1) -> CarModel3D:
	_ensure_shared_mats()
	var model := CarModel3D.new()
	model._build_model(bp, star)
	return model


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: StandardMaterial3D, is_body: bool = false, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	if is_body:
		body_meshes.append(mi)
		base_materials.append(mat)
	return mi


func _add_wedge(parent: Node3D, sz: Vector3, pos: Vector3, mat: StandardMaterial3D, left_to_right: float = 0.0, is_body: bool = false) -> MeshInstance3D:
	# PrismMesh inclinado para para-brisas, capôs aerodinâmicos e traseiras fastback!
	var mi := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = sz
	mesh.left_to_right = left_to_right
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	if is_body:
		body_meshes.append(mi)
		base_materials.append(mat)
	return mi


func _add_cyl(parent: Node3D, r_top: float, r_bot: float, height: float, pos: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO, segs: int = 14) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = height
	mesh.radial_segments = segs
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, rad: float, scl: Vector3, pos: Vector3, mat: StandardMaterial3D, is_body: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = rad
	mesh.height = rad * 2.0
	mesh.radial_segments = 16
	mesh.rings = 10
	mi.mesh = mesh
	mi.scale = scl
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	if is_body:
		body_meshes.append(mi)
		base_materials.append(mat)
	return mi


func _add_sport_cabin(mat_body: StandardMaterial3D, roof_x: float, roof_len: float, cabin_h: float, cabin_w: float, base_y: float) -> void:
	# Cabine esculpida: para-brisa dianteiro inclinado + teto + vidro traseiro fastback
	_add_box(chassis_root, Vector3(roof_len, cabin_h, cabin_w), Vector3(roof_x, base_y + cabin_h * 0.5, 0.0), mat_body, true)
	# Vidro lateral escurecido
	_add_box(chassis_root, Vector3(roof_len * 0.92, cabin_h * 0.72, cabin_w + 0.02), Vector3(roof_x, base_y + cabin_h * 0.45, 0.0), _mat_glass)
	# Para-brisa dianteiro inclinado (PrismMesh com topo voltado pra trás)
	_add_wedge(chassis_root, Vector3(0.26, cabin_h, cabin_w - 0.02), Vector3(roof_x + roof_len * 0.5 + 0.13, base_y + cabin_h * 0.5, 0.0), _mat_glass, 0.0)
	# Vidro traseiro fastback inclinado
	_add_wedge(chassis_root, Vector3(0.28, cabin_h, cabin_w - 0.02), Vector3(roof_x - roof_len * 0.5 - 0.14, base_y + cabin_h * 0.5, 0.0), _mat_glass, 1.0)
	# Retrovisores laterais
	_add_box(chassis_root, Vector3(0.06, 0.05, 0.09), Vector3(roof_x + roof_len * 0.5 + 0.06, base_y + 0.05, -cabin_w * 0.5 - 0.05), mat_body, true)
	_add_box(chassis_root, Vector3(0.06, 0.05, 0.09), Vector3(roof_x + roof_len * 0.5 + 0.06, base_y + 0.05, cabin_w * 0.5 + 0.05), mat_body, true)


func _build_model(bp: Dictionary, star: int) -> void:
	chassis_root = Node3D.new()
	add_child(chassis_root)

	var primary: Color = bp["primary"]
	var accent: Color = bp["accent"]
	var chassis: String = bp["chassis"]

	# Pintura automotiva com clearcoat metálico brilhante!
	var mat_body := _create_mat(primary, 0.55, 0.22, 0.0, false, true)
	var mat_accent := _create_mat(accent, 0.40, 0.28, 0.0, false, true)

	_base_star_scale = 1.18 if star == 3 else (1.08 if star == 2 else 1.0)
	chassis_root.scale = Vector3.ONE * _base_star_scale

	# Aro discreto de estrela no chão (2★ ciano, 3★ dourado)
	if star >= 2:
		var aura_col := Color("#facc15", 0.7) if star == 3 else Color("#38bdf8", 0.55)
		var aura_mi := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.62 * _base_star_scale
		tor.outer_radius = 0.70 * _base_star_scale
		aura_mi.mesh = tor
		aura_mi.position = Vector3(0, 0.03, 0)
		aura_mi.material_override = _create_mat(aura_col, 0.1, 0.2, 1.5, true)
		aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(aura_mi)

	# Rodas 3D detalhadas (pneu largo + aro metálico + cubo escuro)
	var w_rad: float = 0.21 if chassis in ["guincho", "fusca"] else (0.18 if chassis == "f1" else 0.165)
	var w_width: float = 0.16 if chassis in ["f1", "guincho"] else 0.115
	var w_z: float = 0.39 if chassis == "f1" else 0.34
	var wheel_offsets: Array[Vector3] = [
		Vector3(0.38, w_rad, -w_z),
		Vector3(0.38, w_rad, w_z),
		Vector3(-0.38, w_rad, -w_z),
		Vector3(-0.38, w_rad, w_z),
	]
	for wpos in wheel_offsets:
		var w := _add_cyl(chassis_root, w_rad, w_rad, w_width, wpos, _mat_tire, Vector3(90, 0, 0), 16)
		_add_cyl(w, w_rad * 0.58, w_rad * 0.58, w_width + 0.015, Vector3.ZERO, _mat_chrome, Vector3.ZERO, 10)
		_add_cyl(w, w_rad * 0.22, w_rad * 0.22, w_width + 0.025, Vector3.ZERO, _mat_dark, Vector3.ZERO, 8)
		wheels.append(w)

	# Escapamentos cromados duplos na traseira (exceto F1)
	if chassis != "f1":
		_add_cyl(chassis_root, 0.035, 0.035, 0.16, Vector3(-0.62, 0.14, -0.17), _mat_chrome, Vector3(0, 0, 90), 8)
		_add_cyl(chassis_root, 0.035, 0.035, 0.16, Vector3(-0.62, 0.14, 0.17), _mat_chrome, Vector3(0, 0, 90), 8)

	# Modelagem 3D esculpida por carro
	match chassis:
		"kombi":
			# Van clássica com teto arredondado, frente em V e bagageiro de oficina
			_add_box(chassis_root, Vector3(1.10, 0.32, 0.66), Vector3(0, 0.28, 0), mat_body, true)
			_add_box(chassis_root, Vector3(1.06, 0.26, 0.62), Vector3(-0.01, 0.55, 0), mat_accent, true)
			_add_box(chassis_root, Vector3(1.00, 0.07, 0.56), Vector3(-0.01, 0.70, 0), mat_accent, true)
			_add_box(chassis_root, Vector3(0.06, 0.22, 0.56), Vector3(0.51, 0.54, 0), _mat_glass)
			_add_box(chassis_root, Vector3(0.72, 0.18, 0.64), Vector3(-0.14, 0.54, 0), _mat_glass)
			# Bagageiro + cruz verde de oficina
			_add_box(chassis_root, Vector3(0.56, 0.05, 0.44), Vector3(-0.16, 0.76, 0), _mat_dark)
			_add_box(chassis_root, Vector3(0.24, 0.04, 0.08), Vector3(-0.16, 0.79, 0), mat_body)
			_add_box(chassis_root, Vector3(0.08, 0.04, 0.24), Vector3(-0.16, 0.79, 0), mat_body)

		"fusca":
			# Fusca Baja com domo curvo (SphereMesh), capô inclinado e motor traseiro exposto!
			_add_box(chassis_root, Vector3(0.88, 0.20, 0.60), Vector3(0.02, 0.25, 0), mat_body, true)
			_add_wedge(chassis_root, Vector3(0.32, 0.18, 0.52), Vector3(0.48, 0.26, 0), mat_body, 0.0, true)
			_add_sphere(chassis_root, 0.32, Vector3(1.25, 0.82, 0.88), Vector3(-0.06, 0.38, 0), mat_body, true)
			_add_sphere(chassis_root, 0.28, Vector3(1.05, 0.68, 0.92), Vector3(-0.04, 0.40, 0), _mat_glass)
			# Motor traseiro cromado + barras tubulares Baja
			_add_cyl(chassis_root, 0.12, 0.14, 0.28, Vector3(-0.54, 0.30, 0), _mat_chrome, Vector3(0, 0, 90), 10)
			_add_box(chassis_root, Vector3(0.18, 0.06, 0.56), Vector3(0.56, 0.22, 0), _mat_dark)

		"opala":
			# Cupê clássico longo com saia inferior, cabine inclinada, faixas SS e cromados
			_add_box(chassis_root, Vector3(1.22, 0.20, 0.64), Vector3(0, 0.24, 0), mat_body, true)
			_add_box(chassis_root, Vector3(1.16, 0.08, 0.66), Vector3(0, 0.15, 0), _mat_dark)
			_add_sport_cabin(mat_body, -0.10, 0.32, 0.20, 0.52, 0.34)
			# Faixas SS pretas no capô
			_add_box(chassis_root, Vector3(0.44, 0.02, 0.11), Vector3(0.34, 0.35, -0.12), mat_accent)
			_add_box(chassis_root, Vector3(0.44, 0.02, 0.11), Vector3(0.34, 0.35, 0.12), mat_accent)
			_add_box(chassis_root, Vector3(0.08, 0.09, 0.67), Vector3(0.62, 0.21, 0), _mat_chrome)
			_add_box(chassis_root, Vector3(0.08, 0.09, 0.67), Vector3(-0.62, 0.21, 0), _mat_chrome)

		"lancer":
			# Evo Rally com para-choque dianteiro largo, scoop, cabine inclinada e asa alta
			_add_box(chassis_root, Vector3(1.12, 0.20, 0.64), Vector3(0, 0.24, 0), mat_body, true)
			_add_wedge(chassis_root, Vector3(0.24, 0.12, 0.62), Vector3(0.54, 0.20, 0), mat_body, 0.0, true)
			_add_sport_cabin(mat_body, -0.06, 0.34, 0.21, 0.52, 0.34)
			_add_box(chassis_root, Vector3(0.18, 0.05, 0.22), Vector3(0.28, 0.36, 0), _mat_dark)
			# Asa traseira Evo alta
			_add_box(chassis_root, Vector3(0.13, 0.04, 0.64), Vector3(-0.52, 0.55, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.22, 0.04), Vector3(-0.52, 0.44, -0.26), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.22, 0.04), Vector3(-0.52, 0.44, 0.26), mat_accent)

		"guincho":
			# Caminhão Guincho com cabine robusta, giroflex e guindaste traseiro 3D
			_add_box(chassis_root, Vector3(0.54, 0.44, 0.68), Vector3(0.32, 0.42, 0), mat_body, true)
			_add_wedge(chassis_root, Vector3(0.16, 0.22, 0.64), Vector3(0.58, 0.50, 0), _mat_glass, 0.0)
			_add_box(chassis_root, Vector3(0.10, 0.08, 0.38), Vector3(0.30, 0.68, 0), _create_mat(Color("#facc15"), 0.1, 0.2, 2.2))
			_add_box(chassis_root, Vector3(0.76, 0.16, 0.66), Vector3(-0.26, 0.28, 0), mat_accent)
			# Lança + cabo + gancho
			_add_box(chassis_root, Vector3(0.78, 0.08, 0.10), Vector3(-0.34, 0.54, 0), _mat_chrome, false, Vector3(0, 0, -24))
			_add_cyl(chassis_root, 0.09, 0.09, 0.08, Vector3(-0.68, 0.66, 0), _create_mat(Color("#f59e0b"), 0.5, 0.25, 0.8), Vector3(90, 0, 0))
			_add_box(chassis_root, Vector3(0.10, 0.14, 0.70), Vector3(0.62, 0.26, 0), _mat_chrome)

		"supra":
			# Supra MK4 curvo: capô longo esculpido, cabine fastback baixa, asa traseira
			_add_box(chassis_root, Vector3(1.16, 0.18, 0.66), Vector3(0, 0.22, 0), mat_body, true)
			_add_wedge(chassis_root, Vector3(0.36, 0.14, 0.62), Vector3(0.46, 0.24, 0), mat_body, 0.0, true)
			_add_sport_cabin(mat_body, -0.14, 0.28, 0.18, 0.50, 0.31)
			_add_box(chassis_root, Vector3(0.13, 0.04, 0.64), Vector3(-0.54, 0.46, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.04), Vector3(-0.54, 0.38, -0.26), _mat_dark)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.04), Vector3(-0.54, 0.38, 0.26), _mat_dark)

		"camaro":
			# Dragster musculoso com supercharger cromado alto no capô
			_add_box(chassis_root, Vector3(1.18, 0.20, 0.68), Vector3(0, 0.23, 0), mat_body, true)
			_add_sport_cabin(mat_body, -0.16, 0.28, 0.19, 0.52, 0.33)
			# Supercharger V8 cromado com coletor vermelho
			_add_box(chassis_root, Vector3(0.32, 0.22, 0.24), Vector3(0.28, 0.43, 0), _mat_chrome)
			_add_box(chassis_root, Vector3(0.10, 0.10, 0.20), Vector3(0.44, 0.47, 0), _create_mat(Color("#ef4444"), 0.2, 0.3, 0.6))
			# Wheelie bar traseira
			_add_box(chassis_root, Vector3(0.30, 0.04, 0.04), Vector3(-0.72, 0.16, -0.18), _mat_chrome)
			_add_box(chassis_root, Vector3(0.30, 0.04, 0.04), Vector3(-0.72, 0.16, 0.18), _mat_chrome)

		"delorean":
			# Cunha afiada de aço escovado com teto inclinado e reator azul
			var mat_flux := _create_mat(accent, 0.1, 0.2, 2.2)
			_add_box(chassis_root, Vector3(1.14, 0.16, 0.66), Vector3(0, 0.21, 0), _mat_chrome, true)
			_add_wedge(chassis_root, Vector3(0.42, 0.16, 0.64), Vector3(0.40, 0.24, 0), _mat_chrome, 0.0, true)
			_add_sport_cabin(_mat_chrome, -0.08, 0.30, 0.17, 0.50, 0.29)
			_add_box(chassis_root, Vector3(1.10, 0.035, 0.69), Vector3(0, 0.22, 0), mat_flux)
			_add_box(chassis_root, Vector3(0.14, 0.14, 0.18), Vector3(-0.56, 0.33, -0.18), mat_flux)
			_add_box(chassis_root, Vector3(0.14, 0.14, 0.18), Vector3(-0.56, 0.33, 0.18), mat_flux)

		"skyline":
			# R34 GT-R com capô carbono, cabine esportiva e asa GT-R
			_add_box(chassis_root, Vector3(1.16, 0.20, 0.64), Vector3(0, 0.23, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.38, 0.025, 0.52), Vector3(0.35, 0.34, 0), _mat_dark)
			_add_sport_cabin(mat_body, -0.10, 0.32, 0.19, 0.52, 0.33)
			_add_box(chassis_root, Vector3(0.12, 0.04, 0.62), Vector3(-0.54, 0.49, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.04), Vector3(-0.54, 0.40, -0.24), _mat_dark)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.04), Vector3(-0.54, 0.40, 0.24), _mat_dark)

		"interceptor":
			# Interceptor V12 com cabine fastback, pods de mísseis duplos e bullbar
			_add_box(chassis_root, Vector3(1.18, 0.21, 0.66), Vector3(0, 0.24, 0), mat_body, true)
			_add_sport_cabin(mat_body, -0.10, 0.30, 0.19, 0.52, 0.34)
			_add_cyl(chassis_root, 0.085, 0.085, 0.44, Vector3(-0.08, 0.56, -0.26), _mat_dark, Vector3(0, 0, 90), 10)
			_add_cyl(chassis_root, 0.085, 0.085, 0.44, Vector3(-0.08, 0.56, 0.26), _mat_dark, Vector3(0, 0, 90), 10)
			_add_box(chassis_root, Vector3(0.08, 0.14, 0.68), Vector3(0.60, 0.24, 0), _mat_chrome)

		"f1":
			# Fórmula 1 esculpido: bico afilado (PrismMesh), sidepods, asas multi-plano, halo e capacete
			_add_box(chassis_root, Vector3(0.95, 0.15, 0.24), Vector3(-0.05, 0.19, 0), mat_body, true)
			_add_wedge(chassis_root, Vector3(0.45, 0.14, 0.22), Vector3(0.55, 0.16, 0), mat_body, 0.0, true)
			_add_box(chassis_root, Vector3(0.58, 0.17, 0.54), Vector3(-0.10, 0.21, 0), mat_body, true)
			# Asa dianteira + endplates
			_add_box(chassis_root, Vector3(0.18, 0.04, 0.82), Vector3(0.66, 0.13, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.20, 0.12, 0.03), Vector3(0.66, 0.17, -0.41), mat_accent)
			_add_box(chassis_root, Vector3(0.20, 0.12, 0.03), Vector3(0.66, 0.17, 0.41), mat_accent)
			# Asa traseira DRS + endplates
			_add_box(chassis_root, Vector3(0.16, 0.05, 0.70), Vector3(-0.60, 0.46, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.18, 0.24, 0.03), Vector3(-0.60, 0.36, -0.35), _mat_dark)
			_add_box(chassis_root, Vector3(0.18, 0.24, 0.03), Vector3(-0.60, 0.36, 0.35), _mat_dark)
			# Capacete do piloto
			_add_sphere(chassis_root, 0.10, Vector3(1.1, 1.0, 1.0), Vector3(-0.04, 0.34, 0), _create_mat(Color("#fde047"), 0.4, 0.15))

		"bugatti":
			# Hypercar esculpido bi-tom com nariz baixo inclinado, cabine em gota e linha neon
			var mat_neon := _create_mat(accent, 0.1, 0.2, 2.0)
			_add_box(chassis_root, Vector3(1.18, 0.18, 0.68), Vector3(0.02, 0.21, 0), mat_body, true)
			_add_wedge(chassis_root, Vector3(0.36, 0.14, 0.64), Vector3(0.50, 0.21, 0), mat_body, 0.0, true)
			_add_box(chassis_root, Vector3(0.56, 0.20, 0.66), Vector3(-0.28, 0.23, 0), _mat_dark)
			_add_sphere(chassis_root, 0.28, Vector3(1.45, 0.62, 0.86), Vector3(-0.04, 0.34, 0), _mat_glass)
			_add_box(chassis_root, Vector3(1.14, 0.035, 0.07), Vector3(0, 0.37, 0), mat_neon)
			_add_box(chassis_root, Vector3(0.14, 0.04, 0.64), Vector3(-0.56, 0.42, 0), mat_neon)

		_:
			_add_box(chassis_root, Vector3(1.10, 0.22, 0.62), Vector3(0, 0.24, 0), mat_body, true)
			_add_sport_cabin(mat_body, -0.08, 0.30, 0.18, 0.50, 0.35)

	# Faróis & lanternas emissivos
	_add_box(chassis_root, Vector3(0.05, 0.06, 0.14), Vector3(0.58, 0.23, -0.20), _mat_headlight)
	_add_box(chassis_root, Vector3(0.05, 0.06, 0.14), Vector3(0.58, 0.23, 0.20), _mat_headlight)
	_add_box(chassis_root, Vector3(0.05, 0.06, 0.16), Vector3(-0.58, 0.23, -0.20), _mat_taillight)
	_add_box(chassis_root, Vector3(0.05, 0.06, 0.16), Vector3(-0.58, 0.23, 0.20), _mat_taillight)

	# Chamas de Nitro suaves (só visíveis quando boosted)
	flame_l = _add_cyl(chassis_root, 0.01, 0.065, 0.34, Vector3(-0.76, 0.18, -0.16), _mat_flame, Vector3(0, 0, 90), 8)
	flame_r = _add_cyl(chassis_root, 0.01, 0.065, 0.34, Vector3(-0.76, 0.18, 0.16), _mat_flame, Vector3(0, 0, 90), 8)
	flame_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_l.visible = false
	flame_r.visible = false

	# Domo de escudo translúcido aditivo
	shield_mesh = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.76 * _base_star_scale
	sph.height = 1.12 * _base_star_scale
	sph.radial_segments = 16
	sph.rings = 10
	shield_mesh.mesh = sph
	shield_mesh.position = Vector3(0, 0.34, 0)
	shield_mesh.material_override = _mat_shield
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.visible = false
	add_child(shield_mesh)

	# Anel de stun limpo
	stun_ring = MeshInstance3D.new()
	var st_tor := TorusMesh.new()
	st_tor.inner_radius = 0.34
	st_tor.outer_radius = 0.40
	stun_ring.mesh = st_tor
	stun_ring.position = Vector3(0, 0.92 * _base_star_scale, 0)
	stun_ring.material_override = _mat_stun
	stun_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stun_ring.visible = false
	add_child(stun_ring)


func sync_visual_state(
	dt: float,
	is_moving: bool,
	boosted: bool,
	has_shield: bool,
	stunned: bool,
	hit_flash: float,
	jump_height: float,
	attack_anim: float = 0.0,
	_cast_anim: float = 0.0,
	is_melee: bool = true
) -> void:
	# Movimentação limpa e firme (zero tremedeira parada!)
	chassis_root.position.y = jump_height * 2.2
	chassis_root.rotation.z = -jump_height * 0.32 if jump_height > 0.01 else 0.0

	# Pequeno avanço no melee ou recuo leve no tiro
	if attack_anim > 0.0:
		chassis_root.position.x = sin(attack_anim * PI) * (0.16 if is_melee else -0.10)
	else:
		chassis_root.position.x = 0.0

	if is_moving:
		_wheel_spin += dt * (22.0 if boosted else 14.0)
		for w in wheels:
			w.rotation.y = _wheel_spin

	flame_l.visible = boosted
	flame_r.visible = boosted

	shield_mesh.visible = has_shield
	stun_ring.visible = stunned
	if stunned:
		stun_ring.rotation.y += dt * 4.5

	var use_flash: bool = hit_flash > 0.25
	for i in range(body_meshes.size()):
		body_meshes[i].material_override = _mat_flash if use_flash else base_materials[i]
