// Wood trunk shader - static, no wind animation
shader_type spatial;
render_mode cull_back, unshaded;

uniform sampler2D wood_texture : hint_default_white;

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
	
	// Ensure minimum brightness (prevent black)
	final_color = max(final_color, vec3(0.30, 0.20, 0.10));
	
	ALBEDO = final_color;
}
