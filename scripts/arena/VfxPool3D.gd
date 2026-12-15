class_name VfxPool3D
extends Node3D

## Sistema de VFX 3D de alta performance e visual limpo:
## - ZERO queue_free() / new() por frame!
## - MultiMeshInstance3D para partículas e marcas de pneu (1 draw call cada!).
## - Pools pré-alocados de nós 3D suaves com Blend Mode Aditivo para habilidades nítidas e bonitas.

const MAX_PARTICLES: int = 240
const MAX_TRACKS: int = 160
const MAX_SHOCKWAVES: int = 12
const MAX_PROJECTILES: int = 28
const MAX_HAZARDS: int = 12
const MAX_HOOKS: int = 4
const MAX_SCORCHES: int = 12

var _mm_particles: MultiMesh
var _mm_tracks: MultiMesh

var _shockwave_pool: Array[Dictionary] = [] # {node: MeshInstance3D, mat: StandardMaterial3D}
var _proj_pool: Array[Dictionary] = [] # {root: Node3D, bolt: MeshInstance3D, rocket: Node3D, flame: Node3D, blade: MeshInstance3D, gravel: MeshInstance3D, mat_bolt: StandardMaterial3D}
var _hazard_pool: Array[Dictionary] = [] # {root: Node3D, fire: Node3D, oil: Node3D, pit: Node3D, smoke: Node3D}
var _hook_pool: Array[Dictionary] = [] # {root: Node3D, cable: MeshInstance3D, claw: Node3D}
var _scorch_pool: Array[MeshInstance3D] = []

var _clock: float = 0.0


func _ready() -> void:
	_init_multimeshes()
	_init_shockwave_pool()
	_init_projectile_pool()
	_init_hazard_pool()
	_init_hook_pool()
	_init_scorch_pool()


func _make_mat(col: Color, additive: bool = false, emission: float = 0.0, alpha: bool = false, roughness: float = 0.35, metallic: float = 0.1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	if alpha or additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _init_multimeshes() -> void:
	# 1. Partículas suaves (SphereMesh com cor por instância, 1 draw call!)
	var p_mmi := MultiMeshInstance3D.new()
	_mm_particles = MultiMesh.new()
	_mm_particles.transform_format = MultiMesh.TRANSFORM_3D
	_mm_particles.use_colors = true
	_mm_particles.instance_count = MAX_PARTICLES
	_mm_particles.visible_instance_count = 0

	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.10
	p_mesh.height = 0.20
	p_mesh.radial_segments = 8
	p_mesh.rings = 4
	_mm_particles.mesh = p_mesh

	var p_mat := StandardMaterial3D.new()
	p_mat.vertex_color_use_as_albedo = true
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	p_mmi.material_override = p_mat
	p_mmi.multimesh = _mm_particles
	p_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p_mmi)

	# 2. Marcas de pneu no asfalto (1 draw call!)
	var t_mmi := MultiMeshInstance3D.new()
	_mm_tracks = MultiMesh.new()
	_mm_tracks.transform_format = MultiMesh.TRANSFORM_3D
	_mm_tracks.use_colors = true
	_mm_tracks.instance_count = MAX_TRACKS
	_mm_tracks.visible_instance_count = 0

	var t_mesh := BoxMesh.new()
	t_mesh.size = Vector3(1.0, 0.01, 0.14)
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
	var tor := TorusMesh.new()
	tor.inner_radius = 0.86
	tor.outer_radius = 1.0
	tor.rings = 24
	tor.ring_segments = 10
	for i in range(MAX_SHOCKWAVES):
		var mi := MeshInstance3D.new()
		mi.mesh = tor
		var mat := _make_mat(Color("#38bdf8"), true, 2.2)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_shockwave_pool.append({"node": mi, "mat": mat})


