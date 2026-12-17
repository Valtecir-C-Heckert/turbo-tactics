class_name CarModel3D
extends Node3D

## Carros Mad Max 3D: combina os 12 modelos .glb reais com kitbashing pós-apocalíptico
## (aríetes com espinhos, metralhadoras, lança-foguetes, arpão, barris de óleo, bobinas Tesla,
## lança-chamas, gaiolas soldadas), textura de aço enferrujado e animações fluidas de combate!

const MODEL_PATHS: Dictionary = {
	"kombi": "res://assets/models/kombi.glb",
	"fusca": "res://assets/models/fusca.glb",
	"opala": "res://assets/models/opala.glb",
	"lancer": "res://assets/models/lancer.glb",
	"guincho": "res://assets/models/guincho.glb",
	"supra": "res://assets/models/supra.glb",
	"camaro": "res://assets/models/camaro.glb",
	"delorean": "res://assets/models/delorean.glb",
	"skyline": "res://assets/models/skyline.glb",
	"interceptor": "res://assets/models/interceptor.glb",
	"f1": "res://assets/models/f1.glb",
	"bugatti": "res://assets/models/bugatti.glb",
}

const BASE_GLB_SCALE: float = 0.48

var chassis_root: Node3D
var wheels: Array[Node3D] = []
var mesh_instances: Array[MeshInstance3D] = []
var shield_mesh: MeshInstance3D
var stun_ring: MeshInstance3D
var flame_l: MeshInstance3D
var flame_r: MeshInstance3D
var muzzle_flash: MeshInstance3D
var contact_shadow: MeshInstance3D
var headlight_root: Node3D

var _wheel_spin: float = 0.0
var _base_star_scale: float = 1.0

static var _scene_cache: Dictionary = {}
static var _mat_rust: StandardMaterial3D
static var _mat_chrome: StandardMaterial3D
static var _mat_gunmetal: StandardMaterial3D
static var _mat_hazard: StandardMaterial3D
static var _mat_flash: StandardMaterial3D
static var _mat_charred: StandardMaterial3D
static var _mat_flame: StandardMaterial3D
static var _mat_muzzle: StandardMaterial3D
static var _mat_shield: StandardMaterial3D
static var _mat_stun: StandardMaterial3D
static var _mat_contact_shadow: StandardMaterial3D
static var _mat_headlight: StandardMaterial3D


static func _ensure_shared_mats() -> void:
	if _mat_rust != null:
		return
	var rust_tex = load("res://assets/textures/rusted_steel.png")
	_mat_rust = StandardMaterial3D.new()
	if rust_tex is Texture2D:
		_mat_rust.albedo_texture = rust_tex
	else:
		_mat_rust.albedo_color = Color("#7c4328")
	_mat_rust.metallic = 0.65
	_mat_rust.roughness = 0.58

	var hz_tex = load("res://assets/textures/hazard_stripe.png")
	_mat_hazard = StandardMaterial3D.new()
	if hz_tex is Texture2D:
		_mat_hazard.albedo_texture = hz_tex
	else:
		_mat_hazard.albedo_color = Color("#d97706")
	_mat_hazard.roughness = 0.6

	_mat_chrome = _create_mat(Color("#cbd5e1"), 0.92, 0.18)
	_mat_gunmetal = _create_mat(Color("#262b33"), 0.78, 0.42)
	_mat_flash = _create_mat(Color("#fff7ed"), 0.0, 0.2, 1.4, false)
	_mat_charred = _create_mat(Color("#121010"), 0.1, 0.95, 0.0, false)

	_mat_flame = _create_mat(Color("#f97316"), 0.0, 0.2, 3.0, true)
	_mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_muzzle = _create_mat(Color("#fde047"), 0.0, 0.2, 3.2, true)
	_mat_muzzle.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_muzzle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_shield = _create_mat(Color("#38bdf8", 0.22), 0.1, 0.15, 1.0, true)
	_mat_shield.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_stun = _create_mat(Color("#38bdf8"), 0.0, 0.2, 2.4, false)

	# Sombra de contato macia sob os pneus
	_mat_contact_shadow = StandardMaterial3D.new()
	var puff_tex = load("res://assets/textures/vfx_soft_puff.png")
	if puff_tex is Texture2D:
		_mat_contact_shadow.albedo_texture = puff_tex
	_mat_contact_shadow.albedo_color = Color(0.02, 0.01, 0.01, 0.68)
	_mat_contact_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_contact_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_contact_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	# Feixe discreto de farol projetado no asfalto
	_mat_headlight = StandardMaterial3D.new()
	var jet_tex = load("res://assets/textures/vfx_flame_jet.png")
	if jet_tex is Texture2D:
		_mat_headlight.albedo_texture = jet_tex
	_mat_headlight.albedo_color = Color(1.0, 0.92, 0.74, 0.16)
	_mat_headlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_headlight.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_headlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_headlight.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_headlight.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


