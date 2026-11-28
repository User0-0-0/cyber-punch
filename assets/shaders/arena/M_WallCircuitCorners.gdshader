shader_type spatial;
render_mode unshaded;

// Match M_Grid: world-space cell size, offset, floor level and base color.
group_uniforms Alignment;
uniform float cell_size : hint_range(0.1, 10.0, 0.1) = 1.0;
uniform vec2 grid_offset = vec2(0.0);
uniform vec2 room_offset = vec2(0.0);
uniform float floor_y = 0.0;
uniform float wall_height : hint_range(1.0, 128.0, 0.1) = 48.0;
uniform float wall_start = -20.0;
uniform float wall_span : hint_range(1.0, 100.0, 1.0) = 40.0;
uniform int top_clearance_cells : hint_range(1, 32) = 8;

group_uniforms Rectangles;
uniform int min_width_cells : hint_range(1, 32) = 2;
uniform int max_width_cells : hint_range(1, 32) = 5;
uniform int min_height_cells : hint_range(1, 96) = 16;
uniform int max_height_cells : hint_range(1, 96) = 40;
uniform float pattern_seed : hint_range(0.0, 100.0, 1.0) = 7.0;
uniform float border_width : hint_range(0.005, 0.1, 0.001) = 0.025;

group_uniforms Circuit;
uniform float trace_width : hint_range(0.005, 0.1, 0.001) = 0.018;
uniform float bend_size : hint_range(0.0, 0.45, 0.01) = 0.35;
uniform float terminal_radius : hint_range(0.01, 0.15, 0.005) = 0.045;
uniform float halo_radius : hint_range(0.01, 0.3, 0.01) = 0.08;
uniform float halo_strength : hint_range(0.0, 2.0, 0.05) = 0.22;

group_uniforms Color;
uniform vec4 base_color : source_color = vec4(0.012, 0.02, 0.035, 1.0);
uniform vec4 neon_color : source_color = vec4(0.0, 0.65, 1.0, 1.0);
uniform vec4 terminal_color : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform float neon_energy : hint_range(0.0, 8.0, 0.1) = 1.6;
uniform float terminal_energy : hint_range(0.0, 12.0, 0.1) = 3.0;

group_uniforms Pulses;
uniform float pulse_speed : hint_range(0.1, 8.0, 0.1) = 1.4;
uniform float pulse_spacing : hint_range(1.0, 12.0, 0.1) = 4.0;
uniform float pulse_length : hint_range(0.05, 2.0, 0.05) = 0.6;
uniform float pulse_energy : hint_range(0.0, 12.0, 0.1) = 5.0;
uniform float trace_idle_energy : hint_range(0.0, 2.0, 0.05) = 0.55;

group_uniforms Flicker;
uniform bool flicker_enabled = true;
uniform float flicker_speed : hint_range(0.0, 5.0, 0.05) = 0.8;
uniform float flicker_strength : hint_range(0.0, 1.0, 0.01) = 0.45;


group_uniforms VoidDepth;
uniform int depth_layers : hint_range(1, 5) = 4;
uniform float layer_spacing : hint_range(0.2, 5.0, 0.1) = 2.0;
uniform float depth_strength : hint_range(0.0, 1.0, 0.05) = 0.28;
uniform float depth_falloff : hint_range(0.1, 2.0, 0.05) = 0.6;
uniform float void_background : hint_range(0.0, 0.2, 0.005) = 0.015;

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

// Distance to a segment plus the distance travelled along the complete trace.
vec2 path_sample(vec2 p, vec2 a, vec2 b, float travelled) {
	vec2 ab = b - a;
	float segment_length = length(ab);
	float along = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.00001), 0.0, 1.0);
	return vec2(length(p - a - ab * along), travelled + along * segment_length);
}

