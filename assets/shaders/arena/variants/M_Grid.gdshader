shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Sizes are measured in world units (meters).
group_uniforms Grid;
uniform float cell_size : hint_range(0.1, 10.0, 0.1) = 1.0;
uniform float line_width : hint_range(0.001, 0.2, 0.001) = 0.025;
uniform vec4 base_color : source_color = vec4(0.012, 0.02, 0.035, 1.0);
uniform vec4 line_color : source_color = vec4(0.0, 0.65, 1.0, 1.0);
uniform float line_energy : hint_range(0.0, 8.0, 0.1) = 0.8;

group_uniforms Intersections;
uniform vec4 point_color : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform float point_radius : hint_range(0.001, 0.3, 0.001) = 0.055;
uniform float point_energy : hint_range(0.0, 16.0, 0.1) = 3.0;
uniform float glow_radius : hint_range(0.001, 0.5, 0.001) = 0.18;
uniform float glow_strength : hint_range(0.0, 4.0, 0.05) = 0.4;

uniform vec2 grid_offset = vec2(0.0);
group_uniforms Flicker;
uniform bool flicker_enabled = true;
uniform float flicker_speed : hint_range(0.0, 5.0, 0.05) = 0.8;
uniform float flicker_strength : hint_range(0.0, 1.0, 0.01) = 0.45;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Project onto the face plane: square cells on floors, ceilings and walls.
	vec3 n = abs(normalize(world_normal));
	vec2 plane_position = world_position.xz;
	if (n.x > n.y && n.x > n.z) {
		plane_position = world_position.zy;
	} else if (n.z > n.y) {
		plane_position = world_position.xy;
	}

	float cell = max(cell_size, 0.001);
	vec2 coordinates = plane_position + grid_offset;
	vec2 distance_to_line = abs(fract(coordinates / cell + 0.5) - 0.5) * cell;
	vec2 aa = max(fwidth(coordinates), vec2(0.0001));
	float half_width = min(line_width * 0.5, cell * 0.49);
	vec2 lines = 1.0 - smoothstep(vec2(half_width) - aa, vec2(half_width) + aa, distance_to_line);
	float grid = max(lines.x, lines.y);

	float distance_to_point = length(distance_to_line);
	float point_aa = max(length(aa), 0.0001);
	float radius = min(point_radius, cell * 0.45);
	float point = 1.0 - smoothstep(radius - point_aa, radius + point_aa, distance_to_point);
	float halo_radius = max(min(glow_radius, cell * 0.49), 0.001);
	float halo = exp(-4.0 * distance_to_point * distance_to_point / (halo_radius * halo_radius));

	float t = TIME * flicker_speed * 6.2831853;
	float pulse = 0.5 + 0.3 * sin(t) + 0.15 * sin(t * 2.17 + 1.3) + 0.05 * sin(t * 4.31 + 2.8);
	float brightness = flicker_enabled ? mix(1.0, pulse, flicker_strength) : 1.0;
	ALBEDO = mix(base_color.rgb, line_color.rgb * brightness, grid);
	ALBEDO = mix(ALBEDO, point_color.rgb * brightness, point);
	ROUGHNESS = 0.85;
	METALLIC = 0.15;
	EMISSION = (line_color.rgb * grid * line_energy
		+ point_color.rgb * (point * point_energy + halo * glow_strength)) * brightness;
}
