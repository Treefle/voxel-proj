// Wood trunk shader - static, no wind animation
shader_type spatial;
render_mode cull_back, unshaded;

uniform sampler2D wood_texture : hint_default_white;

// Procedural branch pattern controls
uniform float branch_density : hint_range(0.0, 6.0) = 3.0;
uniform float branch_width : hint_range(0.005, 0.2) = 0.08;
uniform float branch_strength : hint_range(0.0, 1.0) = 0.55;
uniform float branch_angle : hint_range(0.0, 1.2) = 0.55; // Radians per UV.y unit

void vertex() {
	// No wind animation for trunks - they stay solid
}

void fragment() {
	// Wood color - natural brown tones
	vec3 base_wood = vec3(0.55, 0.35, 0.2);
	
	// Sample wood texture if available
	vec4 wood_sample = texture(wood_texture, UV * 2.0);  // Scale texture 2x
	
	// Blend wood color with texture
	vec3 final_color = base_wood * (wood_sample.rgb * 0.8 + 0.2);
	
	// Add subtle shading variation
	float uv_pattern = sin(UV.y * 20.0) * 0.05 + 0.95;
	final_color *= uv_pattern;

	// Procedural branch streaks oriented along the trunk
	float trunk_axis = UV.y;
	float wrap = UV.x * 6.28318; // full wrap around trunk

	// Alternate branch direction per segment to maintain cohesive orientation
	float segment_id = floor(trunk_axis * branch_density);
	float dir = (mod(segment_id, 2.0) < 1.0) ? 1.0 : -1.0;

	// Create angled branch coordinate (diagonal streaks around the trunk)
	float branch_coord = wrap + dir * trunk_axis * (branch_angle * 6.28318);
	float branch_wave = abs(sin(branch_coord * branch_density));

	// Narrow branch lines with soft edges
	float branch_mask = smoothstep(1.0 - branch_width, 1.0, 1.0 - branch_wave);
	branch_mask *= smoothstep(0.0, 0.35, fract(trunk_axis * branch_density));

	// Apply branch tinting (slightly darker, more defined streaks)
	vec3 branch_tint = vec3(0.78, 0.72, 0.68);
	final_color = mix(final_color, final_color * branch_tint, branch_mask * branch_strength);
	
	// Ensure minimum brightness (prevent black)
	final_color = max(final_color, vec3(0.30, 0.20, 0.10));
	
	ALBEDO = final_color;
}