// Positive time advances each pulse from its floor contact toward its terminal.
float light_pulse(float travelled_meters, float lane_id) {
	float spacing = max(pulse_spacing, 0.1);
	float speed = pulse_speed * mix(0.75, 1.3, hash(lane_id + 93.0));
	float phase = hash(lane_id + 61.0) * spacing;
	float delta = mod(travelled_meters - TIME * speed - phase + spacing * 0.5, spacing) - spacing * 0.5;
	float extent = max(pulse_length * (delta < 0.0 ? 1.0 : 0.35), 0.01);
	return exp(-4.0 * delta * delta / (extent * extent));
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 circuit_layer(vec2 plane_position, bool along_x, float wall_plane, float layer_start, float layer_span) {
	float u = plane_position.x + (along_x ? grid_offset.x : grid_offset.y);
	float offset_u = along_x ? grid_offset.x : grid_offset.y;
	float cell = max(cell_size, 0.001);
	// Endpoints lie exactly on the room corners. Interior edges stay on the cell grid.
	float start = layer_start + offset_u;
	float end = layer_start + layer_span + offset_u;
	vec2 p = vec2(u - start, plane_position.y - floor_y) / cell;
	float span_cells = max((end - start) / cell, 0.0);
	float available_height = floor(wall_height / cell - float(top_clearance_cells));
	float aa = max(length(fwidth(p)) * 0.65, 0.0001);
	float border_distance = 10000.0;
	float trace_distance = 10000.0;
	float trace_ink = 0.0;
	float terminal_ink = 0.0;
	float pulse_ink = 0.0;
	float pulse_glow = 0.0;
	float terminal_light = 0.0;
	float panel_phase = 0.0;
	float cursor = 0.0;
	float wall_seed = pattern_seed + round(wall_plane * 3.0) + (along_x ? 19.0 : 73.0);

	for (int panel = 0; panel < 64; panel++) {
		if (cursor >= span_cells) { break; }
		float id = float(panel) * 13.7 + wall_seed;
		float width_min = float(min(min_width_cells, max_width_cells));
		float width_max = float(max(min_width_cells, max_width_cells));
		float remaining = span_cells - cursor;
		float width = min(floor(mix(width_min, width_max + 0.999, hash(id))), remaining);
		// Absorb a short remainder so the final rectangle closes at the corner.
		if (remaining - width < width_min) { width = remaining; }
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

			// Every trace has its own height, bend direction, bend levels and pulse phase.
			for (int lane = 1; lane < 32; lane++) {
				float x = float(lane);
				if (x >= width) { break; }
				float lane_id = id + x * 17.1;
				float stop_y = mix(height * 0.45, height - 0.22, hash(lane_id + 3.0));
				float first_y = stop_y * mix(0.16, 0.4, hash(lane_id + 11.0));
				float second_y = stop_y * mix(0.62, 0.78, hash(lane_id + 19.0));
				float shift_a = (hash(lane_id + 27.0) * 2.0 - 1.0) * bend_size;
				float shift_b = (hash(lane_id + 37.0) * 2.0 - 1.0) * bend_size;
				if (hash(lane_id + 47.0) < 0.45) { shift_b = shift_a; }
				float x_a = x + shift_a;
				float x_b = x + shift_b;
				vec2 a = vec2(x, 0.0);
				vec2 b = vec2(x, first_y);
				vec2 c = vec2(x_a, first_y + abs(shift_a));
				vec2 d = vec2(x_a, max(second_y, c.y + 0.03));
				vec2 e = vec2(x_b, d.y + abs(shift_b - shift_a));
				vec2 f = vec2(x_b, max(stop_y, e.y + 0.08));
				// Clip the path before the top border even in one-cell-high rectangles.
				float path_scale = min(1.0, (height - 0.18) / max(f.y, 0.01));
				b.y *= path_scale; c.y *= path_scale;
				d.y *= path_scale; e.y *= path_scale; f.y *= path_scale;

				float travelled = 0.0;
				vec2 nearest_sample = path_sample(q, a, b, travelled);
				travelled += length(b - a);
				vec2 sample_value = path_sample(q, b, c, travelled);
				if (sample_value.x < nearest_sample.x) { nearest_sample = sample_value; }
				travelled += length(c - b);
				sample_value = path_sample(q, c, d, travelled);
				if (sample_value.x < nearest_sample.x) { nearest_sample = sample_value; }
				travelled += length(d - c);
				sample_value = path_sample(q, d, e, travelled);
				if (sample_value.x < nearest_sample.x) { nearest_sample = sample_value; }
				travelled += length(e - d);
				sample_value = path_sample(q, e, f, travelled);
				if (sample_value.x < nearest_sample.x) { nearest_sample = sample_value; }
				travelled += length(f - e);

				float line_mask = stroke(nearest_sample.x, trace_width / cell, aa);
				float moving_light = light_pulse(nearest_sample.y * cell, lane_id);
				trace_distance = min(trace_distance, nearest_sample.x);
				trace_ink = max(trace_ink, line_mask);
				pulse_ink = max(pulse_ink, line_mask * moving_light);
				float halo = exp(-3.0 * pow(nearest_sample.x / max(halo_radius / cell, 0.001), 2.0));
				pulse_glow = max(pulse_glow, halo * moving_light);

				float top_ring = stroke(abs(length(q - f) - terminal_radius / cell), trace_width / cell, aa);
				float contact = stroke(length(q - a), trace_width / cell, aa);
				terminal_ink = max(terminal_ink, max(top_ring, contact));
				terminal_light = max(terminal_light, max(
					top_ring * light_pulse(travelled * cell, lane_id),
					contact * light_pulse(0.0, lane_id)));
			}
		}
		cursor += width;
	}

	float height_mask = step(0.0, p.y) * step(p.y, available_height + 0.1);
	float mask = height_mask;
	float borders = stroke(border_distance, border_width / cell, aa) * mask;
	float traces = trace_ink * mask;
	float terminals = terminal_ink * mask;
	float t = TIME * flicker_speed * 6.2831853;
	float pulse = 0.5 + 0.3 * sin(t + panel_phase)
		+ 0.15 * sin(t * 2.17 + 1.3 + panel_phase)
		+ 0.05 * sin(t * 4.31 + 2.8);
	// Only rectangle frames flicker. Trace geometry and idle brightness remain fixed.
	float frame_brightness = flicker_enabled ? mix(1.0, pulse, flicker_strength) : 1.0;
	float frame_halo = exp(-3.0 * pow(border_distance / max(halo_radius / cell, 0.001), 2.0)) * halo_strength * mask;
	return neon_color.rgb * borders * frame_brightness * 0.35
		+ neon_color.rgb * traces * 0.12
		+ terminal_color.rgb * terminals * 0.1
		+ neon_color.rgb * (borders * neon_energy + frame_halo) * frame_brightness
		+ neon_color.rgb * traces * trace_idle_energy
		+ terminal_color.rgb * terminals * trace_idle_energy
		+ terminal_color.rgb * (pulse_ink + terminal_light) * mask * pulse_energy
		+ neon_color.rgb * pulse_glow * mask * halo_strength * pulse_energy;
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec3 n = abs(normal);
	bool along_x = n.z > n.x;
	vec3 ray = normalize(world_position - CAMERA_POSITION_WORLD);
	vec3 room_position = world_position - vec3(room_offset.x, 0.0, room_offset.y);
	vec2 plane_position = vec2(along_x ? room_position.x : room_position.z, room_position.y);
	float wall_plane = along_x ? room_position.z : room_position.x;
	float center = wall_start + wall_span * 0.5;
	vec2 relative_position = room_position.xz - vec2(center);
	vec3 radiance = vec3(0.0);
	for (int layer = 0; layer < 5; layer++) {
		if (layer >= depth_layers) { break; }
		float level = float(layer);
		vec2 coordinates = plane_position;
		bool layer_along_x = along_x;
		float layer_plane = wall_plane;
		float depth = level * layer_spacing;
		float layer_start = wall_start - depth;
		float layer_span = wall_span + 2.0 * depth;
		if (layer > 0) {
			// Each depth layer is a complete expanded room shell, not four clipped planes.
			// At corners the view ray can hit the neighbouring wall of that shell.
			float shell_half_size = wall_span * 0.5 + depth;
			float tx = abs(ray.x) > 0.00001
				? max((shell_half_size - sign(ray.x) * relative_position.x) / abs(ray.x), 0.0)
				: 100000.0;
			float tz = abs(ray.z) > 0.00001
				? max((shell_half_size - sign(ray.z) * relative_position.y) / abs(ray.z), 0.0)
				: 100000.0;
			vec3 hit = room_position + ray * min(tx, tz);
			layer_along_x = tz <= tx;
			coordinates = vec2(layer_along_x ? hit.x : hit.z, hit.y);
			layer_plane = layer_along_x
				? center + sign(ray.z) * shell_half_size
				: center + sign(ray.x) * shell_half_size;
		}
		float weight = layer == 0 ? 1.0 : depth_strength * exp(-(level - 1.0) * depth_falloff);
		radiance += circuit_layer(coordinates, layer_along_x, layer_plane, layer_start, layer_span) * weight;
	}
	float top_fade = 1.0 - smoothstep(wall_height - 1.5, wall_height, world_position.y - floor_y);
	float vertical_face = 1.0 - step(0.5, n.y);
	// Preserve the closing vertical borders at both ends of every wall.
	ALBEDO = base_color.rgb * void_background + radiance * top_fade * vertical_face;
	EMISSION = vec3(0.0);
}
