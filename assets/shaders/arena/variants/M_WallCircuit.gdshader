shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Match M_Grid: world-space cell size, offset, floor level and base color.
group_uniforms Alignment;
uniform float cell_size : hint_range(0.1, 10.0, 0.1) = 1.0;
uniform vec2 grid_offset = vec2(0.0);
uniform float floor_y = 0.0;
uniform float wall_height : hint_range(1.0, 30.0, 0.1) = 6.0;
uniform float wall_start = -10.0;
uniform float wall_span : hint_range(1.0, 100.0, 1.0) = 20.0;
uniform int top_clearance_cells : hint_range(1, 10) = 1;

group_uniforms Rectangles;
uniform int min_width_cells : hint_range(1, 32) = 2;
uniform int max_width_cells : hint_range(1, 32) = 5;
uniform int min_height_cells : hint_range(1, 20) = 2;
uniform int max_height_cells : hint_range(1, 20) = 5;
uniform int gap_cells : hint_range(0, 5) = 1;
uniform float pattern_seed : hint_range(0.0, 100.0, 1.0) = 7.0;
uniform float border_width : hint_range(0.005, 0.1, 0.001) = 0.025;

group_uniforms Circuit;
uniform float trace_width : hint_range(0.005, 0.1, 0.001) = 0.018;
uniform float bend_size : hint_range(0.0, 0.35, 0.01) = 0.2;
uniform float terminal_radius : hint_range(0.01, 0.15, 0.005) = 0.045;
uniform float halo_radius : hint_range(0.01, 0.3, 0.01) = 0.08;
uniform float halo_strength : hint_range(0.0, 2.0, 0.05) = 0.22;

group_uniforms Color;
uniform vec4 base_color : source_color = vec4(0.012, 0.02, 0.035, 1.0);
uniform vec4 neon_color : source_color = vec4(0.0, 0.65, 1.0, 1.0);
uniform vec4 terminal_color : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform float neon_energy : hint_range(0.0, 8.0, 0.1) = 1.6;
uniform float terminal_energy : hint_range(0.0, 12.0, 0.1) = 3.0;

group_uniforms Flicker;
uniform bool flicker_enabled = true;
uniform float flicker_speed : hint_range(0.0, 5.0, 0.05) = 0.8;
uniform float flicker_strength : hint_range(0.0, 1.0, 0.01) = 0.45;

varying vec3 world_position;
varying vec3 world_normal;

float hash(float value) {
	return fract(sin(value * 127.1 + 311.7) * 43758.5453);
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float along = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.00001), 0.0, 1.0);
	return length(p - a - ab * along);
}

