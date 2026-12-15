class_name CarPreview
extends Control

## Renderiza o EXATO modelo 3D (CarModel3D) do carro em um mini estúdio 3D transparente
## para que as cartas da loja e o inspetor sejam idênticos aos carros na pista!

var sub_container: SubViewportContainer
var sub_viewport: SubViewport
var world: Node3D
var car_holder: Node3D
var _pending_bp: Dictionary = {}
var _pending_star: int = 1
var _built: bool = false
var _spinning: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_studio()
	if not _pending_bp.is_empty():
		_spawn_model(_pending_bp, _pending_star)


func _process(delta: float) -> void:
	if _spinning and car_holder != null:
		car_holder.rotation.y += delta * 1.65


func set_spinning(active: bool) -> void:
	_spinning = active
	if sub_viewport != null:
		sub_viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_ONCE
		)
	if not active and car_holder != null:
		car_holder.rotation.y = 0.0


func _build_studio() -> void:
	if _built:
		return
	_built = true

	sub_container = SubViewportContainer.new()
	sub_container.stretch = true
	sub_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	sub_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub_container)

	sub_viewport = SubViewport.new()
	sub_viewport.own_world_3d = true
	sub_viewport.transparent_bg = true
	sub_viewport.msaa_3d = Viewport.MSAA_2X
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	sub_container.add_child(sub_viewport)

	world = Node3D.new()
	sub_viewport.add_child(world)

	var cam := Camera3D.new()
	cam.fov = 34.0
	cam.position = Vector3(1.55, 1.45, 1.85)
	world.add_child(cam)
	cam.look_at(Vector3(0.0, 0.28, 0.0), Vector3.UP)

	var light := DirectionalLight3D.new()
	light.light_energy = 1.65
	light.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	world.add_child(light)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.65
	rim.light_color = Color("#bae6fd")
	rim.rotation_degrees = Vector3(-25.0, -145.0, 0.0)
	world.add_child(rim)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e2e8f0")
	env.ambient_light_energy = 0.75
	env_node.environment = env
	world.add_child(env_node)

	car_holder = Node3D.new()
	world.add_child(car_holder)


func set_car(bp: Dictionary, p_star: int = 1, _p_scale: float = 1.0) -> void:
	_pending_bp = bp
	_pending_star = p_star
	if _built:
		_spawn_model(bp, p_star)


func _spawn_model(bp: Dictionary, p_star: int) -> void:
	for child in car_holder.get_children():
		child.queue_free()
	var model := CarModel3D.create_for_blueprint(bp, p_star)
	model.rotation_degrees.y = 22.0
	car_holder.add_child(model)
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
