class_name VfxPool3D
extends Node3D

## Sistema de VFX 3D artístico de alta performance:
## - Partículas billboard suaves (vfx_soft_puff.png) em MultiMeshInstance3D (1 draw call).
## - Decals texturizados orgânicos no asfalto (óleo respingado, anel de fogo, holograma Pit-Stop, onda elétrica).
## - Plumas de fogo e plasma em planos cruzados (crossed quads) com blend aditivo.
## - Zero queue_free()/new() por frame.

const MAX_PARTICLES: int = 240
const MAX_TRACKS: int = 160
const MAX_SHOCKWAVES: int = 12
const MAX_PROJECTILES: int = 28
const MAX_HAZARDS: int = 12
const MAX_HOOKS: int = 4
const MAX_SCORCHES: int = 12

var _mm_particles: MultiMesh
var _mm_tracks: MultiMesh

var _shockwave_pool: Array[Dictionary] = []
var _proj_pool: Array[Dictionary] = []
var _hazard_pool: Array[Dictionary] = []
var _hook_pool: Array[Dictionary] = []
var _scorch_pool: Array[MeshInstance3D] = []

var _tex_puff: Texture2D
var _tex_fire_ring: Texture2D
var _tex_oil: Texture2D
var _tex_pit: Texture2D
var _tex_shock: Texture2D
var _tex_flame_jet: Texture2D

var _clock: float = 0.0


func _ready() -> void:
	_tex_puff = load("res://assets/textures/vfx_soft_puff.png")
	_tex_fire_ring = load("res://assets/textures/vfx_fire_ring.png")
	_tex_oil = load("res://assets/textures/vfx_oil_splat.png")
	_tex_pit = load("res://assets/textures/vfx_pit_holo.png")
	_tex_shock = load("res://assets/textures/vfx_shockwave.png")
	_tex_flame_jet = load("res://assets/textures/vfx_flame_jet.png")

	_init_multimeshes()
	_init_shockwave_pool()
	_init_projectile_pool()
	_init_hazard_pool()
	_init_hook_pool()
	_init_scorch_pool()


func _make_shader_mat(path: String, tex: Texture2D, tint: Color = Color(1, 1, 1, 1)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	return m


func _make_tex_vfx_mat(tex: Texture2D, tint: Color, additive: bool = true, double_sided: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _make_flat_quad(size_xz: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size_xz, size_xz)
	q.orientation = PlaneMesh.FACE_Y
	return q


func _init_multimeshes() -> void:
	# 1. Partículas suaves em sprites billboard (fumaça/faíscas/brasas reais!)
	var p_mmi := MultiMeshInstance3D.new()
	_mm_particles = MultiMesh.new()
	_mm_particles.transform_format = MultiMesh.TRANSFORM_3D
	_mm_particles.use_colors = true
	_mm_particles.instance_count = MAX_PARTICLES
	_mm_particles.visible_instance_count = 0

	var p_quad := QuadMesh.new()
	p_quad.size = Vector2(0.42, 0.42)
	_mm_particles.mesh = p_quad

	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_texture = _tex_puff
	p_mat.vertex_color_use_as_albedo = true
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.billboard_keep_scale = true
	p_mmi.material_override = p_mat
	p_mmi.multimesh = _mm_particles
	p_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p_mmi)

	# 2. Marcas de pneu no asfalto
	var t_mmi := MultiMeshInstance3D.new()
	_mm_tracks = MultiMesh.new()
	_mm_tracks.transform_format = MultiMesh.TRANSFORM_3D
	_mm_tracks.use_colors = true
	_mm_tracks.instance_count = MAX_TRACKS
	_mm_tracks.visible_instance_count = 0

	var t_mesh := BoxMesh.new()
	t_mesh.size = Vector3(1.0, 0.008, 0.14)
	_mm_tracks.mesh = t_mesh

	var t_mat := StandardMaterial3D.new()
	t_mat.vertex_color_use_as_albedo = true
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.roughness = 0.95
	t_mmi.material_override = t_mat
	t_mmi.multimesh = _mm_tracks
	t_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t_mmi)


func _init_shockwave_pool() -> void:
	var q := _make_flat_quad(2.0)
	for i in range(MAX_SHOCKWAVES):
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var mat := _make_tex_vfx_mat(_tex_shock, Color("#38bdf8"), true, true)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_shockwave_pool.append({"node": mi, "mat": mat})


func _make_crossed_plume(length: float, width: float, mat: Material) -> Node3D:
	# Dois planos cruzados (horizontal + vertical) com textura de jato de fogo/plasma!
	var holder := Node3D.new()
	var qh := QuadMesh.new()
	qh.size = Vector2(length, width)
	qh.orientation = PlaneMesh.FACE_Y
	var mh := MeshInstance3D.new()
	mh.mesh = qh
	mh.material_override = mat
	mh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mh)

	var qv := QuadMesh.new()
	qv.size = Vector2(length, width)
	qv.orientation = PlaneMesh.FACE_Z
	var mv := MeshInstance3D.new()
	mv.mesh = qv
	mv.material_override = mat
	mv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mv)
	return holder


