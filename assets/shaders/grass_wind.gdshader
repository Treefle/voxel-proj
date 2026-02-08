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

// Grass variant selector
uniform float grass_variant : hint_range(0.0, 2.9) = 0.0;

// Color tints
uniform vec3 grass_color = vec3(0.4, 0.8, 0.3);
uniform vec3 flower_color = vec3(1.0, 0.3, 0.5);
uniform vec3 berry_color = vec3(0.8, 0.2, 0.2);

void vertex() {
	// Get world position for wind calculation
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Create wind waves using sine waves at different frequencies
	float wind_wave1 = sin(world_pos.x * wind_frequency + TIME * wind_speed) * 0.5 + 0.5;
	float wind_wave2 = sin(world_pos.z * wind_frequency * 0.7 + TIME * wind_speed * 0.8) * 0.5 + 0.5;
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
	
	// Procedural color variation based on world position
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Create natural color variation using sine waves
	float color_noise_x = sin(world_pos.x * 0.15 + world_pos.z * 0.1) * 0.5 + 0.5;
	float color_noise_z = sin(world_pos.z * 0.12 + world_pos.x * 0.08) * 0.5 + 0.5;
	float color_noise_y = sin(world_pos.y * 0.2) * 0.5 + 0.5;
	
	// Blend noise patterns for more natural variation
	float color_variation = mix(color_noise_x, color_noise_z, color_noise_y) * 0.15;
	
	// Apply subtle color shift: slightly more yellow-green or slightly more blue-green
	vec3 color_shift = vec3(
		mix(0.95, 1.05, color_noise_x),
		mix(0.98, 1.02, color_noise_z),
		mix(0.92, 1.08, color_noise_y)
	);
	
	// Apply the color shifts
	albedo.rgb *= color_shift;
	
	// Add overall brightness variation based on position for depth
	float brightness_var = sin(world_pos.x * 0.1) * cos(world_pos.z * 0.1) * 0.08;
	albedo.rgb *= (0.95 + brightness_var);
	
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