func _init_projectile_pool() -> void:
	var cap_bolt := CapsuleMesh.new()
	cap_bolt.radius = 0.07
	cap_bolt.height = 0.42

	var mat_rocket_body := _make_mat(Color("#f8fafc"), false, 0.2, false, 0.25, 0.4)
	var mat_rocket_tip := _make_mat(Color("#ef4444"), false, 1.0, false, 0.3, 0.2)
	var mat_rocket_fire := _make_mat(Color("#facc15"), true, 3.0)
	var mat_flame_outer := _make_mat(Color("#f97316", 0.85), true, 2.6)
	var mat_flame_core := _make_mat(Color("#fef08a"), true, 3.2)
	var mat_blade := _make_mat(Color("#06b6d4"), true, 2.8)
	var mat_gravel := _make_mat(Color("#a8a29e"), false, 0.0, false, 0.9, 0.05)

	var cyl_r := CylinderMesh.new()
	cyl_r.top_radius = 0.08
	cyl_r.bottom_radius = 0.08
	cyl_r.height = 0.46
	cyl_r.radial_segments = 10

	var cone_r := CylinderMesh.new()
	cone_r.top_radius = 0.005
	cone_r.bottom_radius = 0.085
	cone_r.height = 0.20
	cone_r.radial_segments = 10

	var cone_fire := CylinderMesh.new()
	cone_fire.top_radius = 0.005
	cone_fire.bottom_radius = 0.08
	cone_fire.height = 0.34
	cone_fire.radial_segments = 8

	var cap_flame_o := CapsuleMesh.new()
	cap_flame_o.radius = 0.22
	cap_flame_o.height = 1.10

	var cap_flame_i := CapsuleMesh.new()
	cap_flame_i.radius = 0.12
	cap_flame_i.height = 0.78

	var tor_blade := TorusMesh.new()
	tor_blade.inner_radius = 0.22
	tor_blade.outer_radius = 0.36
	tor_blade.rings = 16
	tor_blade.ring_segments = 6

	var sph_gravel := SphereMesh.new()
	sph_gravel.radius = 0.11
	sph_gravel.height = 0.22
	sph_gravel.radial_segments = 8
	sph_gravel.rings = 5

	for i in range(MAX_PROJECTILES):
		var root := Node3D.new()
		root.visible = false
		add_child(root)

		# 1. Disparo padrão suave (CapsuleMesh aditiva)
		var bolt := MeshInstance3D.new()
		bolt.mesh = cap_bolt
		bolt.rotation_degrees = Vector3(0, 0, 90)
		var mat_bolt := _make_mat(Color("#38bdf8"), true, 2.4)
		bolt.material_override = mat_bolt
		bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bolt)

		# 2. Míssil 3D esculpido (Interceptor V12)
		var rocket := Node3D.new()
		var rb := MeshInstance3D.new()
		rb.mesh = cyl_r
		rb.rotation_degrees = Vector3(0, 0, -90)
		rb.material_override = mat_rocket_body
		rocket.add_child(rb)
		var rt := MeshInstance3D.new()
		rt.mesh = cone_r
		rt.position = Vector3(0.32, 0, 0)
		rt.rotation_degrees = Vector3(0, 0, -90)
		rt.material_override = mat_rocket_tip
		rocket.add_child(rt)
		var rf := MeshInstance3D.new()
		rf.mesh = cone_fire
		rf.position = Vector3(-0.38, 0, 0)
		rf.rotation_degrees = Vector3(0, 0, 90)
		rf.material_override = mat_rocket_fire
		rocket.add_child(rf)
		root.add_child(rocket)

		# 3. Jato de Fogo suave (Camaro Dragster)
		var flame := Node3D.new()
		var fo := MeshInstance3D.new()
		fo.mesh = cap_flame_o
		fo.rotation_degrees = Vector3(0, 0, 90)
		fo.material_override = mat_flame_outer
		flame.add_child(fo)
		var fi := MeshInstance3D.new()
		fi.mesh = cap_flame_i
		fi.position = Vector3(0.10, 0, 0)
		fi.rotation_degrees = Vector3(0, 0, 90)
		fi.material_override = mat_flame_core
		flame.add_child(fi)
		root.add_child(flame)

		# 4. Lâmina supersônica ciano (F1 Monoposto)
		var blade := MeshInstance3D.new()
		blade.mesh = tor_blade
		blade.scale = Vector3(1.1, 0.25, 1.35)
		blade.material_override = mat_blade
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(blade)

		# 5. Cascalho (Lancer Evo)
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
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.03
	disc.radial_segments = 24

	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.90
	ring_m.outer_radius = 1.0
	ring_m.rings = 24
	ring_m.ring_segments = 8

	var flame_cone := CylinderMesh.new()
	flame_cone.top_radius = 0.01
	flame_cone.bottom_radius = 0.16
	flame_cone.height = 0.48
	flame_cone.radial_segments = 8

	var mat_fire_base := _make_mat(Color("#ea580c", 0.35), true, 1.8)
	var mat_fire_ring := _make_mat(Color("#facc15", 0.85), true, 2.4)
	var mat_fire_cone := _make_mat(Color("#f97316", 0.85), true, 2.5)
	var mat_oil := _make_mat(Color("#090612", 0.92), false, 0.05, true, 0.08, 0.85)
	var mat_oil_rim := _make_mat(Color("#9333ea", 0.55), true, 1.4)
	var mat_pit_base := _make_mat(Color("#22c55e", 0.22), true, 1.2)
	var mat_pit_ring := _make_mat(Color("#4ade80", 0.88), true, 2.4)
	var mat_smoke := _make_mat(Color("#cbd5e1", 0.20), false, 0.0, true, 0.95, 0.0)

	var smoke_sph := SphereMesh.new()
	smoke_sph.radius = 0.85
	smoke_sph.height = 0.9

	for i in range(MAX_HAZARDS):
		var root := Node3D.new()
		root.visible = false
		add_child(root)

		# FOGO (Supra MK4): anel luminoso + 5 chamas suaves
		var fire := Node3D.new()
		var fb := MeshInstance3D.new()
		fb.mesh = disc
		fb.material_override = mat_fire_base
		fire.add_child(fb)
		var fr := MeshInstance3D.new()
		fr.mesh = ring_m
		fr.position.y = 0.04
		fr.material_override = mat_fire_ring
		fire.add_child(fr)
		for k in range(5):
			var ang: float = k * (TAU / 5.0)
			var fc := MeshInstance3D.new()
			fc.mesh = flame_cone
			fc.position = Vector3(cos(ang) * 0.48, 0.24, sin(ang) * 0.48)
			fc.material_override = mat_fire_cone
			fire.add_child(fc)
		root.add_child(fire)

		# ÓLEO (Opala SS): disco brilhoso escuro + aro iridescente
		var oil := Node3D.new()
		var ob := MeshInstance3D.new()
		ob.mesh = disc
		ob.material_override = mat_oil
		oil.add_child(ob)
		var oring := MeshInstance3D.new()
		oring.mesh = ring_m
		oring.position.y = 0.03
		oring.material_override = mat_oil_rim
		oil.add_child(oring)
		root.add_child(oil)

		# PIT-STOP (Kombi Oficina): anel verde holográfico + cruz suave flutuante
		var pit := Node3D.new()
		var pb := MeshInstance3D.new()
		pb.mesh = disc
		pb.material_override = mat_pit_base
		pit.add_child(pb)
		var pr := MeshInstance3D.new()
		pr.mesh = ring_m
		pr.position.y = 0.04
		pr.material_override = mat_pit_ring
		pit.add_child(pr)
		var cross := Node3D.new()
		cross.position.y = 0.55
		var c1 := MeshInstance3D.new()
		var cb1 := BoxMesh.new()
		cb1.size = Vector3(0.45, 0.12, 0.12)
		c1.mesh = cb1
		c1.material_override = mat_pit_ring
		cross.add_child(c1)
		var c2 := MeshInstance3D.new()
		var cb2 := BoxMesh.new()
		cb2.size = Vector3(0.12, 0.45, 0.12)
		c2.mesh = cb2
		c2.material_override = mat_pit_ring
		cross.add_child(c2)
		pit.add_child(cross)
		root.add_child(pit)

		# FUMAÇA (Skyline R34): domo translúcido suave
		var smoke := MeshInstance3D.new()
		smoke.mesh = smoke_sph
		smoke.position.y = 0.28
		smoke.material_override = mat_smoke
		root.add_child(smoke)

		_hazard_pool.append({
			"root": root,
			"fire": fire,
			"oil": oil,
			"pit": pit,
			"pit_cross": cross,
			"smoke": smoke,
		})


