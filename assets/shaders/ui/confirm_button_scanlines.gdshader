shader_type canvas_item;
render_mode unshaded;

varying float local_row;

void vertex() {
	local_row = VERTEX.y;
}

void fragment() {
	float row = local_row - TIME * 14.0;
	float distance_to_line = abs(fract(row / 7.0 + 0.5) - 0.5) * 7.0;
	COLOR.a *= 1.0 - smoothstep(0.3, 1.15, distance_to_line);
}
