class_name CarModel3D
extends Node3D

## Carrega modelos 3D reais (.glb — Kenney Car Kit CC0) para os 12 carros do Turbo Tactics,
## com rodas animadas, aura de estrelas (★★ / ★★★), chamas de Nitro, domo de escudo e flash de impacto.
## Orientação local: frente = +X, altura = +Y, largura = Z.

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

var _wheel_spin: float = 0.0
var _base_star_scale: float = 1.0

static var _scene_cache: Dictionary = {}
static var _mat_flash: StandardMaterial3D
static var _mat_flame: StandardMaterial3D
static var _mat_shield: StandardMaterial3D
static var _mat_stun: StandardMaterial3D


static func _ensure_shared_mats() -> void:
	if _mat_flash != null:
		return
	_mat_flash = _create_mat(Color.WHITE, 0.0, 0.2, 1.4, false)
	_mat_flame = _create_mat(Color("#38bdf8"), 0.0, 0.2, 2.8, true)
	_mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_shield = _create_mat(Color("#38bdf8", 0.22), 0.1, 0.15, 1.0, true)
	_mat_shield.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_stun = _create_mat(Color("#fde047"), 0.0, 0.2, 2.2, false)


static func _create_mat(col: Color, metallic: float = 0.3, roughness: float = 0.3, emission: float = 0.0, alpha: bool = false) -> StandardMaterial3D:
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


func _build_model(bp: Dictionary, star: int) -> void:
	chassis_root = Node3D.new()
	add_child(chassis_root)

	_base_star_scale = 1.20 if star == 3 else (1.09 if star == 2 else 1.0)
	chassis_root.scale = Vector3.ONE * _base_star_scale

	# Instancia o modelo 3D .glb real do carro!
	var chassis: String = bp["chassis"]
	var packed: PackedScene = _get_packed_scene(chassis)
	if packed != null:
		var glb_inst: Node3D = packed.instantiate()
		# Modelos Kenney têm frente em +Z; girar +90° em Y alinha a frente com +X
		glb_inst.rotation_degrees.y = 90.0
		var scale_adj: float = BASE_GLB_SCALE * (0.90 if chassis in ["kombi", "guincho", "camaro"] else 1.0)
		glb_inst.scale = Vector3.ONE * scale_adj
		chassis_root.add_child(glb_inst)
		_collect_parts(glb_inst)
	else:
		# Fallback seguro caso algum arquivo não carregue
		var fallback := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.1, 0.35, 0.6)
		fallback.mesh = bm
		fallback.position.y = 0.22
		fallback.material_override = _create_mat(bp["primary"])
		chassis_root.add_child(fallback)
		mesh_instances.append(fallback)

	# Aro discreto de estrela no chão (2★ ciano, 3★ dourado)
	if star >= 2:
		var aura_col := Color("#facc15", 0.72) if star == 3 else Color("#38bdf8", 0.58)
		var aura_mi := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.64 * _base_star_scale
		tor.outer_radius = 0.72 * _base_star_scale
		aura_mi.mesh = tor
		aura_mi.position = Vector3(0, 0.03, 0)
		aura_mi.material_override = _create_mat(aura_col, 0.1, 0.2, 1.6, true)
		aura_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(aura_mi)

	# Chamas suaves de Nitro traseiras (só visíveis quando boosted)
	var f_mesh := CylinderMesh.new()
	f_mesh.top_radius = 0.008
	f_mesh.bottom_radius = 0.065
	f_mesh.height = 0.36
	f_mesh.radial_segments = 8

	flame_l = MeshInstance3D.new()
	flame_l.mesh = f_mesh
	flame_l.position = Vector3(-0.74, 0.20, -0.16)
	flame_l.rotation_degrees = Vector3(0, 0, 90)
	flame_l.material_override = _mat_flame
	flame_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_l.visible = false
	chassis_root.add_child(flame_l)

	flame_r = MeshInstance3D.new()
	flame_r.mesh = f_mesh
	flame_r.position = Vector3(-0.74, 0.20, 0.16)
	flame_r.rotation_degrees = Vector3(0, 0, 90)
	flame_r.material_override = _mat_flame
	flame_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_r.visible = false
	chassis_root.add_child(flame_r)

	# Domo de escudo translúcido aditivo
	shield_mesh = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.78 * _base_star_scale
	sph.height = 1.18 * _base_star_scale
	sph.radial_segments = 16
	sph.rings = 10
	shield_mesh.mesh = sph
	shield_mesh.position = Vector3(0, 0.36, 0)
	shield_mesh.material_override = _mat_shield
	shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mesh.visible = false
	add_child(shield_mesh)

	# Anel de stun acima do carro
	stun_ring = MeshInstance3D.new()
	var st_tor := TorusMesh.new()
	st_tor.inner_radius = 0.34
	st_tor.outer_radius = 0.40
	stun_ring.mesh = st_tor
	stun_ring.position = Vector3(0, 0.98 * _base_star_scale, 0)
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
	is_melee: bool = true
) -> void:
	chassis_root.position.y = jump_height * 2.2
	chassis_root.rotation.z = -jump_height * 0.32 if jump_height > 0.01 else 0.0

	if attack_anim > 0.0:
		chassis_root.position.x = sin(attack_anim * PI) * (0.16 if is_melee else -0.10)
	else:
		chassis_root.position.x = 0.0

	if is_moving:
		_wheel_spin += dt * (20.0 if boosted else 13.0)
		for w in wheels:
			w.rotation.x = _wheel_spin

	flame_l.visible = boosted
	flame_r.visible = boosted
	shield_mesh.visible = has_shield
	stun_ring.visible = stunned
	if stunned:
		stun_ring.rotation.y += dt * 4.5

	var use_flash: bool = hit_flash > 0.25
	for mi in mesh_instances:
		mi.material_override = _mat_flash if use_flash else null
