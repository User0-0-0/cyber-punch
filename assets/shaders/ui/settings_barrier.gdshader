shader_type canvas_item;
render_mode unshaded;

#include "res://assets/shaders/tutorial/barrier_stripes.gdshaderinc"

uniform vec4 accent_color : source_color = vec4(1.0, 0.09, 0.2, 1.0);

varying vec2 panel_position;

void vertex() {
	panel_position = VERTEX;
}

void fragment() {
	float phase = (panel_position.x - panel_position.y * 0.72) / 18.0 - TIME * 0.9;
	float stripe = barrier_stripe(phase);
	vec3 base = vec3(0.021, 0.016, 0.033);
	COLOR = vec4(mix(base, accent_color.rgb, 0.065 + stripe * 0.36), 1.0);
}
