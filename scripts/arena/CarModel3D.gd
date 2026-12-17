class_name CarModel3D
extends Node3D

## Carros Mad Max 3D com silhuetas únicas para cada um dos 12 modelos:
## - Lataria repintada na cor do GRUPO (Facção) via car_paint.gdshader (preservando vidros/pneus/faróis).
## - Armas, acessórios e brilhos energéticos na cor da CLASSE (Função).
## - Evolução física nítida de Estrelas:
##     1★ (1.00x): pintura fosca desgastada + silhueta base característica
##     2★ (1.13x): pintura metálica + placas cromadas laterais + barra luminosa da Classe + escape extra
##     3★ (1.28x): LENDA DOURADA — acabamento ouro/Fresnel, blindagem dourada, estabilizadores,
##                 chamas de escapamento permanentes e duplo aro dourado giratório no chão!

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

# Proporções distintas por chassi: Vector3(largura, altura, comprimento) antes da rotação Y +90°
const CHASSIS_SCALES: Dictionary = {
	"kombi": Vector3(0.50, 0.58, 0.52),
	"fusca": Vector3(0.52, 0.48, 0.44),
	"guincho": Vector3(0.56, 0.58, 0.58),
	"lancer": Vector3(0.49, 0.44, 0.50),
	"supra": Vector3(0.55, 0.41, 0.54),
	"skyline": Vector3(0.50, 0.45, 0.51),
	"opala": Vector3(0.54, 0.46, 0.55),
	"camaro": Vector3(0.50, 0.44, 0.58),
	"interceptor": Vector3(0.52, 0.43, 0.57),
	"delorean": Vector3(0.52, 0.40, 0.55),
	"f1": Vector3(0.58, 0.35, 0.63),
	"bugatti": Vector3(0.60, 0.43, 0.57),
}

var chassis_root: Node3D
var wheels: Array[Node3D] = []
var body_meshes: Array[MeshInstance3D] = []
var _paint_mat: ShaderMaterial = null
var _star_level: int = 1
var _star_aura_node: Node3D = null
var _animated_prop: Node3D = null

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
static var _colormap_tex: Texture2D = null
static var _paint_shader: Shader = null
static var _mat_rust: StandardMaterial3D
static var _mat_chrome: StandardMaterial3D
static var _mat_gold: StandardMaterial3D
static var _mat_gunmetal: StandardMaterial3D
static var _mat_hazard: StandardMaterial3D
static var _mat_flame: StandardMaterial3D
static var _mat_muzzle: StandardMaterial3D
static var _mat_shield: StandardMaterial3D
static var _mat_stun: StandardMaterial3D
static var _mat_contact_shadow: StandardMaterial3D
static var _mat_headlight: StandardMaterial3D


static func _ensure_shared_mats() -> void:
	if _mat_rust != null:
		return
	_paint_shader = load("res://assets/shaders/car_paint.gdshader")
	_colormap_tex = load("res://assets/models/opala_colormap.png")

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

	_mat_chrome = _create_mat(Color("#e2e8f0"), 0.94, 0.16)
	_mat_gold = _create_mat(Color("#facc15"), 0.92, 0.20, 0.35)
	_mat_gunmetal = _create_mat(Color("#262b33"), 0.78, 0.42)

	_mat_flame = _create_mat(Color("#f97316"), 0.0, 0.2, 3.0, true)
	_mat_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_muzzle = _create_mat(Color("#fde047"), 0.0, 0.2, 3.2, true)
	_mat_muzzle.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_muzzle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_shield = _create_mat(Color("#38bdf8", 0.22), 0.1, 0.15, 1.0, true)
	_mat_shield.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_stun = _create_mat(Color("#38bdf8"), 0.0, 0.2, 2.4, false)

	_mat_contact_shadow = StandardMaterial3D.new()
	var puff_tex = load("res://assets/textures/vfx_soft_puff.png")
	if puff_tex is Texture2D:
		_mat_contact_shadow.albedo_texture = puff_tex
	_mat_contact_shadow.albedo_color = Color(0.02, 0.01, 0.01, 0.68)
	_mat_contact_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_contact_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_contact_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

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


