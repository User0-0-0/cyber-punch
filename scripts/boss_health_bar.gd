extends Control

const FRAME_COLOR := Color("#ba73ff")
const GLOW_COLOR := Color(0.62, 0.28, 1.0, 0.22)
const TRACK_COLOR := Color("#170723")
const FILL_COLOR := Color("#973ef2")
const DIAMOND_COLOR := Color("#33104d")
const HIGHLIGHT_COLOR := Color("#f0d8ff")

var _health_ratio := 0.0


# Setup and drawing

func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x <= 8.0:
		return

	var center := size * 0.5
	var track := Rect2(2.0, center.y - 9.0, size.x - 4.0, 18.0)
	var outline := _chamfered_ends(track, 15.0)
	_draw_outline(outline, GLOW_COLOR, 7.0)
	draw_colored_polygon(outline, TRACK_COLOR)
	_draw_outline(outline, FRAME_COLOR, 2.0)

	var fill := track.grow(-3.0)
	fill.size.x *= _health_ratio
	if fill.size.x >= 1.0:
		draw_colored_polygon(_chamfered_ends(fill, 11.0), FILL_COLOR)

	var diamond := _diamond(center, 23.0)
	_draw_outline(diamond, GLOW_COLOR, 6.0)
	draw_colored_polygon(diamond, TRACK_COLOR)
	_draw_outline(diamond, FRAME_COLOR, 2.0)

	var inner := _diamond(center, 15.0)
	draw_colored_polygon(inner, DIAMOND_COLOR)
	_draw_outline(inner, FRAME_COLOR, 1.5)
	draw_line(center + Vector2(0, -7), center + Vector2(0, 2), HIGHLIGHT_COLOR, 2.5, true)
	draw_circle(center + Vector2(0, 6), 1.6, HIGHLIGHT_COLOR, true, -1.0, true)


# Health updates

func set_health(current: float, maximum: float) -> void:
	_health_ratio = clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	queue_redraw()


# Bar and diamond geometry

func _draw_outline(points: PackedVector2Array, color: Color, width: float) -> void:
	var outline := points.duplicate()
	outline.append(outline[0])
	draw_polyline(outline, color, width, true)


func _chamfered_ends(rect: Rect2, chamfer: float) -> PackedVector2Array:
	var left := rect.position.x
	var right := rect.end.x
	var top := rect.position.y
	var bottom := rect.end.y
	var middle := rect.get_center().y
	var cut := minf(chamfer, rect.size.x * 0.45)
	return PackedVector2Array([
		Vector2(left, middle),
		Vector2(left + cut, top),
		Vector2(right - cut, top),
		Vector2(right, middle),
		Vector2(right - cut, bottom),
		Vector2(left + cut, bottom),
	])


func _diamond(center: Vector2, radius: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
