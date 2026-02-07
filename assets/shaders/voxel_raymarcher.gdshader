# Ray-marching shader for GPU-accelerated voxel rendering
# Provides real-time alternative to mesh-based rendering for large voxel volumes
# Uses texture-based voxel storage for maximum performance

shader_type spatial
render_mode cull_front, unshaded

uniform sampler3D voxel_texture: hint_3d_texture;
uniform int max_steps = 128;
uniform float step_size = 0.01;
uniform float voxel_scale = 0.0254;  // 1 inch in meters
uniform vec3 light_dir = normalize(vec3(1.0, 1.0, 1.0));

// Raymarching loop
vec3 raymarching(vec3 ray_origin, vec3 ray_dir, float max_distance) {
	vec3 current_pos = ray_origin;
	vec4 color = vec4(0.0);
	
	for(int i = 0; i < max_steps; i++) {
		// Sample voxel texture
		vec3 sample_pos = current_pos / voxel_scale;
		vec4 voxel_sample = texture(voxel_texture, sample_pos);
		
		// Hit detection
		if(voxel_sample.a > 0.5) {
			// Calculate lighting
			vec3 normal = normalize(voxel_sample.rgb * 2.0 - 1.0);
			float diffuse = max(0.0, dot(normal, light_dir));
			color = vec4(vec3(diffuse) * voxel_sample.rgb, 1.0);
			break;
		}
		
		// Step along ray
		current_pos += ray_dir * step_size;
		
		if(length(current_pos - ray_origin) > max_distance) {
			break;
		}
	}
	
	return color.rgb;
}

void fragment() {
	vec3 ray_origin = (CAMERA_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 ray_dir = normalize(VIEW * vec4(0.0, 0.0, -1.0, 0.0)).xyz;
	
	vec3 color = raymarching(ray_origin, ray_dir, 1000.0);
	ALBEDO = color;
}