func _add_part_box(sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	(parent if parent != null else chassis_root).add_child(mi)
	return mi


func _add_part_cyl(rt: float, rb: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 10, parent: Node3D = null) -> MeshInstance3D:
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
	(parent if parent != null else chassis_root).add_child(mi)
	return mi


func _add_part_sph(radius: float, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 8
	mi.mesh = sm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else chassis_root).add_child(mi)
	return mi


# ================= SILHUETAS 3D ÚNICAS DOS 12 CARROS =================

func _attach_unique_silhouette(chassis: String, group_col: Color, role_col: Color, star: int) -> void:
	# Materiais com cor do GRUPO (lataria/estruturas) e cor da CLASSE (armas/brilhos)
	var mat_group := _create_mat(group_col, 0.45 if star >= 2 else 0.25, 0.45 if star >= 2 else 0.68)
	var mat_role_metal := _create_mat(role_col.darkened(0.15), 0.72, 0.32, 0.25)
	var mat_role_glow := _create_mat(role_col, 0.2, 0.2, 2.2)
	var mat_trim: Material = _mat_gold if star == 3 else (_mat_chrome if star == 2 else _mat_rust)

	match chassis:
		"kombi":
			# VAN-OFICINA ALTA: bagageiro + gerador holográfico + antena parabólica giratória + grade no vidro
			_add_part_box(Vector3(0.06, 0.24, 0.62), Vector3(0.70, 0.46, 0.0), mat_trim, Vector3(0, 0, -14))
			_add_part_box(Vector3(0.82, 0.08, 0.56), Vector3(-0.08, 0.92, 0.0), mat_trim)
			# Cruz holográfica + núcleo energético da Classe no teto
			_add_part_box(Vector3(0.32, 0.14, 0.34), Vector3(0.12, 1.00, 0.0), _mat_gunmetal)
			_add_part_box(Vector3(0.28, 0.07, 0.09), Vector3(0.12, 1.09, 0.0), mat_role_glow)
			_add_part_box(Vector3(0.09, 0.07, 0.28), Vector3(0.12, 1.09, 0.0), mat_role_glow)
			# Antena parabólica giratória traseira!
			_animated_prop = Node3D.new()
			_animated_prop.position = Vector3(-0.34, 1.02, 0.0)
			chassis_root.add_child(_animated_prop)
			_add_part_cyl(0.03, 0.04, 0.22, Vector3(0, 0.06, 0), _mat_chrome, Vector3.ZERO, 8, _animated_prop)
			_add_part_cyl(0.24, 0.04, 0.12, Vector3(0.05, 0.20, 0), mat_role_metal, Vector3(0, 0, -35), 10, _animated_prop)
			_add_part_sph(0.06, Vector3(0.10, 0.24, 0), mat_role_glow, _animated_prop)

		"fusca":
			# BUGGY MONSTER OFF-ROAD: gaiola tubular externa + quebra-mato tubular + 2 turbinas foguete atrás!
			# Quebra-mato tubular dianteiro (estilo Baja)
			_add_part_cyl(0.035, 0.035, 0.66, Vector3(0.64, 0.28, 0.0), mat_trim, Vector3(90, 0, 0), 8)
			_add_part_cyl(0.03, 0.03, 0.52, Vector3(0.62, 0.42, 0.0), mat_role_metal, Vector3(90, 0, 0), 8)
			# Gaiola tubular externa sobre o teto
			for sz in [-0.28, 0.28]:
				_add_part_cyl(0.028, 0.028, 0.72, Vector3(-0.04, 0.74, sz), mat_trim, Vector3(0, 0, 90), 8)
				_add_part_cyl(0.028, 0.028, 0.42, Vector3(0.28, 0.56, sz), mat_trim, Vector3(0, 0, -28), 8)
				_add_part_cyl(0.028, 0.028, 0.42, Vector3(-0.36, 0.56, sz), mat_trim, Vector3(0, 0, 28), 8)
			# Duas turbinas foguete inclinadas atrás com núcleo brilhante da Classe!
			for tz in [-0.22, 0.22]:
				_add_part_cyl(0.08, 0.11, 0.48, Vector3(-0.56, 0.42, tz), _mat_gunmetal, Vector3(0, 0, 65))
				_add_part_cyl(0.065, 0.065, 0.08, Vector3(-0.78, 0.34, tz), mat_role_glow, Vector3(0, 0, 65))

		"guincho":
			# WAR-RIG GIGANTE: limpa-trilhos frontal + chaminés duplas + guindaste em A + canhão de arpão enorme!
			# Limpa-trilhos em V (Cowcatcher)
			_add_part_box(Vector3(0.18, 0.28, 0.48), Vector3(0.78, 0.22, -0.20), mat_trim, Vector3(0, 26, -12))
			_add_part_box(Vector3(0.18, 0.28, 0.48), Vector3(0.78, 0.22, 0.20), mat_trim, Vector3(0, -26, -12))
			# Chaminés duplas altas atrás da cabine
			_add_part_cyl(0.055, 0.065, 0.72, Vector3(0.02, 0.72, -0.44), _mat_chrome, Vector3(-8, 0, 0))
			_add_part_cyl(0.055, 0.065, 0.72, Vector3(0.02, 0.72, 0.44), _mat_chrome, Vector3(8, 0, 0))
			# Braço de guindaste inclinado em A na traseira
			_add_part_box(Vector3(0.09, 0.78, 0.09), Vector3(-0.56, 0.72, -0.22), _mat_hazard, Vector3(-16, 0, 34))
			_add_part_box(Vector3(0.09, 0.78, 0.09), Vector3(-0.56, 0.72, 0.22), _mat_hazard, Vector3(16, 0, 34))
			# Canhão de Arpão gigante no teto com ponta brilhante
			_add_part_box(Vector3(0.38, 0.20, 0.34), Vector3(-0.10, 0.84, 0.0), _mat_gunmetal)
			_add_part_cyl(0.055, 0.068, 0.74, Vector3(0.28, 0.90, 0.0), mat_role_metal, Vector3(0, 0, -90))
			_add_part_cyl(0.012, 0.11, 0.28, Vector3(0.70, 0.90, 0.0), mat_role_glow, Vector3(0, 0, -90), 6)

		"opala":
			# MUSCLE DOZER: pá-carregadeira escavadeira gigante na frente + 3 barris de óleo presos atrás!
			_add_part_box(Vector3(0.20, 0.34, 0.92), Vector3(0.76, 0.24, 0.0), mat_trim, Vector3(0, 0, -24))
			_add_part_box(Vector3(0.24, 0.08, 0.94), Vector3(0.84, 0.09, 0.0), mat_role_metal)
			for i in range(5):
				var dz: float = lerpf(-0.38, 0.38, float(i) / 4.0)
				_add_part_cyl(0.01, 0.045, 0.22, Vector3(0.95, 0.10, dz), _mat_chrome, Vector3(0, 0, -90), 6)
			# 3 Barris de óleo bem visíveis na traseira!
			_add_part_cyl(0.13, 0.13, 0.32, Vector3(-0.52, 0.50, -0.20), _mat_hazard)
			_add_part_cyl(0.13, 0.13, 0.32, Vector3(-0.52, 0.50, 0.20), _mat_rust)
			_add_part_cyl(0.12, 0.12, 0.30, Vector3(-0.36, 0.62, 0.0), mat_role_metal, Vector3(90, 0, 0))

		"lancer":
			# RALLY ARTILHEIRO: aerofólio traseiro alto duplo + faróis de milha + torre de escopeta dupla no teto!
			# Aerofólio alto estilo WRC
			_add_part_box(Vector3(0.18, 0.32, 0.05), Vector3(-0.58, 0.56, -0.34), mat_group)
			_add_part_box(Vector3(0.18, 0.32, 0.05), Vector3(-0.58, 0.56, 0.34), mat_group)
			_add_part_box(Vector3(0.20, 0.05, 0.78), Vector3(-0.60, 0.72, 0.0), mat_role_metal)
			# Barra com 4 faróis de milha no capô
			_add_part_box(Vector3(0.08, 0.06, 0.54), Vector3(0.64, 0.32, 0.0), _mat_gunmetal)
			for lz in [-0.20, -0.07, 0.07, 0.20]:
				_add_part_sph(0.045, Vector3(0.69, 0.34, lz), mat_role_glow)
			# Torre dupla de escopeta pesada no teto
			_add_part_cyl(0.16, 0.19, 0.14, Vector3(-0.04, 0.68, 0.0), _mat_gunmetal)
			_add_part_cyl(0.04, 0.045, 0.58, Vector3(0.26, 0.72, -0.09), mat_trim, Vector3(0, 0, -90))
			_add_part_cyl(0.04, 0.045, 0.58, Vector3(0.26, 0.72, 0.09), mat_trim, Vector3(0, 0, -90))

		"supra":
			# DRIFT INCENDIÁRIO: bodykit largo + asa GT gigante + 2 lança-chamas com tanques laterais!
			# Asa GT imensa atrás
			_add_part_box(Vector3(0.10, 0.36, 0.04), Vector3(-0.62, 0.50, -0.32), _mat_gunmetal, Vector3(0, 0, 14))
			_add_part_box(Vector3(0.10, 0.36, 0.04), Vector3(-0.62, 0.50, 0.32), _mat_gunmetal, Vector3(0, 0, 14))
			_add_part_box(Vector3(0.22, 0.04, 0.94), Vector3(-0.68, 0.68, 0.0), mat_role_metal, Vector3(0, 0, -10))
			_add_part_box(Vector3(0.24, 0.14, 0.04), Vector3(-0.68, 0.68, -0.47), mat_role_glow)
			_add_part_box(Vector3(0.24, 0.14, 0.04), Vector3(-0.68, 0.68, 0.47), mat_role_glow)
			# Lança-chamas laterais com tanques de combustível laranja/ferrugem
			for sz in [-0.46, 0.46]:
				_add_part_cyl(0.08, 0.08, 0.42, Vector3(-0.12, 0.30, sz), _mat_hazard, Vector3(0, 0, 90))
				_add_part_cyl(0.045, 0.055, 0.50, Vector3(0.30, 0.32, sz), _mat_gunmetal, Vector3(0, 0, -90))
				_add_part_cyl(0.055, 0.045, 0.10, Vector3(0.56, 0.32, sz), _mat_flame, Vector3(0, 0, -90))

		"camaro":
			# DRAGSTER V8: supercharger cromado gigante no capô + 4 escapamentos verticais + barra wheelie!
			# Supercharger/Blower V8 saindo alto do capô
			_add_part_box(Vector3(0.42, 0.28, 0.32), Vector3(0.32, 0.54, 0.0), _mat_chrome)
			_add_part_box(Vector3(0.26, 0.14, 0.36), Vector3(0.36, 0.72, 0.0), mat_role_metal)
			_add_part_box(Vector3(0.08, 0.09, 0.30), Vector3(0.52, 0.72, 0.0), mat_role_glow)
			# 4 Escapamentos verticais "Zoomies" atrás das portas
			for sz in [-0.40, 0.40]:
				_add_part_cyl(0.045, 0.055, 0.62, Vector3(-0.14, 0.64, sz), _mat_chrome, Vector3(-16 if sz < 0 else 16, 0, 12))
				_add_part_cyl(0.045, 0.055, 0.54, Vector3(-0.28, 0.60, sz), mat_trim, Vector3(-16 if sz < 0 else 16, 0, 18))
			# Barra wheelie com rodinha traseira
			_add_part_box(Vector3(0.44, 0.05, 0.05), Vector3(-0.86, 0.16, -0.14), _mat_gunmetal, Vector3(0, 0, 10))
			_add_part_box(Vector3(0.44, 0.05, 0.05), Vector3(-0.86, 0.16, 0.14), _mat_gunmetal, Vector3(0, 0, 10))
			_add_part_cyl(0.07, 0.07, 0.32, Vector3(-1.06, 0.12, 0.0), _mat_gunmetal, Vector3(90, 0, 0))

		"delorean":
			# TESLA CYBER-CUNHA: 2 bobinas Tesla gigantes com anéis de cobre + esferas energizadas + cabos laterais!
			for tz in [-0.22, 0.22]:
				_add_part_cyl(0.06, 0.10, 0.44, Vector3(-0.28, 0.68, tz), _mat_chrome)
				_add_part_cyl(0.13, 0.13, 0.05, Vector3(-0.28, 0.62, tz), _mat_gold)
				_add_part_cyl(0.14, 0.14, 0.05, Vector3(-0.28, 0.76, tz), _mat_gold)
				_add_part_sph(0.11, Vector3(-0.28, 0.94, tz), mat_role_glow)
			# Cabos de alta tensão brilhantes nas laterais + reator traseiro
			_add_part_box(Vector3(0.76, 0.05, 0.05), Vector3(0.05, 0.32, -0.42), mat_role_glow)
			_add_part_box(Vector3(0.76, 0.05, 0.05), Vector3(0.05, 0.32, 0.42), mat_role_glow)
			_add_part_box(Vector3(0.28, 0.20, 0.56), Vector3(-0.56, 0.48, 0.0), _mat_gunmetal)

		"skyline":
			# STREET TÁTICO BI-TURBO: 2 tanques enormes de Nitro/Fumaça + aerofólio bipartido + antena tática!
			for tz in [-0.18, 0.18]:
				_add_part_cyl(0.10, 0.10, 0.48, Vector3(-0.34, 0.66, tz), mat_role_metal, Vector3(0, 0, 78))
				_add_part_cyl(0.07, 0.07, 0.08, Vector3(-0.58, 0.61, tz), mat_role_glow, Vector3(0, 0, 78))
			# Aerofólio traseiro + antena tática com ponta roxa
			_add_part_box(Vector3(0.16, 0.05, 0.78), Vector3(-0.62, 0.56, 0.0), mat_group)
			_add_part_cyl(0.02, 0.03, 0.58, Vector3(-0.48, 0.84, 0.28), _mat_chrome)
			_add_part_sph(0.055, Vector3(-0.48, 1.14, 0.28), mat_role_glow)
			# Grade frontal blindada
			_add_part_box(Vector3(0.10, 0.20, 0.64), Vector3(0.68, 0.22, 0.0), mat_trim)

		"interceptor":
			# BÓLIDO LANÇA-MÍSSEIS: bateria 6-tubos enorme no teto (ogivas vermelhas!) + tanques traseiros + grade de guerra!
			_add_part_box(Vector3(0.14, 0.24, 0.72), Vector3(0.76, 0.22, 0.0), mat_trim, Vector3(0, 0, -15))
			# Pod lança-mísseis 6-tubos no teto
			_add_part_box(Vector3(0.46, 0.28, 0.52), Vector3(-0.08, 0.74, 0.0), _mat_gunmetal)
			var red_tip := _create_mat(Color("#ef4444"), 0.2, 0.25, 1.8)
			for ry in [0.68, 0.80]:
				for rz in [-0.15, 0.0, 0.15]:
					_add_part_cyl(0.048, 0.048, 0.16, Vector3(0.18, ry, rz), red_tip, Vector3(0, 0, -90), 8)
			# Tanques duplos de combustível atrás + faixa da Classe
			_add_part_cyl(0.11, 0.11, 0.36, Vector3(-0.56, 0.44, -0.22), mat_role_metal, Vector3(0, 0, 90))
			_add_part_cyl(0.11, 0.11, 0.36, Vector3(-0.56, 0.44, 0.22), mat_role_metal, Vector3(0, 0, 90))

		"f1":
			# FÓRMULA SUPERSÔNICO: asa dianteira larga com lâminas de plasma + halo + asa DRS gigante iluminada!
			# Asa dianteira super-larga + lâminas laterais brilhantes
			_add_part_box(Vector3(0.24, 0.05, 1.06), Vector3(0.84, 0.12, 0.0), mat_group)
			_add_part_box(Vector3(0.32, 0.12, 0.05), Vector3(0.84, 0.16, -0.53), mat_role_glow)
			_add_part_box(Vector3(0.32, 0.12, 0.05), Vector3(0.84, 0.16, 0.53), mat_role_glow)
			# Barbatana dorsal de energia + Asa traseira DRS gigante!
			_add_part_box(Vector3(0.62, 0.24, 0.04), Vector3(-0.22, 0.48, 0.0), mat_role_glow)
			_add_part_box(Vector3(0.24, 0.05, 0.96), Vector3(-0.68, 0.62, 0.0), mat_role_metal, Vector3(0, 0, -14))
			_add_part_box(Vector3(0.10, 0.34, 0.05), Vector3(-0.66, 0.45, -0.44), mat_trim)
			_add_part_box(Vector3(0.10, 0.34, 0.05), Vector3(-0.66, 0.45, 0.44), mat_trim)

		"bugatti":
			# HIPERCARRO REATOR DE VÁCUO: turbina gigante dorsal pulsante + entradas laterais + escudo em V!
			# Bico aerodinâmico blindado em V
			_add_part_box(Vector3(0.20, 0.18, 0.46), Vector3(0.76, 0.18, -0.22), mat_role_metal, Vector3(0, 22, 0))
			_add_part_box(Vector3(0.20, 0.18, 0.46), Vector3(0.76, 0.18, 0.22), mat_role_metal, Vector3(0, -22, 0))
			# Reator/Turbina de Vácuo gigante no dorso com núcleo azul-energia
			_add_part_cyl(0.24, 0.28, 0.50, Vector3(-0.32, 0.58, 0.0), _mat_gunmetal, Vector3(0, 0, 90), 14)
			_add_part_cyl(0.20, 0.20, 0.08, Vector3(-0.58, 0.58, 0.0), mat_role_glow, Vector3(0, 0, 90), 14)
			_add_part_cyl(0.18, 0.18, 0.08, Vector3(-0.06, 0.58, 0.0), mat_role_glow, Vector3(0, 0, 90), 14)
			# Entradas laterais de turbina
			for sz in [-0.46, 0.46]:
				_add_part_box(Vector3(0.46, 0.18, 0.12), Vector3(-0.14, 0.34, sz), mat_trim)


# ================= EVOLUÇÃO VISUAL POR ESTRELAS (1★ -> 2★ -> 3★) =================

func _attach_star_upgrades(star: int, group_col: Color, role_col: Color) -> void:
	if star < 2:
		return

	var mat_role_glow := _create_mat(role_col, 0.2, 0.15, 2.2)
	var mat_armor: Material = _mat_gold if star == 3 else _mat_chrome

	# 2★ e 3★: Blindagem lateral angulada + escapes duplos reforçados + barra luminosa da Classe
	for sz in [-1.0, 1.0]:
		_add_part_box(Vector3(0.78, 0.11, 0.06), Vector3(0.02, 0.23, sz * 0.44), mat_armor, Vector3(sz * 14.0, 0.0, 0.0))
		_add_part_cyl(0.042, 0.052, 0.36, Vector3(-0.62, 0.24, sz * 0.28), mat_armor, Vector3(0, 0, 82), 8)
	# Insígnia luminosa da Classe no capô/teto
	_add_part_box(Vector3(0.10, 0.04, 0.42), Vector3(0.42, 0.42, 0.0), mat_role_glow)

	# 3★ (LENDA DO DESERTO): Estabilizadores dourados traseiros + para-choque dourado + núcleo energético + duplo aro giratório!
	if star == 3:
		_add_part_box(Vector3(0.16, 0.14, 0.84), Vector3(0.76, 0.14, 0.0), _mat_gold)
		for sz in [-1.0, 1.0]:
			_add_part_box(Vector3(0.42, 0.22, 0.05), Vector3(-0.48, 0.56, sz * 0.44), _mat_gold, Vector3(sz * -18.0, 0.0, -16.0))
			_add_part_sph(0.06, Vector3(-0.68, 0.64, sz * 0.46), mat_role_glow)

	# Aro(s) no chão indicando a estrela com clareza imediata
	_star_aura_node = Node3D.new()
	_star_aura_node.position = Vector3(0.0, 0.03, 0.0)
	add_child(_star_aura_node)

	var outer_col := Color("#facc15", 0.88) if star == 3 else Color(role_col.r, role_col.g, role_col.b, 0.72)
	var tor1 := TorusMesh.new()
	tor1.inner_radius = 0.68 * _base_star_scale
	tor1.outer_radius = (0.78 if star == 3 else 0.75) * _base_star_scale
	var aura1 := MeshInstance3D.new()
	aura1.mesh = tor1
	aura1.material_override = _create_mat(outer_col, 0.2, 0.2, 2.0 if star == 3 else 1.4, true)
	aura1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star_aura_node.add_child(aura1)

	if star == 3:
		# Segundo aro interno dourado + 4 pontas de coroa giratórias no chão!
		var tor2 := TorusMesh.new()
		tor2.inner_radius = 0.54 * _base_star_scale
		tor2.outer_radius = 0.60 * _base_star_scale
		var aura2 := MeshInstance3D.new()
		aura2.mesh = tor2
		aura2.material_override = _create_mat(Color(group_col.r, group_col.g, group_col.b, 0.82), 0.1, 0.2, 2.2, true)
		aura2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_star_aura_node.add_child(aura2)
		for k in range(4):
			var ang: float = k * (PI * 0.5)
			var pip := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.18, 0.04, 0.10)
			pip.mesh = bm
			pip.position = Vector3(cos(ang) * 0.82 * _base_star_scale, 0.02, sin(ang) * 0.82 * _base_star_scale)
			pip.rotation.y = -ang
			pip.material_override = _mat_gold
			pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_star_aura_node.add_child(pip)


