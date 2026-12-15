class_name CarModel3D
extends Node3D

## Construtor de modelos 3D articulados para os 12 carros icônicos do Turbo Tactics (2.5D).
## Orientação local do modelo: frente voltada para +X, altura em +Y, largura em Z.

var chassis_root: Node3D
var wheels: Array[MeshInstance3D] = []
var shield_mesh: MeshInstance3D
var stun_ring: MeshInstance3D
var flame_l: MeshInstance3D
var flame_r: MeshInstance3D
var star_aura: MeshInstance3D
var body_meshes: Array[MeshInstance3D] = []
var base_materials: Array[StandardMaterial3D] = []
var flash_material: StandardMaterial3D

var _wheel_spin: float = 0.0
var _bp: Dictionary = {}


static func create_for_blueprint(bp: Dictionary, star: int = 1) -> CarModel3D:
	var model := CarModel3D.new()
	model._bp = bp
	model._build_model(bp, star)
	return model


func _make_mat(col: Color, metallic: float = 0.35, roughness: float = 0.3, emission_strength: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_strength > 0.0:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = emission_strength
	return mat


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


func _add_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _build_model(bp: Dictionary, star: int) -> void:
	chassis_root = Node3D.new()
	add_child(chassis_root)

	flash_material = _make_mat(Color.WHITE, 0.0, 0.2, 1.5)

	var primary: Color = bp["primary"]
	var accent: Color = bp["accent"]
	var chassis: String = bp["chassis"]

	var mat_body := _make_mat(primary, 0.45, 0.24)
	var mat_accent := _make_mat(accent, 0.35, 0.3)
	var mat_glass := _make_mat(Color("#0f172a"), 0.8, 0.12)
	var mat_dark := _make_mat(Color("#1e293b"), 0.25, 0.65)
	var mat_chrome := _make_mat(Color("#e2e8f0"), 0.9, 0.18)
	var mat_tire := _make_mat(Color("#0b0f16"), 0.05, 0.85)
	var mat_headlight := _make_mat(Color("#fef9c3"), 0.0, 0.2, 2.2)
	var mat_taillight := _make_mat(Color("#ef4444"), 0.0, 0.2, 2.0)

	# Escala por estrela (1★ normal, 2★ +10%, 3★ +22%)
	var s_mult: float = 1.22 if star == 3 else (1.10 if star == 2 else 1.0)
	chassis_root.scale = Vector3.ONE * s_mult

	# Aura 3D no chão para carros 2★ e 3★
	if star >= 2:
		var aura_col := Color("#facc15", 0.55) if star == 3 else Color("#38bdf8", 0.45)
		var aura_mat := _make_mat(aura_col, 0.0, 0.4, 1.4)
		aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		star_aura = _add_cyl(self, 0.72 * s_mult, 0.03, Vector3(0, 0.02, 0), aura_mat)
		star_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Rodas 3D (com variação de tamanho por chassi)
	var w_rad: float = 0.20 if chassis in ["guincho", "fusca"] else (0.17 if chassis == "f1" else 0.16)
	var w_width: float = 0.15 if chassis in ["f1", "guincho"] else 0.11
	var w_z: float = 0.38 if chassis == "f1" else 0.34
	var wheel_offsets: Array[Vector3] = [
		Vector3(0.36, w_rad, -w_z),
		Vector3(0.36, w_rad, w_z),
		Vector3(-0.36, w_rad, -w_z),
		Vector3(-0.36, w_rad, w_z),
	]
	for wpos in wheel_offsets:
		var w := _add_cyl(chassis_root, w_rad, w_width, wpos, mat_tire, Vector3(90, 0, 0))
		# Calota central
		_add_cyl(w, w_rad * 0.52, w_width + 0.02, Vector3.ZERO, mat_chrome)
		wheels.append(w)

	# Modelagem 3D específica por carro icônico
	match chassis:
		"kombi":
			# Van clássica alta bi-tom + rack de teto + cruz de oficina
			_add_box(chassis_root, Vector3(1.06, 0.34, 0.64), Vector3(0, 0.30, 0), mat_body, true)
			_add_box(chassis_root, Vector3(1.02, 0.28, 0.60), Vector3(-0.01, 0.58, 0), mat_accent, true)
			_add_box(chassis_root, Vector3(0.08, 0.22, 0.54), Vector3(0.49, 0.56, 0), mat_glass)
			_add_box(chassis_root, Vector3(0.60, 0.05, 0.46), Vector3(-0.14, 0.74, 0), mat_dark)
			# Cruz verde no teto
			_add_box(chassis_root, Vector3(0.24, 0.04, 0.08), Vector3(-0.14, 0.77, 0), mat_body)
			_add_box(chassis_root, Vector3(0.08, 0.04, 0.24), Vector3(-0.14, 0.77, 0), mat_body)

		"fusca":
			# Fusca Baja com teto arredondado, para-lamas e motor traseiro exposto
			_add_box(chassis_root, Vector3(0.96, 0.22, 0.62), Vector3(0.02, 0.26, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.48, 0.26, 0.48), Vector3(-0.04, 0.48, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.50, 0.16, 0.44), Vector3(-0.02, 0.47, 0), mat_glass)
			# Motor traseiro cromado + gaiola Baja
			_add_box(chassis_root, Vector3(0.22, 0.20, 0.34), Vector3(-0.54, 0.30, 0), mat_chrome)
			_add_box(chassis_root, Vector3(0.26, 0.05, 0.42), Vector3(0.44, 0.22, 0), mat_dark)

		"opala":
			# Clássico longo com faixas SS pretas e para-choques cromados
			_add_box(chassis_root, Vector3(1.18, 0.22, 0.64), Vector3(0, 0.25, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.50, 0.20, 0.54), Vector3(-0.10, 0.44, 0), mat_glass)
			_add_box(chassis_root, Vector3(0.36, 0.18, 0.50), Vector3(-0.12, 0.46, 0), mat_body, true)
			# Faixas SS pretas no capô
			_add_box(chassis_root, Vector3(0.42, 0.02, 0.12), Vector3(0.32, 0.37, -0.13), mat_accent)
			_add_box(chassis_root, Vector3(0.42, 0.02, 0.12), Vector3(0.32, 0.37, 0.13), mat_accent)
			# Para-choques cromados
			_add_box(chassis_root, Vector3(0.08, 0.09, 0.66), Vector3(0.60, 0.22, 0), mat_chrome)
			_add_box(chassis_root, Vector3(0.08, 0.09, 0.66), Vector3(-0.60, 0.22, 0), mat_chrome)

		"lancer":
			# Evo Rally com entrada de ar, scoop no teto e aerofólio alto
			_add_box(chassis_root, Vector3(1.06, 0.22, 0.62), Vector3(0, 0.24, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.50, 0.20, 0.52), Vector3(-0.06, 0.44, 0), mat_glass)
			_add_box(chassis_root, Vector3(0.32, 0.19, 0.48), Vector3(-0.08, 0.46, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.18, 0.05, 0.20), Vector3(0.28, 0.37, 0), mat_dark)
			# Aerofólio traseiro alto
			_add_box(chassis_root, Vector3(0.12, 0.04, 0.64), Vector3(-0.50, 0.54, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.20, 0.05), Vector3(-0.50, 0.43, -0.24), mat_dark)
			_add_box(chassis_root, Vector3(0.05, 0.20, 0.05), Vector3(-0.50, 0.43, 0.24), mat_dark)

		"guincho":
			# Caminhão Guincho com cabine alta, giroflex e lança de gancho 3D!
			_add_box(chassis_root, Vector3(0.52, 0.46, 0.66), Vector3(0.32, 0.42, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.10, 0.20, 0.58), Vector3(0.54, 0.48, 0), mat_glass)
			# Giroflex luminoso no teto
			_add_box(chassis_root, Vector3(0.10, 0.08, 0.36), Vector3(0.32, 0.68, 0), _make_mat(Color("#facc15"), 0.1, 0.2, 2.2))
			# Plataforma traseira
			_add_box(chassis_root, Vector3(0.72, 0.16, 0.66), Vector3(-0.26, 0.28, 0), mat_accent)
			# Lança inclinada do guincho + gancho
			_add_box(chassis_root, Vector3(0.76, 0.08, 0.10), Vector3(-0.34, 0.54, 0), mat_chrome, false, Vector3(0, 0, -24))
			_add_cyl(chassis_root, 0.08, 0.08, Vector3(-0.68, 0.66, 0), _make_mat(Color("#f59e0b"), 0.5, 0.3, 0.8), Vector3(90, 0, 0))

		"supra":
			# Supra MK4 baixo e largo com capô longo e asa curva
			_add_box(chassis_root, Vector3(1.12, 0.20, 0.64), Vector3(0, 0.23, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.46, 0.18, 0.50), Vector3(-0.14, 0.40, 0), mat_glass)
			_add_box(chassis_root, Vector3(0.14, 0.04, 0.64), Vector3(-0.52, 0.48, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.05), Vector3(-0.52, 0.39, -0.26), mat_dark)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.05), Vector3(-0.52, 0.39, 0.26), mat_dark)

		"camaro":
			# Dragster com supercharger V8 gigante cromado no capô!
			_add_box(chassis_root, Vector3(1.14, 0.22, 0.66), Vector3(0, 0.24, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.44, 0.18, 0.52), Vector3(-0.16, 0.42, 0), mat_glass)
			# Supercharger V8 exposto
			_add_box(chassis_root, Vector3(0.30, 0.22, 0.24), Vector3(0.28, 0.44, 0), mat_chrome)
			_add_box(chassis_root, Vector3(0.12, 0.10, 0.20), Vector3(0.42, 0.48, 0), _make_mat(Color("#ef4444"), 0.2, 0.3, 0.6))

		"delorean":
			# Cunha de aço escovado com venezianas e núcleo azul brilhante
			var mat_flux := _make_mat(accent, 0.1, 0.2, 2.4)
			_add_box(chassis_root, Vector3(1.12, 0.18, 0.64), Vector3(0, 0.22, 0), mat_chrome, true)
			_add_box(chassis_root, Vector3(0.56, 0.18, 0.52), Vector3(-0.08, 0.38, 0), mat_glass)
			# Faixas laterais azuis + propulsores traseiros
			_add_box(chassis_root, Vector3(1.06, 0.04, 0.68), Vector3(0, 0.24, 0), mat_flux)
			_add_box(chassis_root, Vector3(0.14, 0.14, 0.18), Vector3(-0.56, 0.34, -0.18), mat_flux)
			_add_box(chassis_root, Vector3(0.14, 0.14, 0.18), Vector3(-0.56, 0.34, 0.18), mat_flux)

		"skyline":
			# R34 GT-R com capô de carbono, faixas prateadas e asa traseira
			_add_box(chassis_root, Vector3(1.12, 0.22, 0.62), Vector3(0, 0.24, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.38, 0.03, 0.52), Vector3(0.34, 0.36, 0), mat_dark)
			_add_box(chassis_root, Vector3(0.50, 0.19, 0.52), Vector3(-0.10, 0.42, 0), mat_glass)
			_add_box(chassis_root, Vector3(0.12, 0.04, 0.62), Vector3(-0.52, 0.50, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.05), Vector3(-0.52, 0.41, -0.24), mat_dark)
			_add_box(chassis_root, Vector3(0.05, 0.16, 0.05), Vector3(-0.52, 0.41, 0.24), mat_dark)

		"interceptor":
			# Interceptor V12 armado com pods de mísseis duplos no teto!
			_add_box(chassis_root, Vector3(1.14, 0.24, 0.66), Vector3(0, 0.25, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.48, 0.19, 0.52), Vector3(-0.10, 0.44, 0), mat_glass)
			# Pods de mísseis
			_add_cyl(chassis_root, 0.09, 0.44, Vector3(-0.08, 0.56, -0.26), mat_dark, Vector3(0, 0, 90))
			_add_cyl(chassis_root, 0.09, 0.44, Vector3(-0.08, 0.56, 0.26), mat_dark, Vector3(0, 0, 90))
			_add_box(chassis_root, Vector3(0.08, 0.14, 0.68), Vector3(0.58, 0.24, 0), mat_chrome)

		"f1":
			# Fórmula 1 inconfundível: bico longo, asas dianteira/traseira largas, halo e capacete
			_add_box(chassis_root, Vector3(1.24, 0.14, 0.24), Vector3(0.04, 0.18, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.54, 0.18, 0.54), Vector3(-0.06, 0.22, 0), mat_body, true)
			# Asa dianteira
			_add_box(chassis_root, Vector3(0.16, 0.05, 0.78), Vector3(0.62, 0.14, 0), mat_accent)
			# Asa traseira DRS
			_add_box(chassis_root, Vector3(0.16, 0.06, 0.68), Vector3(-0.58, 0.46, 0), mat_accent)
			_add_box(chassis_root, Vector3(0.06, 0.26, 0.06), Vector3(-0.56, 0.32, -0.26), mat_dark)
			_add_box(chassis_root, Vector3(0.06, 0.26, 0.06), Vector3(-0.56, 0.32, 0.26), mat_dark)
			# Capacete do piloto
			_add_cyl(chassis_root, 0.10, 0.14, Vector3(-0.04, 0.34, 0), _make_mat(Color("#fde047"), 0.4, 0.2))

		"bugatti":
			# Hypercar esculpido bi-tom com barra luminosa central e asa traseira ativa
			_add_box(chassis_root, Vector3(1.18, 0.20, 0.68), Vector3(0.06, 0.22, 0), mat_body, true)
			_add_box(chassis_root, Vector3(0.56, 0.22, 0.66), Vector3(-0.26, 0.24, 0), mat_dark)
			_add_box(chassis_root, Vector3(0.52, 0.18, 0.48), Vector3(-0.04, 0.38, 0), mat_glass)
			var mat_neon := _make_mat(accent, 0.1, 0.2, 2.2)
			_add_box(chassis_root, Vector3(1.14, 0.04, 0.08), Vector3(0, 0.39, 0), mat_neon)
			_add_box(chassis_root, Vector3(0.14, 0.04, 0.64), Vector3(-0.54, 0.42, 0), mat_neon)

		_:
			_add_box(chassis_root, Vector3(1.08, 0.24, 0.62), Vector3(0, 0.24, 0), mat_body, true)

	# Faróis & lanternas emissivos
	_add_box(chassis_root, Vector3(0.05, 0.07, 0.14), Vector3(0.56, 0.24, -0.20), mat_headlight)
	_add_box(chassis_root, Vector3(0.05, 0.07, 0.14), Vector3(0.56, 0.24, 0.20), mat_headlight)
	_add_box(chassis_root, Vector3(0.05, 0.07, 0.16), Vector3(-0.56, 0.24, -0.20), mat_taillight)
	_add_box(chassis_root, Vector3(0.05, 0.07, 0.16), Vector3(-0.56, 0.24, 0.20), mat_taillight)

	# Chamas de Nitro traseiras (visíveis quando acelerado)
	var mat_flame := _make_mat(Color("#38bdf8"), 0.0, 0.2, 3.0)
	flame_l = _add_cyl(chassis_root, 0.06, 0.34, Vector3(-0.74, 0.20, -0.15), mat_flame, Vector3(0, 0, 90))
	flame_r = _add_cyl(chassis_root, 0.06, 0.34, Vector3(-0.74, 0.20, 0.15), mat_flame, Vector3(0, 0, 90))
	flame_l.visible = false
	flame_r.visible = false

	# Domo de escudo translúcido
	var sh_mat := _make_mat(Color("#38bdf8", 0.24), 0.1, 0.15, 1.0)
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shield_mesh = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.78 * s_mult
	sph.height = 1.2 * s_mult
	shield_mesh.mesh = sph
	shield_mesh.position = Vector3(0, 0.35, 0)
	shield_mesh.material_override = sh_mat
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.visible = false
	add_child(shield_mesh)

	# Anel de stun acima do carro
	var st_mat := _make_mat(Color("#fde047"), 0.0, 0.2, 2.0)
	stun_ring = _add_cyl(self, 0.42, 0.04, Vector3(0, 0.95 * s_mult, 0), st_mat)
	stun_ring.visible = false