static func _create_mat(col: Color, metallic: float = 0.4, roughness: float = 0.35, emission: float = 0.0, alpha: bool = false) -> StandardMaterial3D:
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


static func _get_packed_scene(chassis: String) -> PackedScene:
	if _scene_cache.has(chassis):
		return _scene_cache[chassis]
	var path: String = MODEL_PATHS.get(chassis, MODEL_PATHS["opala"])
	var res = load(path)
	if res is PackedScene:
		_scene_cache[chassis] = res
		return res
	return null


static func create_for_blueprint(bp: Dictionary, star: int = 1) -> CarModel3D:
	_ensure_shared_mats()
	var model := CarModel3D.new()
	model._build_model(bp, star)
	return model


func _add_part_box(sz: Vector3, pos: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	chassis_root.add_child(mi)
	return mi


func _add_part_cyl(rt: float, rb: float, h: float, pos: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO, segs: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	chassis_root.add_child(mi)
	return mi


func _add_spiked_ram(width: float = 0.68, spikes: int = 4) -> void:
	# Aríete de aço enferrujado Mad Max na frente do carro!
	_add_part_box(Vector3(0.14, 0.22, width), Vector3(0.68, 0.20, 0.0), _mat_rust, Vector3(0, 0, -18))
	for i in range(spikes):
		var z: float = lerpf(-width * 0.42, width * 0.42, float(i) / maxf(1.0, float(spikes - 1)))
		_add_part_cyl(0.006, 0.045, 0.24, Vector3(0.82, 0.19, z), _mat_chrome, Vector3(0, 0, -90), 6)


func _attach_madmax_kitbash(chassis: String) -> void:
	# Blindagem lateral de sucata soldada em todos os carros
	_add_part_box(Vector3(0.62, 0.09, 0.05), Vector3(0.0, 0.24, -0.37), _mat_rust)
	_add_part_box(Vector3(0.62, 0.09, 0.05), Vector3(0.0, 0.24, 0.37), _mat_rust)

	match chassis:
		"guincho":
			# Aríete pesado + Canhão de Arpão no teto!
			_add_spiked_ram(0.76, 5)
			_add_part_box(Vector3(0.32, 0.18, 0.26), Vector3(-0.18, 0.66, 0.0), _mat_gunmetal)
			_add_part_cyl(0.045, 0.055, 0.62, Vector3(0.16, 0.72, 0.0), _mat_chrome, Vector3(0, 0, -90))
			_add_part_cyl(0.01, 0.08, 0.22, Vector3(0.52, 0.72, 0.0), _create_mat(Color("#facc15"), 0.8, 0.2, 1.2), Vector3(0, 0, -90), 6)

		"kombi":
			# Oficina Móvel: placa blindada + gerador verde no teto
			_add_spiked_ram(0.66, 3)
			_add_part_box(Vector3(0.50, 0.12, 0.42), Vector3(-0.08, 0.86, 0.0), _mat_rust)
			var green_glow := _create_mat(Color("#4ade80"), 0.2, 0.2, 2.2)
			_add_part_box(Vector3(0.28, 0.06, 0.08), Vector3(-0.08, 0.94, 0.0), green_glow)
			_add_part_box(Vector3(0.08, 0.06, 0.28), Vector3(-0.08, 0.94, 0.0), green_glow)

		"fusca":
			# Salto do Cânion: gaiola soldada + foguetes de salto traseiros + espinhos
			_add_spiked_ram(0.62, 3)
			_add_part_cyl(0.06, 0.075, 0.36, Vector3(-0.56, 0.34, -0.18), _mat_gunmetal, Vector3(0, 0, 75))
			_add_part_cyl(0.06, 0.075, 0.36, Vector3(-0.56, 0.34, 0.18), _mat_gunmetal, Vector3(0, 0, 75))
			_add_part_box(Vector3(0.42, 0.05, 0.44), Vector3(-0.04, 0.68, 0.0), _mat_rust)

		"opala":
			# Barril de Óleo: aríete pá-carregadeira + 2 barris de óleo enferrujados atrás
			_add_spiked_ram(0.74, 5)
			_add_part_cyl(0.12, 0.12, 0.26, Vector3(-0.46, 0.46, -0.15), _mat_hazard, Vector3(0, 0, 0), 10)
			_add_part_cyl(0.12, 0.12, 0.26, Vector3(-0.46, 0.46, 0.15), _mat_rust, Vector3(0, 0, 0), 10)

		"lancer":
			# Chuva de Estilhaços: torre dupla de escopetas de sucata no teto!
			_add_spiked_ram(0.66, 4)
			_add_part_box(Vector3(0.24, 0.12, 0.32), Vector3(-0.04, 0.72, 0.0), _mat_gunmetal)
			_add_part_cyl(0.035, 0.04, 0.46, Vector3(0.22, 0.74, -0.09), _mat_chrome, Vector3(0, 0, -90))
			_add_part_cyl(0.035, 0.04, 0.46, Vector3(0.22, 0.74, 0.09), _mat_chrome, Vector3(0, 0, -90))

		"supra":
			# Drift Incendiário: lança-chamas duplos laterais + asa serrilhada de sucata
			_add_spiked_ram(0.66, 4)
			_add_part_cyl(0.045, 0.055, 0.42, Vector3(0.14, 0.34, -0.40), _mat_gunmetal, Vector3(0, 0, -90))
			_add_part_cyl(0.045, 0.055, 0.42, Vector3(0.14, 0.34, 0.40), _mat_gunmetal, Vector3(0, 0, -90))
			_add_part_box(Vector3(0.14, 0.04, 0.72), Vector3(-0.56, 0.54, 0.0), _mat_hazard)

		"camaro":
			# Baforada V8: supercharger gigante cromado + 2 chaminés verticais de escapamento!
			_add_spiked_ram(0.74, 4)
			_add_part_box(Vector3(0.32, 0.22, 0.24), Vector3(0.30, 0.52, 0.0), _mat_chrome)
			_add_part_cyl(0.045, 0.055, 0.56, Vector3(-0.24, 0.72, -0.34), _mat_chrome, Vector3(-12, 0, 14))
			_add_part_cyl(0.045, 0.055, 0.56, Vector3(-0.24, 0.72, 0.34), _mat_chrome, Vector3(12, 0, 14))

		"delorean":
			# Sobrecarga Tesla: 2 bobinas Tesla emissivas ciano no teto!
			_add_spiked_ram(0.64, 3)
			var cyan_coil := _create_mat(Color("#06b6d4"), 0.2, 0.2, 2.5)
			_add_part_cyl(0.05, 0.08, 0.36, Vector3(-0.18, 0.74, -0.16), _mat_chrome)
			_add_part_cyl(0.05, 0.08, 0.36, Vector3(-0.18, 0.74, 0.16), _mat_chrome)
			_add_part_cyl(0.10, 0.10, 0.06, Vector3(-0.18, 0.94, -0.16), cyan_coil)
			_add_part_cyl(0.10, 0.10, 0.06, Vector3(-0.18, 0.94, 0.16), cyan_coil)

		"skyline":
			# Cortina Nitro: cilindros de fumaça/nitro no porta-malas + grade blindada
			_add_spiked_ram(0.66, 4)
			var nitro_mat := _create_mat(Color("#38bdf8"), 0.5, 0.2, 1.2)
			_add_part_cyl(0.07, 0.07, 0.32, Vector3(-0.46, 0.46, -0.14), nitro_mat, Vector3(0, 0, 90))
			_add_part_cyl(0.07, 0.07, 0.32, Vector3(-0.46, 0.46, 0.14), nitro_mat, Vector3(0, 0, 90))

		"interceptor":
			# Salva de Foguetes: bateria lança-mísseis de guerra no teto!
			_add_spiked_ram(0.72, 5)
			_add_part_box(Vector3(0.36, 0.22, 0.40), Vector3(-0.08, 0.72, 0.0), _mat_gunmetal)
			var red_tip := _create_mat(Color("#ef4444"), 0.2, 0.3, 1.6)
			for rz in [-0.12, 0.0, 0.12]:
				_add_part_cyl(0.045, 0.045, 0.14, Vector3(0.14, 0.76, rz), red_tip, Vector3(0, 0, -90))

		"f1":
			# Lâmina Supersônica: foices de aço dianteiras + barbatana plasma ciano
			_add_spiked_ram(0.84, 5)
			var plasma := _create_mat(Color("#06b6d4"), 0.2, 0.2, 2.4)
			_add_part_box(Vector3(0.55, 0.24, 0.04), Vector3(-0.18, 0.52, 0.0), plasma)

		"bugatti":
			# Turbina de Vácuo: reator azul gigante traseiro + lâminas laterais
			_add_spiked_ram(0.74, 5)
			var vortex := _create_mat(Color("#38bdf8"), 0.3, 0.2, 2.6)
			_add_part_cyl(0.18, 0.22, 0.34, Vector3(-0.44, 0.46, 0.0), _mat_gunmetal, Vector3(0, 0, 90))
			_add_part_cyl(0.14, 0.14, 0.06, Vector3(-0.62, 0.46, 0.0), vortex, Vector3(0, 0, 90))


func _build_model(bp: Dictionary, star: int) -> void:
	chassis_root = Node3D.new()
	add_child(chassis_root)

	_base_star_scale = 1.18 if star == 3 else (1.08 if star == 2 else 1.0)
	chassis_root.scale = Vector3.ONE * _base_star_scale

	var chassis: String = bp["chassis"]
	var packed: PackedScene = _get_packed_scene(chassis)
	if packed != null:
		var glb_inst: Node3D = packed.instantiate()
		glb_inst.rotation_degrees.y = 90.0
		var scale_adj: float = BASE_GLB_SCALE * (0.90 if chassis in ["kombi", "guincho", "camaro"] else 1.0)
		glb_inst.scale = Vector3.ONE * scale_adj
		chassis_root.add_child(glb_inst)
		_collect_parts(glb_inst)

	# Aplica blindagem, aríetes com espinhos e armas Mad Max específicas de cada carro!
	_attach_madmax_kitbash(chassis)

	# Sombra de contato suave sob os pneus (fica no asfalto mesmo durante saltos)
	contact_shadow = MeshInstance3D.new()
	var sh_q := QuadMesh.new()
	sh_q.size = Vector2(1.75 * _base_star_scale, 1.18 * _base_star_scale)
	sh_q.orientation = PlaneMesh.FACE_Y
	contact_shadow.mesh = sh_q
	contact_shadow.position = Vector3(0.0, 0.018, 0.0)
	contact_shadow.material_override = _mat_contact_shadow
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(contact_shadow)

	# Feixe discreto de faróis projetado no asfalto à frente do carro
	headlight_root = Node3D.new()
	var hl_q := QuadMesh.new()
	hl_q.size = Vector2(0.85 * _base_star_scale, 0.34 * _base_star_scale)
	hl_q.orientation = PlaneMesh.FACE_Y
	for hz_sign in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		hl.mesh = hl_q
		hl.position = Vector3(1.02 * _base_star_scale, 0.032, hz_sign * 0.22 * _base_star_scale)
		hl.rotation_degrees.y = 180.0
		hl.material_override = _mat_headlight
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		headlight_root.add_child(hl)
	add_child(headlight_root)

	# Aro discreto de estrela no chão (2★ âmbar, 3★ dourado)
	if star >= 2:
		var aura_col := Color("#facc15", 0.78) if star == 3 else Color("#f97316", 0.62)
		var aura_mi := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.66 * _base_star_scale
		tor.outer_radius = 0.74 * _base_star_scale
		aura_mi.mesh = tor
		aura_mi.position = Vector3(0, 0.03, 0)
		aura_mi.material_override = _create_mat(aura_col, 0.1, 0.2, 1.6, true)
		aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(aura_mi)

	# Chamas de escapamento Nitro (laranja Mad Max)
	var f_mesh := CylinderMesh.new()
	f_mesh.top_radius = 0.008
	f_mesh.bottom_radius = 0.075
	f_mesh.height = 0.42
	f_mesh.radial_segments = 8

	flame_l = MeshInstance3D.new()
	flame_l.mesh = f_mesh
	flame_l.position = Vector3(-0.78, 0.22, -0.17)
	flame_l.rotation_degrees = Vector3(0, 0, 90)
	flame_l.material_override = _mat_flame
	flame_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_l.visible = false
	chassis_root.add_child(flame_l)

	flame_r = MeshInstance3D.new()
	flame_r.mesh = f_mesh
	flame_r.position = Vector3(-0.78, 0.22, 0.17)
	flame_r.rotation_degrees = Vector3(0, 0, 90)
	flame_r.material_override = _mat_flame
	flame_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_r.visible = false
	chassis_root.add_child(flame_r)

	# Clarão de disparo (Muzzle Flash 3D) na frente da arma
	muzzle_flash = MeshInstance3D.new()
	var msph := SphereMesh.new()
	msph.radius = 0.20
	msph.height = 0.34
	muzzle_flash.mesh = msph
	muzzle_flash.position = Vector3(0.75, 0.46, 0.0)
	muzzle_flash.material_override = _mat_muzzle
	muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_flash.visible = false
	chassis_root.add_child(muzzle_flash)

	# Domo de escudo
	shield_mesh = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.80 * _base_star_scale
	sph.height = 1.22 * _base_star_scale
	sph.radial_segments = 16
	sph.rings = 10
	shield_mesh.mesh = sph
	shield_mesh.position = Vector3(0, 0.36, 0)
	shield_mesh.material_override = _mat_shield
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.visible = false
	add_child(shield_mesh)

	# Anel de paralisia EMP/Stun
	stun_ring = MeshInstance3D.new()
	var st_tor := TorusMesh.new()
	st_tor.inner_radius = 0.36
	st_tor.outer_radius = 0.42
	stun_ring.mesh = st_tor
	stun_ring.position = Vector3(0, 1.02 * _base_star_scale, 0)
	stun_ring.material_override = _mat_stun
	stun_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stun_ring.visible = false
	add_child(stun_ring)


func _collect_parts(node: Node) -> void:
	if node is Node3D and "wheel" in node.name.to_lower():
		wheels.append(node)
	if node is MeshInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh_instances.append(node)
	for child in node.get_children():
		_collect_parts(child)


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
	is_melee: bool = true,
	wheelie_anim: float = 0.0,
	spin_anim: float = 0.0,
	death_anim: float = 0.0
) -> void:
	# Animação de destruição (capota de leve e escurece antes de sumir!)
	if death_anim > 0.0:
		var prog: float = 1.0 - death_anim
		chassis_root.position.y = sin(prog * PI) * 0.45
		chassis_root.rotation.x = prog * 0.55
		chassis_root.rotation.z = prog * 0.25
		flame_l.visible = false
		flame_r.visible = false
		muzzle_flash.visible = false
		shield_mesh.visible = false
		stun_ring.visible = false
		if headlight_root != null:
			headlight_root.visible = false
		for mi in mesh_instances:
			mi.material_override = _mat_charred
		return

	chassis_root.position.y = jump_height * 2.2
	if contact_shadow != null:
		var sh_sc: float = clampf(1.0 - jump_height * 0.35, 0.55, 1.0)
		contact_shadow.scale = Vector3(sh_sc, 1.0, sh_sc)
	if headlight_root != null:
		headlight_root.visible = jump_height < 0.08
	# Pitch suave para salto (Fusca Baja) OU empinada V8 (Camaro Dragster)
	var pitch: float = 0.0
	if jump_height > 0.01:
		pitch = -jump_height * 0.34
	elif wheelie_anim > 0.0:
		pitch = sin(wheelie_anim * PI) * 0.32
	chassis_root.rotation.z = pitch
	chassis_root.rotation.x = 0.0
	# Giro 360° limpo no Drift Incendiário (Supra MK4)
	chassis_root.rotation.y = (1.0 - spin_anim) * TAU if spin_anim > 0.0 else 0.0

	if attack_anim > 0.0:
		chassis_root.position.x = sin(attack_anim * PI) * (0.20 if is_melee else -0.12)
	else:
		chassis_root.position.x = 0.0

	if is_moving:
		_wheel_spin += dt * (22.0 if boosted else 14.0)
		for w in wheels:
			w.rotation.x = _wheel_spin

	flame_l.visible = boosted or wheelie_anim > 0.0
	flame_r.visible = boosted or wheelie_anim > 0.0
	muzzle_flash.visible = (not is_melee and attack_anim > 0.6)
	shield_mesh.visible = has_shield
	stun_ring.visible = stunned
	if stunned:
		stun_ring.rotation.y += dt * 4.5

	var use_flash: bool = hit_flash > 0.25
	for mi in mesh_instances:
		mi.material_override = _mat_flash if use_flash else null