func _init_projectile_pool() -> void:
	var mat_rocket_body := StandardMaterial3D.new()
	mat_rocket_body.albedo_color = Color("#cbd5e1")
	mat_rocket_body.metallic = 0.75
	mat_rocket_body.roughness = 0.3
	var mat_rocket_tip := StandardMaterial3D.new()
	mat_rocket_tip.albedo_color = Color("#dc2626")
	mat_rocket_tip.roughness = 0.35

	var mat_flame_plume := _make_tex_vfx_mat(_tex_flame_jet, Color(1.3, 1.0, 0.8, 1.0), true, true)
	var mat_blade_plume := _make_tex_vfx_mat(_tex_flame_jet, Color(0.25, 1.1, 1.45, 1.0), true, true)
	var mat_gravel := StandardMaterial3D.new()
	mat_gravel.albedo_color = Color("#78716c")
	mat_gravel.roughness = 0.92

	var cyl_r := CylinderMesh.new()
	cyl_r.top_radius = 0.065
	cyl_r.bottom_radius = 0.065
	cyl_r.height = 0.44
	cyl_r.radial_segments = 10

	var cone_r := CylinderMesh.new()
	cone_r.top_radius = 0.005
	cone_r.bottom_radius = 0.07
	cone_r.height = 0.18
	cone_r.radial_segments = 10

	var sph_gravel := SphereMesh.new()
	sph_gravel.radius = 0.09
	sph_gravel.height = 0.18
	sph_gravel.radial_segments = 7
	sph_gravel.rings = 4

	for i in range(MAX_PROJECTILES):
		var root := Node3D.new()
		root.visible = false
		add_child(root)

		# 1. Traçante luminoso suave (disparo básico)
		var mat_bolt := _make_tex_vfx_mat(_tex_flame_jet, Color("#fbbf24"), true, true)
		var bolt := _make_crossed_plume(0.65, 0.24, mat_bolt)
		root.add_child(bolt)

		# 2. Míssil 3D com pluma de fogo texturizada (Interceptor V12)
		var rocket := Node3D.new()
		var rb := MeshInstance3D.new()
		rb.mesh = cyl_r
		rb.rotation_degrees = Vector3(0, 0, -90)
		rb.material_override = mat_rocket_body
		rocket.add_child(rb)
		var rt := MeshInstance3D.new()
		rt.mesh = cone_r
		rt.position = Vector3(0.30, 0, 0)
		rt.rotation_degrees = Vector3(0, 0, -90)
		rt.material_override = mat_rocket_tip
		rocket.add_child(rt)
		var r_plume := _make_crossed_plume(0.75, 0.34, mat_flame_plume)
		r_plume.position = Vector3(-0.55, 0, 0)
		rocket.add_child(r_plume)
		root.add_child(rocket)

		# 3. Torrente Lança-Chamas V8 (Camaro Dragster)
		var flame := _make_crossed_plume(1.75, 0.78, mat_flame_plume)
		root.add_child(flame)

		# 4. Lâmina Supersônica DRS (F1 Monoposto)
		var blade := _make_crossed_plume(1.35, 0.62, mat_blade_plume)
		root.add_child(blade)

		# 5. Estilhaço de sucata (Lancer Evo)
		var gravel := MeshInstance3D.new()
		gravel.mesh = sph_gravel
		gravel.material_override = mat_gravel
		root.add_child(gravel)

		_proj_pool.append({
			"root": root,
			"bolt": bolt,
			"rocket": rocket,
			"flame": flame,
			"blade": blade,
			"gravel": gravel,
			"mat_bolt": mat_bolt,
		})


