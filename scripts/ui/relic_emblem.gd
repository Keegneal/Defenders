extends Control
## Simple vector emblem for loadout cards: a blood drop, a skull or a padlock.

@export_enum("drop", "skull", "lock", "shield", "banner") var kind := "drop"
@export var color := Color("ee8497")

func _draw() -> void:
	var center := size * 0.5
	var unit := minf(size.x, size.y) * 0.32
	if kind in ["banner", "shield"]:
		draw_circle(center, unit * 1.22, Color(color, 0.11))
		var points := PackedVector2Array()
		var shape := [Vector2(-0.8,-0.78), Vector2(0,-1), Vector2(0.8,-0.78), Vector2(0.66,0.36), Vector2(0,1.03), Vector2(-0.66,0.36)]
		if kind == "banner":
			shape = [Vector2(-0.72,-0.73), Vector2(0.92,-0.73), Vector2(0.54,-0.14), Vector2(0.92,0.42), Vector2(-0.72,0.42)]
			draw_line(center + Vector2(-0.78,-0.96)*unit, center + Vector2(-0.78,1.0)*unit, color, 3.0, true)
		for v in shape: points.append(center + v * unit)
		draw_colored_polygon(points, color)
		draw_line(center + Vector2(0,-0.56)*unit,center + Vector2(0,0.19)*unit,Color("192535"),3.0,true)
		draw_line(center + Vector2(-0.33,-0.22)*unit,center + Vector2(0.33,-0.22)*unit,Color("192535"),3.0,true)
	elif kind == "drop":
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
	elif kind == "skull":
		draw_circle(center + Vector2(0, unit * 0.1), unit * 1.25, Color(color, 0.12))
		draw_circle(center + Vector2(0, -unit * 0.15), unit * 0.78, color)
		draw_rect(Rect2(center + Vector2(-unit * 0.42, unit * 0.3), Vector2(unit * 0.84, unit * 0.5)), color)
		var hollow := Color(0.05, 0.065, 0.09)
		draw_circle(center + Vector2(-unit * 0.3, -unit * 0.12), unit * 0.2, hollow)
		draw_circle(center + Vector2(unit * 0.3, -unit * 0.12), unit * 0.2, hollow)
		draw_colored_polygon(PackedVector2Array([center + Vector2(0, unit * 0.08), center + Vector2(unit * 0.1, unit * 0.3), center + Vector2(-unit * 0.1, unit * 0.3)]), hollow)
		for i in range(3):
			var x := (i - 1) * unit * 0.24
			draw_line(center + Vector2(x, unit * 0.48), center + Vector2(x, unit * 0.8), hollow, maxf(1.5, unit * 0.06))
	else:
		var body := Rect2(center + Vector2(-unit * 0.6, -unit * 0.1), Vector2(unit * 1.2, unit * 0.95))
		draw_arc(center + Vector2(0, -unit * 0.1), unit * 0.4, PI, TAU, 16, color, maxf(2.0, unit * 0.16))
		draw_rect(body, color)
		draw_circle(body.get_center() + Vector2(0, -unit * 0.08), unit * 0.12, Color(0.05, 0.065, 0.09))
