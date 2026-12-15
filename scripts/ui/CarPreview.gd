class_name CarPreview
extends Control

## Renderiza uma miniatura vetorial nítida de qualquer carro para cartas da loja e inspetor.
var blueprint: Dictionary = {}
var star: int = 1
var car_scale: float = 1.05


func set_car(bp: Dictionary, p_star: int = 1, p_scale: float = 1.05) -> void:
	blueprint = bp
	star = p_star
	car_scale = p_scale
	queue_redraw()


func _draw() -> void:
	if blueprint.is_empty():
		return
	CarVisual.draw_car(self, size * 0.5, -0.15, blueprint, car_scale, star, false, 0.0, 0.0, false)