func _init_hazard_pool() -> void:
	var flat_q := _make_flat_quad(2.0)
	var mat_fire_ring: Material = _make_shader_mat("res://assets/shaders/fire_dissolve.gdshader", _tex_fire_ring, Color(1.2, 1.0, 0.85, 0.95))
	var mat_fire_plume: Material = _make_shader_mat("res://assets/shaders/fire_dissolve.gdshader", _tex_flame_jet, Color(1.2, 0.95, 0.8, 0.85))
	var mat_oil: Material = _make_shader_mat("res://assets/shaders/oil_slick.gdshader", _tex_oil)
	var mat_pit: Material = _make_shader_mat("res://assets/shaders/holo_pitstop.gdshader", _tex_pit, Color(0.9, 1.25, 0.95, 0.92))
	var mat_smoke := _make_tex_vfx_mat(_tex_puff, Color(0.75, 0.72, 0.68, 0.42), false, true)

	for i in range(MAX_HAZARDS):
		var root := Node3D.new()
		root.visible = false
		add_child(root)

		# FOGO (Supra MK4): decal pictórico de anel de fogo + plumas verticais suaves
		var fire := Node3D.new()
		var f_ground := MeshInstance3D.new()
		f_ground.mesh = flat_q
		f_ground.material_override = mat_fire_ring
		f_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.add_child(f_ground)
		for k in range(4):
			var ang: float = k * (TAU / 4.0)
			var f_vert := _make_crossed_plume(0.65, 0.45, mat_fire_plume)
			f_vert.rotation_degrees = Vector3(0, rad_to_deg(ang), 90)
			f_vert.position = Vector3(cos(ang) * 0.46, 0.30, sin(ang) * 0.46)
			fire.add_child(f_vert)
		root.add_child(fire)

		# ÓLEO (Opala SS): mancha orgânica respingada com reflexo iridescente
		var oil := MeshInstance3D.new()
		oil.mesh = flat_q
		oil.material_override = mat_oil
		oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(oil)

		# PIT-STOP (Kombi Oficina): plataforma holográfica tática verde
		var pit := MeshInstance3D.new()
		pit.mesh = flat_q
		pit.material_override = mat_pit
		pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pit)

		# FUMAÇA (Skyline R34): nuvem macia texturizada
		var smoke := MeshInstance3D.new()
		smoke.mesh = flat_q
		smoke.position.y = 0.22
		smoke.material_override = mat_smoke
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(smoke)

		_hazard_pool.append({
			"root": root,
			"fire": fire,
			"oil": oil,
			"pit": pit,
			"smoke": smoke,
		})


func _init_hook_pool() -> void:
	var cable_m := CylinderMesh.new()
	cable_m.top_radius = 0.04
	cable_m.bottom_radius = 0.04
	cable_m.height = 1.0
	cable_m.radial_segments = 8
	var mat_cable := StandardMaterial3D.new()
	mat_cable.albedo_color = Color("#d6d3d1")
	mat_cable.metallic = 0.9
	mat_cable.roughness = 0.25
	var mat_claw := StandardMaterial3D.new()
	mat_claw.albedo_color = Color("#f59e0b")
	mat_claw.metallic = 0.85
	mat_claw.roughness = 0.25
	mat_claw.emission_enabled = true
	mat_claw.emission = Color("#f59e0b")
	mat_claw.emission_energy_multiplier = 1.2

	for i in range(MAX_HOOKS):
		var root := Node3D.new()
		root.visible = false
		add_child(root)

		var cable := MeshInstance3D.new()
		cable.mesh = cable_m
		cable.rotation_degrees = Vector3(0, 0, 90)
		cable.material_override = mat_cable
		root.add_child(cable)

		var claw := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.01
		cone.bottom_radius = 0.14
		cone.height = 0.34
		cone.radial_segments = 6
		claw.mesh = cone
		claw.rotation_degrees = Vector3(0, 0, -90)
		claw.material_override = mat_claw
		root.add_child(claw)

		_hook_pool.append({"root": root, "cable": cable, "claw": claw})


func _init_scorch_pool() -> void:
	var q := _make_flat_quad(2.0)
	var mat := _make_tex_vfx_mat(_tex_puff, Color(0.05, 0.04, 0.04, 0.78), false, true)
	for i in range(MAX_SCORCHES):
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_scorch_pool.append(mi)