func _build_model(bp: Dictionary, star: int) -> void:
	_star_level = star
	chassis_root = Node3D.new()
	add_child(chassis_root)

	# Escala bem perceptível entre 1★ (1.00x), 2★ (1.13x) e 3★ (1.28x)
	_base_star_scale = 1.28 if star == 3 else (1.13 if star == 2 else 1.0)
	chassis_root.scale = Vector3.ONE * _base_star_scale

	var chassis: String = bp["chassis"]
	var group_col: Color = bp.get("primary", Color("#f97316"))
	var role_col: Color = bp.get("accent", Color("#38bdf8"))

	# Shader PBR de pintura na cor do Grupo + acabamento 1★/2★/3★
	if _paint_shader != null:
		_paint_mat = ShaderMaterial.new()
		_paint_mat.shader = _paint_shader
		var cm_path := "res://assets/models/%s_colormap.png" % chassis
		var cm_tex = load(cm_path) if ResourceLoader.exists(cm_path) else _colormap_tex
		if cm_tex is Texture2D:
			_paint_mat.set_shader_parameter("albedo_tex", cm_tex)
		_paint_mat.set_shader_parameter("group_color", group_col)
		_paint_mat.set_shader_parameter("role_color", role_col)
		_paint_mat.set_shader_parameter("tint_white_body", 1.0 if chassis in ["guincho", "interceptor"] else 0.0)
		_paint_mat.set_shader_parameter("star_level", float(star))
		_paint_mat.set_shader_parameter("hit_flash", 0.0)
		_paint_mat.set_shader_parameter("charred", 0.0)

	var packed: PackedScene = _get_packed_scene(chassis)
	if packed != null:
		var glb_inst: Node3D = packed.instantiate()
		glb_inst.rotation_degrees.y = 90.0
		glb_inst.scale = CHASSIS_SCALES.get(chassis, Vector3(0.50, 0.48, 0.50))
		chassis_root.add_child(glb_inst)
		_collect_parts(glb_inst, chassis)

	# Silhueta 3D única de cada carro + evolução física de estrelas!
	_attach_unique_silhouette(chassis, group_col, role_col, star)
	_attach_star_upgrades(star, group_col, role_col)

	# Sombra de contato suave sob os pneus (fica no asfalto mesmo durante saltos)
	contact_shadow = MeshInstance3D.new()
	var sh_q := QuadMesh.new()
	sh_q.size = Vector2(1.78 * _base_star_scale, 1.22 * _base_star_scale)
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

	# Chamas de escapamento Nitro (sempre ligadas em 3★ como "motor superaquecido"!)
	var f_mesh := CylinderMesh.new()
	f_mesh.top_radius = 0.008
	f_mesh.bottom_radius = 0.08
	f_mesh.height = 0.44
	f_mesh.radial_segments = 8

	flame_l = MeshInstance3D.new()
	flame_l.mesh = f_mesh
	flame_l.position = Vector3(-0.80, 0.22, -0.18)
	flame_l.rotation_degrees = Vector3(0, 0, 90)
	flame_l.material_override = _mat_flame
	flame_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_l.visible = (star == 3)
	chassis_root.add_child(flame_l)

	flame_r = MeshInstance3D.new()
	flame_r.mesh = f_mesh
	flame_r.position = Vector3(-0.80, 0.22, 0.18)
	flame_r.rotation_degrees = Vector3(0, 0, 90)
	flame_r.material_override = _mat_flame
	flame_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_r.visible = (star == 3)
	chassis_root.add_child(flame_r)

	# Clarão de disparo (Muzzle Flash 3D) na frente da arma
	muzzle_flash = MeshInstance3D.new()
	var msph := SphereMesh.new()
	msph.radius = 0.20
	msph.height = 0.34
	muzzle_flash.mesh = msph
	muzzle_flash.position = Vector3(0.78, 0.46, 0.0)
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
	stun_ring.position = Vector3(0, 1.05 * _base_star_scale, 0)
	stun_ring.material_override = _mat_stun
	stun_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stun_ring.visible = false
	add_child(stun_ring)


