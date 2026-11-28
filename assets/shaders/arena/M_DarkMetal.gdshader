shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

group_uniforms Metal;
uniform vec4 metal_color : source_color = vec4(0.36, 0.39, 0.44, 1.0);
uniform float metallic : hint_range(0.0, 1.0, 0.01) = 0.8;
uniform float roughness : hint_range(0.05, 1.0, 0.01) = 0.42;
uniform float grain_strength : hint_range(0.0, 0.2, 0.005) = 0.04;
uniform float grain_scale : hint_range(10.0, 300.0, 1.0) = 120.0;
// Keeps the metal readable in the arena's dark surroundings.
uniform float ambient_visibility : hint_range(0.0, 1.0, 0.01) = 0.45;

varying vec3 world_position;
varying vec3 world_normal;

float hash3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float grain(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(cell), hash3(cell + vec3(1.0, 0.0, 0.0)), f.x),
		mix(hash3(cell + vec3(0.0, 1.0, 0.0)), hash3(cell + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(cell + vec3(0.0, 0.0, 1.0)), hash3(cell + vec3(1.0, 0.0, 1.0)), f.x),
		mix(hash3(cell + vec3(0.0, 1.0, 1.0)), hash3(cell + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Stretched, low-contrast grain suggests brushed steel without visible stripes.
	vec3 p = world_position * grain_scale * vec3(0.15, 1.0, 1.0);
	float resolved = 1.0 - smoothstep(0.4, 1.5, length(fwidth(p)));
	float variation = (grain(p) - 0.5) * grain_strength * resolved;
	ALBEDO = metal_color.rgb * (1.0 + variation);
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness + variation, 0.05, 1.0);
	SPECULAR = 0.5;
	float ambient_shape = 0.65 + 0.35 * max(dot(normalize(world_normal), normalize(vec3(-0.4, 0.8, 0.3))), 0.0);
	EMISSION = ALBEDO * ambient_visibility * ambient_shape;
}