func _init_hook_pool() -> void:
	var cable_m := CylinderMesh.new()
	cable_m.top_radius = 0.045
	cable_m.bottom_radius = 0.045
	cable_m.height = 1.0
	cable_m.radial_segments = 8
	var mat_cable := _make_mat(Color("#facc15"), false, 1.4, false, 0.2, 0.8)
	var mat_claw := _make_mat(Color("#f59e0b"), false, 1.8, false, 0.2, 0.8)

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
		var tor := TorusMesh.new()
		tor.inner_radius = 0.14
		tor.outer_radius = 0.22
		claw.mesh = tor
		claw.material_override = mat_claw
		root.add_child(claw)

		_hook_pool.append({"root": root, "cable": cable, "claw": claw})


func _init_scorch_pool() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 16
	var mat := _make_mat(Color(0.03, 0.02, 0.02, 0.72), false, 0.0, true, 0.98, 0.0)
	for i in range(MAX_SCORCHES):
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_scorch_pool.append(mi)


func sync_from_engine(engine_ref: Variant, px_to_3d: float, dt: float) -> void:
	_clock += dt

	# 1. Partículas via MultiMesh (1 draw call!)
	var p_count: int = mini(engine_ref.particles.size(), MAX_PARTICLES)
	_mm_particles.visible_instance_count = p_count
	for i in range(p_count):
		var pt: Dictionary = engine_ref.particles[i]
		var p3 := Vector3(pt["pos"].x * px_to_3d, 0.28 + (1.0 - pt["alpha"]) * 0.65, pt["pos"].y * px_to_3d)
		var sc: float = clampf(pt["size"] * 0.28 * pt["alpha"], 0.15, 2.2)
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), p3)
		_mm_particles.set_instance_transform(i, xf)
		_mm_particles.set_instance_color(i, Color(pt["color"], pt["alpha"]))

	# 2. Marcas de pneu via MultiMesh (1 draw call!)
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

	# 3. Ondas de choque (Pool)
	for i in range(MAX_SHOCKWAVES):
		var entry: Dictionary = _shockwave_pool[i]
		if i < engine_ref.shockwaves.size():
			var sw: Dictionary = engine_ref.shockwaves[i]
			var r3: float = maxf(0.18, sw["radius"] * px_to_3d)
			var n: MeshInstance3D = entry["node"]
			n.visible = true
			n.position = Vector3(sw["pos"].x * px_to_3d, 0.12, sw["pos"].y * px_to_3d)
			n.scale = Vector3(r3, 0.5, r3)
			var m: StandardMaterial3D = entry["mat"]
			m.albedo_color = Color(sw["color"], sw["alpha"])
			m.emission = sw["color"]
			m.emission_energy_multiplier = 2.4 * sw["alpha"]
		else:
			entry["node"].visible = false

	# 4. Projéteis esculpidos (Pool)
	for i in range(MAX_PROJECTILES):
		var pe: Dictionary = _proj_pool[i]
		if i < engine_ref.projectiles.size():
			var prj: Dictionary = engine_ref.projectiles[i]
			var root: Node3D = pe["root"]
			root.visible = true
			root.position = Vector3(prj["pos"].x * px_to_3d, 0.40, prj["pos"].y * px_to_3d)
			root.rotation.y = -atan2(prj["vel"].y, prj["vel"].x)

			var style: String = prj.get("style", "bolt")
			pe["bolt"].visible = (style == "bolt")
			pe["rocket"].visible = (style == "rocket")
			pe["flame"].visible = (style == "flame")
			pe["blade"].visible = (style == "blade")
			pe["gravel"].visible = (style == "gravel")
			if style == "bolt":
				pe["mat_bolt"].albedo_color = prj["color"]
				pe["mat_bolt"].emission = prj["color"]
		else:
			pe["root"].visible = false

	# 5. Hazards na pista (Pool)
	for i in range(MAX_HAZARDS):
		var he: Dictionary = _hazard_pool[i]
		if i < engine_ref.hazards.size():
			var hz: Dictionary = engine_ref.hazards[i]
			var root: Node3D = he["root"]
			var r3: float = hz["radius"] * px_to_3d
			root.visible = true
			root.position = Vector3(hz["pos"].x * px_to_3d, 0.03, hz["pos"].y * px_to_3d)
			root.scale = Vector3(r3, 1.0, r3)
			var htype: String = hz["type"]
			he["fire"].visible = (htype == "fire")
			he["oil"].visible = (htype == "oil")
			he["pit"].visible = (htype == "pit_stop")
			he["smoke"].visible = (htype == "smoke")
			if htype == "fire":
				he["fire"].rotation.y = _clock * 1.2
			elif htype == "pit_stop":
				he["pit_cross"].rotation.y = _clock * 2.0
		else:
			he["root"].visible = false

	# 6. Correntes do Gancho de Reboque (Pool)
	for i in range(MAX_HOOKS):
		var hke: Dictionary = _hook_pool[i]
		if i < engine_ref.hook_lines.size():
			var hk: Dictionary = engine_ref.hook_lines[i]
			var a3 := Vector3(hk["from"].x * px_to_3d, 0.42, hk["from"].y * px_to_3d)
			var b3 := Vector3(hk["to"].x * px_to_3d, 0.42, hk["to"].y * px_to_3d)
			var dist: float = maxf(0.1, a3.distance_to(b3))
			var root: Node3D = hke["root"]
			root.visible = true
			root.position = (a3 + b3) * 0.5
			root.rotation.y = -atan2(b3.z - a3.z, b3.x - a3.x)
			hke["cable"].scale = Vector3(1.0, dist, 1.0)
			hke["claw"].position = Vector3(dist * 0.5, 0.0, 0.0)
		else:
			hke["root"].visible = false

	# 7. Marcas de queimado (Pool)
	for i in range(MAX_SCORCHES):
		var sm: MeshInstance3D = _scorch_pool[i]
		if i < engine_ref.scorch_marks.size():
			var sc: Dictionary = engine_ref.scorch_marks[i]
			var r3: float = sc["radius"] * px_to_3d
			sm.visible = true
			sm.position = Vector3(sc["pos"].x * px_to_3d, 0.022, sc["pos"].y * px_to_3d)
			sm.scale = Vector3(r3, 1.0, r3)
		else:
			sm.visible = false