var _idle_phase: float = 0.0
var _prev_rot_y: float = 0.0
var _base_star_scale: float = 1.0


func sync_visual_state(
	dt: float,
	is_moving: bool,
	boosted: bool,
	has_shield: bool,
	stunned: bool,
	hit_flash: float,
	jump_height: float,
	attack_anim: float = 0.0,
	cast_anim: float = 0.0,
	is_melee: bool = true
) -> void:
	_idle_phase += dt * (28.0 if boosted else (19.0 if is_moving else 14.0))
	if _base_star_scale <= 0.01:
		_base_star_scale = chassis_root.scale.x

	# 1. Vibração viva do motor em ponto morto + suspensão!
	var engine_rumble: float = sin(_idle_phase) * (0.018 if boosted else 0.011)
	chassis_root.position.y = jump_height * 2.2 + maxf(0.0, engine_rumble)

	# 2. Lunge (investida melee) ou Recoil (recuo ao disparar)
	if attack_anim > 0.0:
		var kick: float = sin(attack_anim * PI) * (0.24 if is_melee else -0.16)
		chassis_root.position.x = kick
	else:
		chassis_root.position.x = lerpf(chassis_root.position.x, 0.0, minf(1.0, dt * 16.0))

	# 3. Pitch (empina ao acelerar/saltar) & Body Roll (inclina nas curvas/drift!)
	var target_pitch: float = -jump_height * 0.35 if jump_height > 0.01 else (0.09 if boosted else (0.04 if is_moving else 0.0))
	if attack_anim > 0.0 and not is_melee:
		target_pitch += 0.08 * attack_anim
	var rot_delta: float = angle_difference(_prev_rot_y, rotation.y)
	_prev_rot_y = rotation.y
	var target_roll: float = clampf(rot_delta * 2.8, -0.22, 0.22)

	chassis_root.rotation.z = lerpf(chassis_root.rotation.z, target_pitch, minf(1.0, dt * 12.0))
	chassis_root.rotation.x = lerpf(chassis_root.rotation.x, target_roll, minf(1.0, dt * 10.0))

	# 4. Pulso de escala ao soltar habilidade
	var cast_boost: float = 1.0 + sin(cast_anim * PI) * 0.18 if cast_anim > 0.0 else 1.0
	chassis_root.scale = Vector3.ONE * (_base_star_scale * cast_boost)

	if is_moving:
		_wheel_spin += dt * (26.0 if boosted else 15.0)
		for w in wheels:
			w.rotation.y = _wheel_spin

	flame_l.visible = boosted
	flame_r.visible = boosted
	if boosted:
		var fl: float = 0.85 + randf() * 0.65
		flame_l.scale = Vector3(1, fl, 1)
		flame_r.scale = Vector3(1, fl, 1)

	shield_mesh.visible = has_shield
	if has_shield:
		shield_mesh.rotation.y += dt * 1.4

	stun_ring.visible = stunned
	if stunned:
		stun_ring.rotation.y += dt * 6.5

	if star_aura != null:
		star_aura.rotation.y += dt * 1.6

	var use_flash: bool = hit_flash > 0.25 or cast_anim > 0.65
	for i in range(body_meshes.size()):
		body_meshes[i].material_override = flash_material if use_flash else base_materials[i]