func _collect_parts(node: Node, chassis: String, inside_wheel: bool = false) -> void:
	var lname: String = node.name.to_lower()
	var is_wheel: bool = inside_wheel or ("wheel" in lname)
	if node is Node3D and ("wheel" in lname) and not inside_wheel:
		wheels.append(node)
		# Rodas diferenciadas: Fusca Baja (monster off-road) e Camaro Dragster (slicks traseiros gigantes!)
		if chassis == "fusca":
			node.scale *= 1.38
		elif chassis == "camaro" and "back" in lname:
			node.scale *= Vector3(1.35, 1.42, 1.42)
		elif chassis == "guincho":
			node.scale *= 1.15
	if node is MeshInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if not is_wheel:
			if _paint_mat != null:
				node.material_override = _paint_mat
			body_meshes.append(node)
	for child in node.get_children():
		_collect_parts(child, chassis, is_wheel)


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
	if _animated_prop != null:
		_animated_prop.rotation.y += dt * 1.4
	if _star_aura_node != null and _star_level == 3:
		_star_aura_node.rotation.y += dt * 1.2

	# Animação de destruição (capota de leve e escurece via shader antes de sumir!)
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
		if _paint_mat != null:
			_paint_mat.set_shader_parameter("charred", 1.0)
			_paint_mat.set_shader_parameter("hit_flash", 0.0)
		return

	chassis_root.position.y = jump_height * 2.2
	if contact_shadow != null:
		var sh_sc: float = clampf(1.0 - jump_height * 0.35, 0.55, 1.0)
		contact_shadow.scale = Vector3(sh_sc, 1.0, sh_sc)
	if headlight_root != null:
		headlight_root.visible = jump_height < 0.08

	var pitch: float = 0.0
	if jump_height > 0.01:
		pitch = -jump_height * 0.34
	elif wheelie_anim > 0.0:
		pitch = sin(wheelie_anim * PI) * 0.32
	chassis_root.rotation.z = pitch
	chassis_root.rotation.x = 0.0
	chassis_root.rotation.y = (1.0 - spin_anim) * TAU if spin_anim > 0.0 else 0.0

	if attack_anim > 0.0:
		chassis_root.position.x = sin(attack_anim * PI) * (0.20 if is_melee else -0.12)
	else:
		chassis_root.position.x = 0.0

	if is_moving:
		_wheel_spin += dt * (22.0 if boosted else 14.0)
		for w in wheels:
			w.rotation.x = _wheel_spin

	var show_flames: bool = boosted or wheelie_anim > 0.0 or _star_level == 3
	flame_l.visible = show_flames
	flame_r.visible = show_flames
	if show_flames:
		var f_sc: float = 1.15 if (boosted or wheelie_anim > 0.0) else 0.62
		flame_l.scale = Vector3(1.0, f_sc, 1.0)
		flame_r.scale = Vector3(1.0, f_sc, 1.0)

	muzzle_flash.visible = (not is_melee and attack_anim > 0.6)
	shield_mesh.visible = has_shield
	stun_ring.visible = stunned
	if stunned:
		stun_ring.rotation.y += dt * 4.5

	if _paint_mat != null:
		_paint_mat.set_shader_parameter("charred", 0.0)
		_paint_mat.set_shader_parameter("hit_flash", clampf(hit_flash, 0.0, 1.0))
