// Animated grass shader with wind simulation
// Two-sided material for grass/vegetation with alpha transparency
shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix;  // Two-sided, unshaded, with alpha blending

uniform sampler2D albedo_texture1 : hint_default_white;
uniform sampler2D albedo_texture2 : hint_default_white;
uniform sampler2D albedo_texture3 : hint_default_white;

// Alpha scissor threshold for blade cutoff
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.5;

// Wind animation parameters
uniform float wind_strength : hint_range(0.0, 2.0) = 0.3;
uniform float wind_speed : hint_range(0.0, 5.0) = 0.3;
uniform float wind_frequency : hint_range(0.0, 2.0) = 0.2;
uniform float wind_time_scale : hint_range(0.0, 1.0) = 0.45;

// Grass variant selector
uniform float grass_variant : hint_range(0.0, 2.9) = 0.0;

// Color tints
uniform vec3 grass_color = vec3(0.4, 0.8, 0.3);
uniform vec3 flower_color = vec3(1.0, 0.3, 0.5);
uniform vec3 berry_color = vec3(0.8, 0.2, 0.2);

// Procedural color modularity controls
uniform float color_variation_strength : hint_range(0.0, 1.0) = 0.35;
uniform float patch_scale : hint_range(0.01, 5.0) = 0.25;
uniform float patch_contrast : hint_range(0.0, 2.0) = 1.0;
uniform float hue_variation_strength : hint_range(0.0, 1.0) = 0.08;
uniform float dryness_variation_strength : hint_range(0.0, 1.0) = 0.12;

varying vec4 v_instance_custom;

float _hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float _value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = _hash(i);
	float b = _hash(i + vec2(1.0, 0.0));
	float c = _hash(i + vec2(0.0, 1.0));
	float d = _hash(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

void vertex() {
	// MultiMesh per-instance custom data (available in vertex stage)
	v_instance_custom = INSTANCE_CUSTOM;

	// Get world position for wind calculation
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Create wind waves using sine waves at different frequencies
	float time_scaled = TIME * wind_speed * wind_time_scale;
	float wind_wave1 = sin(world_pos.x * wind_frequency + time_scaled) * 0.5 + 0.5;
	float wind_wave2 = sin(world_pos.z * wind_frequency * 0.7 + time_scaled * 0.8) * 0.5 + 0.5;
	float combined_wind = (wind_wave1 + wind_wave2) * 0.5;
	
	// Apply wind only to upper vertices (normalize Y within [0,1])
	float height_factor = max(0.0, UV.y);  // Higher UV.y = top of grass
	
	// Wind displacement - simulates grass bending in wind
	vec3 wind_direction = normalize(vec3(sin(wind_wave1 * 3.14159), 0.0, cos(wind_wave2 * 3.14159)));
	vec3 wind_displacement = wind_direction * wind_strength * combined_wind * height_factor;
	
	// Apply wind displacement to vertex
	VERTEX += wind_displacement;
}

void fragment() {
	// Instance custom data (rgb = color multiplier, a = variation strength)
	vec4 inst = v_instance_custom;
	vec3 inst_color = max(inst.rgb, vec3(0.05));
	float inst_variation = mix(0.7, 1.3, inst.a);

	// Select texture and color based on variant
	vec4 albedo = vec4(1.0);
	
	if (grass_variant < 1.0) {
		// Normal grass
		albedo = texture(albedo_texture1, UV);
	} else if (grass_variant < 2.0) {
		// Tall grass
		albedo = texture(albedo_texture2, UV);
	} else {
		// Flowers/berries
		albedo = texture(albedo_texture3, UV);
	}

	// Apply base tint for grass variants
	if (grass_variant < 2.0) {
		albedo.rgb *= grass_color * inst_color;
	} else {
		// Flowers/berries get a subtle per-instance tint
		albedo.rgb *= inst_color;
	}
	
	// Procedural color variation based on world position
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Modular procedural variation (patches + fine noise)
	vec2 patch_uv = world_pos.xz * patch_scale;
	float patch_noise = _value_noise(patch_uv);
	float fine_noise = _value_noise(patch_uv * 3.7 + vec2(13.1, 7.7));
	float combined_noise = mix(patch_noise, fine_noise, 0.4);
	combined_noise = clamp((combined_noise - 0.5) * max(0.0, patch_contrast) + 0.5, 0.0, 1.0);

	// Hue and brightness modulation
	float hue_shift = (combined_noise - 0.5) * 2.0 * hue_variation_strength;
	vec3 hue_mod = vec3(1.0 + hue_shift, 1.0 + hue_shift * 0.3, 1.0 - hue_shift);
	float brightness_var = (combined_noise - 0.5) * 0.2 * (color_variation_strength * inst_variation);
	
	// Dry vs lush tinting
	float climate_noise = _value_noise(patch_uv * 0.6 + vec2(5.2, 8.3));
	vec3 dry_tint = vec3(1.08, 1.02, 0.88);
	vec3 lush_tint = vec3(0.92, 1.07, 1.02);
	vec3 climate_tint = mix(lush_tint, dry_tint, climate_noise);
	
	// Apply the combined shifts
	albedo.rgb *= hue_mod;
	albedo.rgb *= mix(vec3(1.0), climate_tint, dryness_variation_strength * inst_variation);
	albedo.rgb *= (1.0 + brightness_var);
	
	// Ensure alpha is at least 0.1 to make texture visible (not pure black)
	if (albedo.a < 0.3) {
		albedo.a = 0.0;  // Full transparency below threshold
	}
	
	ALBEDO = albedo.rgb;
	ALPHA = albedo.a;
	
	// Darken back faces slightly for depth
	if (!FRONT_FACING) {
		ALBEDO *= 0.95;
	}
}