float stroke(float distance_value, float width, float aa) {
	return 1.0 - smoothstep(width * 0.5 - aa, width * 0.5 + aa, distance_value);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = abs(normalize(world_normal));
	bool along_x = n.z > n.x;
	float u = along_x ? world_position.x + grid_offset.x : world_position.z + grid_offset.y;
	float wall_plane = along_x ? world_position.z : world_position.x;
	float offset_u = along_x ? grid_offset.x : grid_offset.y;
	float cell = max(cell_size, 0.001);
	// Snap panel edges and every trace stem to floor grid intersections.
	float start = ceil((wall_start + offset_u) / cell) * cell;
	float end = floor((wall_start + wall_span + offset_u) / cell) * cell;
	vec2 p = vec2(u - start, world_position.y - floor_y) / cell;
	float span_cells = max((end - start) / cell, 0.0);
	float available_height = floor(wall_height / cell - float(top_clearance_cells));
	float aa = max(length(fwidth(p)) * 0.65, 0.0001);
	float border_distance = 10000.0;
	float trace_distance = 10000.0;
	float terminal_distance = 10000.0;
	float panel_phase = 0.0;
	float cursor = 0.0;
	float wall_seed = pattern_seed + floor(wall_plane * 3.0) + (along_x ? 19.0 : 73.0);

	for (int panel = 0; panel < 64; panel++) {
		if (cursor >= span_cells) { break; }
		float id = float(panel) * 13.7 + wall_seed;
		float width_min = float(min(min_width_cells, max_width_cells));
		float width_max = float(max(min_width_cells, max_width_cells));
		float width = min(floor(mix(width_min, width_max + 0.999, hash(id))), span_cells - cursor);
		float height_max = min(float(max(min_height_cells, max_height_cells)), available_height);
		float height_min = min(float(min(min_height_cells, max_height_cells)), height_max);
		float height = floor(mix(height_min, height_max + 0.999, hash(id + 31.0)));
		if (p.x >= cursor - 0.2 && p.x <= cursor + width + 0.2 && height >= 1.0) {
			vec2 q = p - vec2(cursor, 0.0);
			panel_phase = hash(id + 9.0) * 6.2831853;
			// Open space above each outlined rectangle; its bottom rests on y = floor_y.
			border_distance = min(border_distance, segment_distance(q, vec2(0.0), vec2(0.0, height)));
			border_distance = min(border_distance, segment_distance(q, vec2(width, 0.0), vec2(width, height)));
			border_distance = min(border_distance, segment_distance(q, vec2(0.0, height), vec2(width, height)));
			border_distance = min(border_distance, segment_distance(q, vec2(0.0), vec2(width, 0.0)));

			// Parallel stems at integer cells, with at most one short 45-degree jog each.
			for (int lane = 1; lane < 32; lane++) {
				float x = float(lane);
				if (x >= width) { break; }
				float lane_id = id + x * 17.1;
				float stop_y = max(0.6, height - mix(0.28, 0.75, hash(lane_id)));
				float jog_y = min(stop_y * 0.48, 0.6 + hash(id + 23.0) * 0.7);
				float shift = bend_size * (hash(id + 4.0) > 0.5 ? 1.0 : -1.0);
				vec2 a = vec2(x, 0.0);
				vec2 b = vec2(x, jog_y);
				vec2 c = vec2(x + shift, jog_y + abs(shift));
				vec2 d = vec2(x + shift, stop_y);
				trace_distance = min(trace_distance, segment_distance(q, a, b));
				trace_distance = min(trace_distance, segment_distance(q, b, c));
				trace_distance = min(trace_distance, segment_distance(q, c, d));
				terminal_distance = min(terminal_distance, abs(length(q - d) - terminal_radius / cell));
				terminal_distance = min(terminal_distance, length(q - a));
			}
		}
		cursor += width + float(gap_cells);
	}

	float side_mask = 1.0 - step(0.5, n.y);
	float height_mask = step(0.0, p.y) * step(p.y, available_height + 0.1);
	float mask = side_mask * height_mask;
	float borders = stroke(border_distance, border_width / cell, aa) * mask;
	float traces = stroke(trace_distance, trace_width / cell, aa) * mask;
	float terminals = stroke(terminal_distance, trace_width / cell, aa) * mask;
	float ink = max(borders, traces);
	float nearest = min(border_distance, trace_distance);
	float halo = exp(-3.0 * pow(nearest / max(halo_radius / cell, 0.001), 2.0)) * halo_strength * mask;
	float t = TIME * flicker_speed * 6.2831853;
	float pulse = 0.5 + 0.3 * sin(t + panel_phase)
		+ 0.15 * sin(t * 2.17 + 1.3 + panel_phase)
		+ 0.05 * sin(t * 4.31 + 2.8);
	float brightness = flicker_enabled ? mix(1.0, pulse, flicker_strength) : 1.0;
	ALBEDO = mix(base_color.rgb, neon_color.rgb * brightness, ink);
	ALBEDO = mix(ALBEDO, terminal_color.rgb * brightness, terminals);
	ROUGHNESS = 0.85;
	METALLIC = 0.15;
	EMISSION = (neon_color.rgb * (ink * neon_energy + halo)
		+ terminal_color.rgb * terminals * terminal_energy) * brightness;
}