func sync_from_engine(engine_ref: Variant, px_to_3d: float, dt: float) -> void:
	_clock += dt

	# 1. Partículas billboard suaves (MultiMesh)
	var p_count: int = mini(engine_ref.particles.size(), MAX_PARTICLES)
	_mm_particles.visible_instance_count = p_count
	for i in range(p_count):
		var pt: Dictionary = engine_ref.particles[i]
		var p3 := Vector3(pt["pos"].x * px_to_3d, 0.26 + (1.0 - pt["alpha"]) * 0.75, pt["pos"].y * px_to_3d)
		var sc: float = clampf(pt["size"] * 0.36 * (0.45 + 0.55 * pt["alpha"]), 0.25, 2.5)
		_mm_particles.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), p3))
		_mm_particles.set_instance_color(i, Color(pt["color"], pt["alpha"] * 0.9))

	# 2. Marcas de pneu (MultiMesh)
	var t_count: int = mini(engine_ref.tire_tracks.size(), MAX_TRACKS)
	_mm_tracks.visible_instance_count = t_count
	for i in range(t_count):
		var tr: Dictionary = engine_ref.tire_tracks[i]
		var a3 := Vector3(tr["a"].x * px_to_3d, 0.02, tr["a"].y * px_to_3d)
		var b3 := Vector3(tr["b"].x * px_to_3d, 0.02, tr["b"].y * px_to_3d)
		var dist: float = maxf(0.04, a3.distance_to(b3))
		var ang_y: float = -atan2(b3.z - a3.z, b3.x - a3.x)
		var basis := Basis(Vector3.UP, ang_y).scaled(Vector3(dist, 1.0, 1.0))
		_mm_tracks.set_instance_transform(i, Transform3D(basis, (a3 + b3) * 0.5))
		_mm_tracks.set_instance_color(i, Color(0.03, 0.04, 0.06, tr["alpha"]))

	# 3. Ondas de choque texturizadas
	for i in range(MAX_SHOCKWAVES):
		var entry: Dictionary = _shockwave_pool[i]
		if i < engine_ref.shockwaves.size():
			var sw: Dictionary = engine_ref.shockwaves[i]
			var r3: float = maxf(0.25, sw["radius"] * px_to_3d)
			var n: MeshInstance3D = entry["node"]
			n.visible = true
			n.position = Vector3(sw["pos"].x * px_to_3d, 0.07, sw["pos"].y * px_to_3d)
			n.scale = Vector3(r3, 1.0, r3)
			n.rotation.y = _clock * 2.5
			var m: StandardMaterial3D = entry["mat"]
			m.albedo_color = Color(sw["color"].r * 1.3, sw["color"].g * 1.3, sw["color"].b * 1.3, sw["alpha"])
		else:
			entry["node"].visible = false

	# 4. Projéteis com plumas texturizadas
	for i in range(MAX_PROJECTILES):
		var pe: Dictionary = _proj_pool[i]
		if i < engine_ref.projectiles.size():
			var prj: Dictionary = engine_ref.projectiles[i]
			var root: Node3D = pe["root"]
			root.visible = true
			root.position = Vector3(prj["pos"].x * px_to_3d, 0.42, prj["pos"].y * px_to_3d)
			root.rotation.y = -atan2(prj["vel"].y, prj["vel"].x)

			var style: String = prj.get("style", "bolt")
			pe["bolt"].visible = (style == "bolt")
			pe["rocket"].visible = (style == "rocket")
			pe["flame"].visible = (style == "flame")
			pe["blade"].visible = (style == "blade")
			pe["gravel"].visible = (style == "gravel")
			if style == "bolt":
				pe["mat_bolt"].albedo_color = prj["color"]
		else:
			pe["root"].visible = false

	# 5. Hazards orgânicos texturizados na pista
	for i in range(MAX_HAZARDS):
		var he: Dictionary = _hazard_pool[i]
		if i < engine_ref.hazards.size():
			var hz: Dictionary = engine_ref.hazards[i]
			var root: Node3D = he["root"]
			var r3: float = hz["radius"] * px_to_3d
			root.visible = true
			root.position = Vector3(hz["pos"].x * px_to_3d, 0.04, hz["pos"].y * px_to_3d)
			root.scale = Vector3(r3, 1.0, r3)
			var htype: String = hz["type"]
			he["fire"].visible = (htype == "fire")
			he["oil"].visible = (htype == "oil")
			he["pit"].visible = (htype == "pit_stop")
			he["smoke"].visible = (htype == "smoke")
			if htype == "fire":
				he["fire"].rotation.y = _clock * 0.9
			elif htype == "pit_stop":
				he["pit"].rotation.y = _clock * 1.1
		else:
			he["root"].visible = false

	# 6. Cabo e arpão metálico do Guincho
	for i in range(MAX_HOOKS):
		var hke: Dictionary = _hook_pool[i]
		if i < engine_ref.hook_lines.size():
			var hk: Dictionary = engine_ref.hook_lines[i]
			var a3 := Vector3(hk["from"].x * px_to_3d, 0.44, hk["from"].y * px_to_3d)
			var b3 := Vector3(hk["to"].x * px_to_3d, 0.44, hk["to"].y * px_to_3d)
			var dist: float = maxf(0.1, a3.distance_to(b3))
			var root: Node3D = hke["root"]
			root.visible = true
			root.position = (a3 + b3) * 0.5
			root.rotation.y = -atan2(b3.z - a3.z, b3.x - a3.x)
			hke["cable"].scale = Vector3(1.0, dist, 1.0)
			hke["claw"].position = Vector3(dist * 0.5, 0.0, 0.0)
		else:
			hke["root"].visible = false

	# 7. Marcas de queimado suaves
	for i in range(MAX_SCORCHES):
		var sm: MeshInstance3D = _scorch_pool[i]
		if i < engine_ref.scorch_marks.size():
			var sc: Dictionary = engine_ref.scorch_marks[i]
			var r3: float = sc["radius"] * px_to_3d
			sm.visible = true
			sm.position = Vector3(sc["pos"].x * px_to_3d, 0.025, sc["pos"].y * px_to_3d)
			sm.scale = Vector3(r3, 1.0, r3)
		else:
			sm.visible = false
