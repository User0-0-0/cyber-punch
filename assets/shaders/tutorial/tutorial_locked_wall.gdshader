shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://assets/shaders/tutorial/barrier_stripes.gdshaderinc"

uniform vec4 stripe_color : source_color = vec4(1.0, 0.055, 0.12, 1.0);
uniform vec4 warning_color : source_color = vec4(1.0, 0.29, 0.26, 1.0);
uniform float warning_center_y = -20.15;

varying vec2 panel_position;

void vertex() {
	panel_position = VERTEX.xy;
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 segment = b - a;
	float along = clamp(dot(p - a, segment) / dot(segment, segment), 0.0, 1.0);
	return length(p - a - along * segment);
}

void fragment() {
	float phase = (panel_position.x + panel_position.y * 0.72) * 2.5 - TIME * 0.9;
	float stripe = barrier_stripe(phase);
	float edge_distance = min(min(UV.x, 1.0 - UV.x) * 4.0, min(UV.y, 1.0 - UV.y) * 45.0);
	float rim = 1.0 - smoothstep(0.018, 0.040, edge_distance);

	vec2 icon = panel_position - vec2(0.0, warning_center_y);
	vec2 top = vec2(0.0, 0.48);
	vec2 left = vec2(-0.53, -0.37);
	vec2 right = vec2(0.53, -0.37);
	float triangle = min(segment_distance(icon, top, left), min(segment_distance(icon, left, right), segment_distance(icon, right, top)));
	float mark = min(segment_distance(icon, vec2(0.0, 0.15), vec2(0.0, -0.06)), length(icon - vec2(0.0, -0.22)));
	float icon_distance = min(triangle, mark);
	float icon_aa = max(length(fwidth(panel_position)) * 0.5, 0.001);
	float warning_visibility = 1.0 - smoothstep(7.0, 8.0, length(VERTEX));
	float warning = (1.0 - smoothstep(0.033 - icon_aa, 0.033 + icon_aa, icon_distance)) * warning_visibility;
	float halo = (1.0 - smoothstep(0.04, 0.13, icon_distance)) * warning_visibility;
	float around_warning = smoothstep(0.44, 0.94, length(vec2(icon.x, (icon.y + 0.25) * 0.72)));
	float pattern = stripe * mix(1.0, mix(0.24, 1.0, around_warning), warning_visibility);

	ALBEDO = mix(stripe_color.rgb, warning_color.rgb, max(warning, halo * 0.65));
	ALPHA = clamp(0.065 + pattern * 0.36 + rim * 0.52 + halo * 0.16 + warning * 0.78, 0.0, 1.0);
}
