shader_type spatial;
render_mode unshaded;

// Analytic intersections with nested boxes give real perspective and risers,
// without adding geometry to the ceiling.
group_uniforms Pyramid;
uniform vec2 pyramid_center = vec2(0.0);
uniform vec2 pyramid_half_size = vec2(10.0);
uniform int step_count : hint_range(2, 16) = 8;
uniform float pyramid_depth : hint_range(0.2, 8.0, 0.1) = 2.8;
uniform float surface_inset : hint_range(0.02, 1.0, 0.01) = 0.12;

group_uniforms Appearance;
uniform vec4 base_color : source_color = vec4(0.012, 0.02, 0.035, 1.0);
uniform vec4 terrace_color : source_color = vec4(0.045, 0.09, 0.14, 1.0);
uniform vec4 edge_color : source_color = vec4(0.0, 0.65, 1.0, 1.0);
uniform float edge_width : hint_range(0.005, 0.15, 0.005) = 0.035;
uniform float edge_energy : hint_range(0.0, 5.0, 0.05) = 0.65;
uniform float shadow_strength : hint_range(0.0, 1.0, 0.05) = 0.65;
uniform vec3 light_direction = vec3(-0.45, -0.6, -0.9);

varying vec3 world_position;
varying vec3 world_normal;

// Virtual axes: x/z of the room form the image plane; positive virtual z
// points away from the viewer into the ceiling.
vec4 intersect_tier(vec3 origin, vec3 direction, vec2 half_size, float front, float back) {
	vec3 safe_direction = direction;
	if (abs(safe_direction.x) < 0.00001) { safe_direction.x = 0.00001; }
	if (abs(safe_direction.y) < 0.00001) { safe_direction.y = 0.00001; }
	if (abs(safe_direction.z) < 0.00001) { safe_direction.z = 0.00001; }
	vec3 a = (vec3(-half_size, front) - origin) / safe_direction;
	vec3 b = (vec3(half_size, back) - origin) / safe_direction;
	vec3 near_t = min(a, b);
	vec3 far_t = max(a, b);
	float near_hit = max(max(near_t.x, near_t.y), near_t.z);
	float far_hit = min(min(far_t.x, far_t.y), far_t.z);
	if (far_hit < max(near_hit, 0.0)) { return vec4(100000.0, 0.0, 0.0, 0.0); }
	vec3 normal = vec3(0.0, 0.0, -sign(safe_direction.z));
	if (near_t.x > near_t.y && near_t.x > near_t.z) {
		normal = vec3(-sign(safe_direction.x), 0.0, 0.0);
	} else if (near_t.y > near_t.z) {
		normal = vec3(0.0, -sign(safe_direction.y), 0.0);
	}
	return vec4(max(near_hit, 0.0), normal);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 view_ray = normalize(world_position - CAMERA_POSITION_WORLD);
	vec3 origin = vec3(world_position.xz - pyramid_center, 0.0);
	vec3 direction = normalize(vec3(view_ray.x, view_ray.z, max(view_ray.y, 0.025)));
	float count = float(step_count);
	float step_depth = pyramid_depth / count;
	float back = surface_inset + pyramid_depth + step_depth;
	vec4 nearest_hit = vec4(100000.0, 0.0, 0.0, -1.0);
	float hit_tier = 0.0;
	vec2 half_size = max(pyramid_half_size, vec2(0.1));
	for (int tier = 0; tier < 16; tier++) {
		if (tier >= step_count) { break; }
		float level = float(tier);
		vec2 tier_size = half_size * (level + 1.0) / count;
		vec4 hit = intersect_tier(origin, direction, tier_size, surface_inset + level * step_depth, back);
		if (hit.x < nearest_hit.x) {
			nearest_hit = hit;
			hit_tier = level;
		}
	}

	vec3 color = base_color.rgb;
	vec3 emission = vec3(0.0);
	// Keep the box sides and upper exterior surface dark.
	if (world_normal.y < -0.5 && view_ray.y > 0.0 && nearest_hit.x < 99999.0) {
		vec3 hit_position = origin + direction * nearest_hit.x;
		vec3 normal = nearest_hit.yzw;
		vec2 tier_size = half_size * (hit_tier + 1.0) / count;
		float front = surface_inset + hit_tier * step_depth;
		vec3 light = normalize(light_direction);
		float shadow = 0.0;
		vec3 shadow_origin = hit_position + normal * 0.008;
		for (int tier = 0; tier < 16; tier++) {
			if (tier >= step_count) { break; }
			float level = float(tier);
			vec4 obstruction = intersect_tier(shadow_origin, light,
				half_size * (level + 1.0) / count,
				surface_inset + level * step_depth, back);
			if (obstruction.x < 99999.0) { shadow = 1.0; }
		}
		float diffuse = max(dot(normal, light), 0.0);
		float lighting = 0.24 + 0.76 * diffuse * (1.0 - shadow * shadow_strength);
		float tier_tint = mix(1.15, 0.65, hit_tier / max(count - 1.0, 1.0));
		color = terrace_color.rgb * lighting * tier_tint;

		// Crisp outlines on terrace rims and the upper edges of the risers.
		float edge_distance;
		if (normal.z < -0.5) {
			edge_distance = min(tier_size.x - abs(hit_position.x), tier_size.y - abs(hit_position.y));
		} else {
			float corner_distance = abs(normal.x) > 0.5
				? tier_size.y - abs(hit_position.y)
				: tier_size.x - abs(hit_position.x);
			edge_distance = min(abs(hit_position.z - front), corner_distance);
		}
		float aa = max(length(fwidth(hit_position)) * 0.4, 0.001);
		float edge = 1.0 - smoothstep(edge_width * 0.5 - aa, edge_width * 0.5 + aa, edge_distance);
		color = mix(color, edge_color.rgb * 0.45, edge);
		emission = edge_color.rgb * edge * edge_energy;
	}
	ALBEDO = color;
	EMISSION = emission;
}
