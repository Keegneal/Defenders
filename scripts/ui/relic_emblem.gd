extends Control
## Simple vector emblem for loadout cards: a blood drop or a padlock.

@export_enum("drop", "lock") var kind := "drop"
@export var color := Color("ee8497")

func _draw() -> void:
	var center := size * 0.5
	var unit := minf(size.x, size.y) * 0.32
	if kind == "drop":
		draw_circle(center + Vector2(0, unit * 0.15), unit * 1.25, Color(color, 0.12))
		var points := PackedVector2Array()
		# Teardrop: a point on top flowing into a round base.
		for i in range(33):
			var t := float(i) / 32.0 * TAU
			var r := unit * 0.62
			var p := Vector2(sin(t) * r, cos(t) * r * 0.95)
			points.append(center + Vector2(0, unit * 0.35) + p)
		draw_colored_polygon(points, color)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0, -unit * 1.05),
			center + Vector2(unit * 0.56, unit * 0.12),
			center + Vector2(-unit * 0.56, unit * 0.12),
		]), color)
		draw_circle(center + Vector2(-unit * 0.22, unit * 0.32), unit * 0.14, Color(1, 1, 1, 0.45))
	else:
		var body := Rect2(center + Vector2(-unit * 0.6, -unit * 0.1), Vector2(unit * 1.2, unit * 0.95))
		draw_arc(center + Vector2(0, -unit * 0.1), unit * 0.4, PI, TAU, 16, color, maxf(2.0, unit * 0.16))
		draw_rect(body, color)
		draw_circle(body.get_center() + Vector2(0, -unit * 0.08), unit * 0.12, Color(0.05, 0.065, 0.09))
