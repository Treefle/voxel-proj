// Tree leaves shader with wind animation
// Similar to grass but for larger leaf clusters
shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix;

uniform sampler2D albedo_texture : hint_default_white;
uniform sampler2D leaf_texture : hint_default_white; // Texture for dense leaf pattern

// Alpha scissor threshold for leaf cutout
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.2;

// Wind animation parameters
uniform float wind_strength : hint_range(0.0, 2.0) = 0.4;
uniform float wind_speed : hint_range(0.0, 5.0) = 0.3;
uniform float wind_frequency : hint_range(0.0, 2.0) = 0.2;

// Color randomization parameters
uniform float color_variation : hint_range(0.0, 1.0) = 0.5;
uniform vec3 base_color = vec3(0.35, 0.55, 0.28);

void vertex() {
	// Get world position for wind calculation
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Create wind waves using sine waves at different frequencies
	float wind_wave1 = sin(world_pos.x * wind_frequency + TIME * wind_speed) * 0.5 + 0.5;
	float wind_wave2 = sin(world_pos.z * wind_frequency * 0.7 + TIME * wind_speed * 0.8) * 0.5 + 0.5;
	float combined_wind = (wind_wave1 + wind_wave2) * 0.5;
	
	// Apply wind displacement - affects entire tree crown
	vec3 wind_direction = normalize(vec3(sin(wind_wave1 * 3.14159), 0.0, cos(wind_wave2 * 3.14159)));
	vec3 wind_displacement = wind_direction * wind_strength * combined_wind;
	
	// Apply wind displacement to vertex
	VERTEX += wind_displacement;
}

void fragment() {
	// Sample the leaf texture for dense leaf pattern
	vec4 leaf_sample = texture(leaf_texture, UV);
	float leaf_density = leaf_sample.r; // Use red channel for density
	
	// Create alpha based on texture density and alpha channel
	float alpha = max(leaf_sample.a, leaf_density);
	
	// Procedural color variation based on world position
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Create natural color variation using sine waves with enhanced randomization
	float color_noise_x = sin(world_pos.x * 0.15 + world_pos.z * 0.1) * 0.5 + 0.5;
	float color_noise_z = sin(world_pos.z * 0.12 + world_pos.x * 0.08) * 0.5 + 0.5;
	float color_noise_y = sin(world_pos.y * 0.2) * 0.5 + 0.5;
	
	// Additional randomization using UV coordinates
	float uv_noise = sin(UV.x * 10.0 + UV.y * 8.0) * 0.5 + 0.5;
	
	// Apply color shift for natural variation with increased range
	vec3 color_shift = vec3(
		mix(1.0 - color_variation, 1.0 + color_variation, color_noise_x * uv_noise),
		mix(1.0 - color_variation * 0.5, 1.0 + color_variation * 0.5, color_noise_z),
		mix(1.0 - color_variation * 0.8, 1.0 + color_variation * 0.8, color_noise_y * (1.0 - uv_noise))
	);
	
	vec3 final_color = base_color * color_shift;

	// Additional hue tint variation for more visual diversity
	float hue_noise = sin(world_pos.x * 0.05 + world_pos.z * 0.07 + world_pos.y * 0.09) * 0.5 + 0.5;
	vec3 hue_tint = mix(vec3(0.88, 0.98, 0.84), vec3(1.12, 1.02, 0.90), hue_noise);
	final_color *= hue_tint;
	
	// Add overall brightness variation based on position for depth
	float brightness_var = sin(world_pos.x * 0.1) * cos(world_pos.z * 0.1) * 0.08;
	final_color *= (0.98 + brightness_var);  // Minimum 0.90 brightness
	
	// Ensure colors stay bright and green (prevent black)
	final_color = max(final_color, vec3(0.25, 0.40, 0.15));
	
	if (alpha < alpha_scissor_threshold) {
		discard;
	}

	ALBEDO = final_color;
	ALPHA = alpha;
	
	// Darken back faces slightly for depth
	if (!FRONT_FACING) {
		ALBEDO *= 0.92;
	}
}
