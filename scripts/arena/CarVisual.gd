class_name CarVisual
extends RefCounted

## Desenha carros icônicos em top-down 2D com silhuetas distintas (orientados para +X).
static func draw_car(
	canvas: CanvasItem,
	pos: Vector2,
	angle: float,
	bp: Dictionary,
	scale_val: float = 1.0,
	star: int = 1,
	boosted: bool = false,
	hit_flash: float = 0.0,
	jump_height: float = 0.0,
	draw_headlights: bool = true
) -> void:
	var visual_scale: float = scale_val * (1.0 + jump_height * 0.45)
	var xform := Transform2D(angle, pos)
	var shadow_offset := Vector2(3.0 + jump_height * 14.0, 4.0 + jump_height * 16.0)

	# Sombra no asfalto (afasta quando o carro salta!)
	canvas.draw_set_transform(pos + shadow_offset, angle, Vector2(scale_val, scale_val))
	canvas.draw_rect(Rect2(-22, -13, 44, 26), Color(0, 0, 0, 0.42), true)

	# Transform principal do carro
	canvas.draw_set_transform(pos, angle, Vector2(visual_scale, visual_scale))

	var primary: Color = Color.WHITE if hit_flash > 0.25 else bp["primary"]
	var accent: Color = Color.WHITE if hit_flash > 0.25 else bp["accent"]
	var chassis: String = bp["chassis"]

	# Aura sutil de estrelas (2★ ciano, 3★ dourado)
	if star >= 2:
		var aura_col := Color("#facc15", 0.35) if star == 3 else Color("#38bdf8", 0.28)
		canvas.draw_circle(Vector2.ZERO, 24.0, aura_col)

	# Faróis dianteiros
	if draw_headlights:
		var cone := PackedVector2Array([
			Vector2(18, -8),
			Vector2(48, -16),
			Vector2(48, 16),
			Vector2(18, 8),
		])
		canvas.draw_colored_polygon(cone, Color(1.0, 0.98, 0.82, 0.14))

	# Chama de Nitro no escapamento quando acelerado
	if boosted:
		var flame_len: float = 14.0 + randf() * 8.0
		var f1 := PackedVector2Array([Vector2(-21, -6), Vector2(-21 - flame_len, -4), Vector2(-21, -2)])
		var f2 := PackedVector2Array([Vector2(-21, 2), Vector2(-21 - flame_len, 4), Vector2(-21, 6)])
		canvas.draw_colored_polygon(f1, Color("#38bdf8", 0.9))
		canvas.draw_colored_polygon(f2, Color("#facc15", 0.9))

	# Rodas
	_draw_wheels(canvas, chassis)

	# Chassi específico por carro icônico
	match chassis:
		"kombi":
			# Van clássica com teto branco e cruz de oficina
			canvas.draw_rect(Rect2(-21, -12, 42, 24), primary, true)
			canvas.draw_rect(Rect2(-19, -10, 36, 20), accent, true)
			# Frente em V clássica da Kombi
			var v_front := PackedVector2Array([Vector2(21, -12), Vector2(12, 0), Vector2(21, 12)])
			canvas.draw_colored_polygon(v_front, primary)
			# Para-brisa panorâmico dianteiro
			canvas.draw_rect(Rect2(13, -9, 5, 18), Color("#1e293b"), true)
			# Rack de teto + cruz médica/oficina
			canvas.draw_rect(Rect2(-14, -7, 16, 14), Color("#334155"), false, 1.8)
			canvas.draw_rect(Rect2(-9, -2, 6, 4), primary, true)
			canvas.draw_rect(Rect2(-7, -4, 2, 8), primary, true)

		"fusca":
			# Para-lamas arredondados icônicos do Fusca Baja
			canvas.draw_circle(Vector2(11, -10), 6.0, primary)
			canvas.draw_circle(Vector2(11, 10), 6.0, primary)
			canvas.draw_circle(Vector2(-11, -10), 6.5, primary)
			canvas.draw_circle(Vector2(-11, 10), 6.5, primary)
			# Corpo oval
			canvas.draw_rect(Rect2(-16, -9, 34, 18), primary, true)
			canvas.draw_circle(Vector2(15, 0), 8.5, primary)
			# Teto arredondado + faixa baja
			canvas.draw_rect(Rect2(-10, -7, 16, 14), Color("#0f172a"), true)
			canvas.draw_rect(Rect2(-8, -5.5, 11, 11), primary.lightened(0.15), true)
			# Motor traseiro exposto estilo Baja
			canvas.draw_rect(Rect2(-22, -6, 6, 12), Color("#94a3b8"), true)
			canvas.draw_line(Vector2(-22, -4), Vector2(-17, -4), accent, 2.0)
			canvas.draw_line(Vector2(-22, 4), Vector2(-17, 4), accent, 2.0)

		"opala":
			# Cupê clássico longo com faixas SS pretas no capô
			canvas.draw_rect(Rect2(-22, -11, 44, 22), primary, true)
			# Para-choques cromados
			canvas.draw_rect(Rect2(21, -11, 2.5, 22), Color("#e2e8f0"), true)
			canvas.draw_rect(Rect2(-23.5, -11, 2.5, 22), Color("#e2e8f0"), true)
			# Faixas SS pretas largas
			canvas.draw_rect(Rect2(5, -6, 15, 4), accent, true)
			canvas.draw_rect(Rect2(5, 2, 15, 4), accent, true)
			# Cabine clássica
			canvas.draw_rect(Rect2(-12, -8.5, 16, 17), Color("#0f172a"), true)
			canvas.draw_rect(Rect2(-9, -6.5, 9, 13), primary.darkened(0.1), true)

		"lancer":
			# Rally Evo com entrada de ar no capô e aerofólio alto
			canvas.draw_rect(Rect2(-20, -10.5, 40, 21), primary, true)
			# Faixa branca de rally lateral
			canvas.draw_rect(Rect2(-18, -10.5, 36, 2.5), accent, true)
			canvas.draw_rect(Rect2(-18, 8.0, 36, 2.5), accent, true)
			# Entrada de ar no capô
			canvas.draw_rect(Rect2(8, -4.5, 6, 9), Color("#1e293b"), true)
			# Cabine + scoop de teto
			canvas.draw_rect(Rect2(-10, -8, 16, 16), Color("#0f172a"), true)
			canvas.draw_rect(Rect2(-2, -2, 5, 4), accent, true)
			# Aerofólio traseiro largo
			canvas.draw_rect(Rect2(-21, -11.5, 4, 23), accent, true)

		"guincho":
			# Caminhão Guincho pesado com cabine + plataforma + lança de gancho
			# Cabine dianteira
			canvas.draw_rect(Rect2(4, -12, 18, 24), primary, true)
			canvas.draw_rect(Rect2(15, -10, 5, 20), Color("#38bdf8", 0.7), true)
			# Giroflex de alerta no teto
			canvas.draw_rect(Rect2(8, -7, 3, 14), Color("#fde047"), true)
			# Plataforma traseira
			canvas.draw_rect(Rect2(-22, -11.5, 26, 23), accent, true)
			# Lança metálica do guincho + gancho
			canvas.draw_line(Vector2(2, 0), Vector2(-24, 0), Color("#cbd5e1"), 4.0)
			canvas.draw_circle(Vector2(-24, 0), 3.5, Color("#facc15"))
			# Para-choque reforçado
			canvas.draw_rect(Rect2(22, -12, 3, 24), Color("#cbd5e1"), true)

		"supra":
			# Supra MK4 curvo com capô longo e asa curva icônica
			var body := PackedVector2Array([
				Vector2(21, -7), Vector2(15, -11), Vector2(-17, -11), Vector2(-21, -8),
				Vector2(-21, 8), Vector2(-17, 11), Vector2(15, 11), Vector2(21, 7),
			])
			canvas.draw_colored_polygon(body, primary)
			# Grafismo lateral drift
			canvas.draw_line(Vector2(-14, -9), Vector2(12, -5), accent, 2.5)
			canvas.draw_line(Vector2(-14, 9), Vector2(12, 5), accent, 2.5)
			# Cabine recuada
			canvas.draw_rect(Rect2(-12, -7.5, 15, 15), Color("#0f172a"), true)
			# Aerofólio traseiro Supra
			canvas.draw_rect(Rect2(-20, -11, 3.5, 22), Color("#0f172a"), true)
			canvas.draw_rect(Rect2(-20, -10, 2, 20), accent, true)

		"camaro":
			# Dragster com supercharger gigante cromado no capô e barra anti-empinada
			canvas.draw_rect(Rect2(-20, -11.5, 42, 23), primary, true)
			# Faixas de arrancada
			canvas.draw_rect(Rect2(-19, -4, 40, 2.5), accent, true)
			canvas.draw_rect(Rect2(-19, 1.5, 40, 2.5), accent, true)
			# Cabine
			canvas.draw_rect(Rect2(-12, -8, 14, 16), Color("#0f172a"), true)
			# Supercharger V8 cromado exposto
			canvas.draw_rect(Rect2(6, -5, 10, 10), Color("#e2e8f0"), true)
			canvas.draw_rect(Rect2(10, -3.5, 5, 7), Color("#ef4444"), true)
			# Wheelie bar traseira
			canvas.draw_line(Vector2(-20, -6), Vector2(-27, -4), Color("#94a3b8"), 2.0)
			canvas.draw_line(Vector2(-20, 6), Vector2(-27, 4), Color("#94a3b8"), 2.0)

		"delorean":
			# Cunha de aço escovado com venezianas traseiras e reator azul
			var wedge := PackedVector2Array([
				Vector2(22, -7), Vector2(14, -11), Vector2(-20, -11),
				Vector2(-20, 11), Vector2(14, 11), Vector2(22, 7),
			])
			canvas.draw_colored_polygon(wedge, primary)
			# Para-brisa inclinado
			canvas.draw_rect(Rect2(-2, -8.5, 10, 17), Color("#0f172a"), true)
			# Venezianas traseiras icônicas
			for i in range(4):
				var lx: float = -5.0 - i * 3.5
				canvas.draw_line(Vector2(lx, -8), Vector2(lx, 8), Color("#1e293b"), 2.0)
			# Trilha de energia azul (Flux Capacitor)
			canvas.draw_rect(Rect2(-21, -8, 3, 5), accent, true)
			canvas.draw_rect(Rect2(-21, 3, 3, 5), accent, true)
			canvas.draw_line(Vector2(-18, -11), Vector2(16, -11), accent, 1.8)
			canvas.draw_line(Vector2(-18, 11), Vector2(16, 11), accent, 1.8)

		"skyline":
			# R34 GT-R azul com capô de carbono e faixas prateadas
			canvas.draw_rect(Rect2(-21, -10.5, 42, 21), primary, true)
			# Capô carbono
			canvas.draw_rect(Rect2(7, -8.5, 12, 17), Color("#1e293b"), true)
			# Faixas duplas
			canvas.draw_rect(Rect2(-20, -3.5, 40, 2), Color("#e2e8f0"), true)
			canvas.draw_rect(Rect2(-20, 1.5, 40, 2), Color("#e2e8f0"), true)
			# Cabine
			canvas.draw_rect(Rect2(-11, -8, 16, 16), Color("#0f172a"), true)
			# Aerofólio GT-R
			canvas.draw_rect(Rect2(-21, -11, 3.5, 22), accent, true)

		"interceptor":
			# Interceptor V12 armado com pods de mísseis no teto e bullbar
			canvas.draw_rect(Rect2(-21, -11.5, 42, 23), primary, true)
			canvas.draw_rect(Rect2(-10, -8, 15, 16), Color("#0f172a"), true)
			# Pods de mísseis duplos nas laterais do teto
			canvas.draw_rect(Rect2(-8, -12, 14, 4.5), Color("#334155"), true)
			canvas.draw_rect(Rect2(-8, 7.5, 14, 4.5), Color("#334155"), true)
			canvas.draw_circle(Vector2(6, -9.8), 2.2, accent)
			canvas.draw_circle(Vector2(6, 9.8), 2.2, accent)
			# Bullbar dianteiro blindado
			canvas.draw_rect(Rect2(20, -12, 3, 24), Color("#94a3b8"), true)

		"f1":
			# Fórmula 1 inconfundível: asa dianteira larga, bico fino, cockpit halo, asa DRS
			# Asa dianteira
			canvas.draw_rect(Rect2(17, -14, 5, 28), accent, true)
			# Asa traseira DRS
			canvas.draw_rect(Rect2(-23, -12, 5, 24), accent, true)
			# Fuselagem + sidepods
			var f1_body := PackedVector2Array([
				Vector2(21, -2.5), Vector2(8, -4.5), Vector2(3, -10), Vector2(-14, -9),
				Vector2(-20, -4), Vector2(-20, 4), Vector2(-14, 9), Vector2(3, 10),
				Vector2(8, 4.5), Vector2(21, 2.5),
			])
			canvas.draw_colored_polygon(f1_body, primary)
			# Cockpit + capacete do piloto
			canvas.draw_rect(Rect2(-7, -4, 11, 8), Color("#0f172a"), true)
			canvas.draw_circle(Vector2(-2, 0), 3.2, Color("#fde047"))

		"bugatti":
			# Hypercar esculpido com linha C lateral e centro em ferradura
			var hyper := PackedVector2Array([
				Vector2(22, -5), Vector2(14, -12), Vector2(-14, -12.5), Vector2(-22, -7),
				Vector2(-22, 7), Vector2(-14, 12.5), Vector2(14, 12), Vector2(22, 5),
			])
			canvas.draw_colored_polygon(hyper, primary)
			# Parte traseira escura bi-tom
			canvas.draw_rect(Rect2(-20, -10.5, 20, 21), Color("#0f172a"), true)
			# Linha C luminosa característica
			canvas.draw_arc(Vector2(-2, -10), 9.0, 0.2, 2.9, 12, accent, 2.2)
			canvas.draw_arc(Vector2(-2, 10), 9.0, -2.9, -0.2, 12, accent, 2.2)
			# Espinha dorsal central
			canvas.draw_line(Vector2(-21, 0), Vector2(20, 0), accent, 2.0)

		_:
			canvas.draw_rect(Rect2(-20, -11, 40, 22), primary, true)

	# Faróis & lanternas traseiras
	canvas.draw_rect(Rect2(19, -8.5, 2.5, 4), Color("#fef9c3"), true)
	canvas.draw_rect(Rect2(19, 4.5, 2.5, 4), Color("#fef9c3"), true)
	canvas.draw_rect(Rect2(-21, -8.5, 2, 4.5), Color("#ef4444"), true)
	canvas.draw_rect(Rect2(-21, 4, 2, 4.5), Color("#ef4444"), true)

	# Reset transform
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_wheels(canvas: CanvasItem, chassis: String) -> void:
	var wheel_col := Color("#090d14")
	if chassis == "f1":
		# Pneus slick largos expostos
		canvas.draw_rect(Rect2(8, -15, 9, 5.5), wheel_col, true)
		canvas.draw_rect(Rect2(8, 9.5, 9, 5.5), wheel_col, true)
		canvas.draw_rect(Rect2(-17, -15.5, 11, 6), wheel_col, true)
		canvas.draw_rect(Rect2(-17, 9.5, 11, 6), wheel_col, true)
	elif chassis == "guincho" or chassis == "fusca":
		# Pneus robustos
		canvas.draw_rect(Rect2(7, -14.5, 10, 4.5), wheel_col, true)
		canvas.draw_rect(Rect2(7, 10, 10, 4.5), wheel_col, true)
		canvas.draw_rect(Rect2(-16, -14.5, 10, 4.5), wheel_col, true)
		canvas.draw_rect(Rect2(-16, 10, 10, 4.5), wheel_col, true)
	else:
		canvas.draw_rect(Rect2(8, -13, 8, 3.5), wheel_col, true)
		canvas.draw_rect(Rect2(8, 9.5, 8, 3.5), wheel_col, true)
		canvas.draw_rect(Rect2(-16, -13, 8, 3.5), wheel_col, true)
		canvas.draw_rect(Rect2(-16, 9.5, 8, 3.5), wheel_col, true)
