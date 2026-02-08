# Generates grass meshes as multiple intersecting vertical quads
extends Object
class_name GrassMeshGenerator

## Create a grass mesh as multiple evenly distributed planes
## Returns: ArrayMesh with grass geometry
static func generate_grass_mesh(height_multiplier: float = 0.02) -> ArrayMesh:
	print("🧟 GrassMeshGenerator.generate_grass_mesh() called with height_multiplier=" + str(height_multiplier))
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	print("  SurfaceTool created and started")
	
	# Voxel size
	var voxel_size = 1.0
	var grass_height = voxel_size * height_multiplier
	
	# Generate eight evenly distributed planes (4 per half-circle)
	var vertex_count = 0
	var planes_per_half = 4
	var total_planes = planes_per_half * 2
	var angle_step = PI / float(planes_per_half)  # 180° / 4 = 45°
	print("  Adding " + str(total_planes) + " planes (" + str(planes_per_half) + " per half-circle)...")
	for i in range(total_planes):
		var angle = angle_step * i
		var direction = Vector3(cos(angle), 0, sin(angle)).normalized()
		print("    Adding plane " + str(i + 1) + " at angle " + str(rad_to_deg(angle)) + "°...")
		vertex_count = _add_grass_plane(surface_tool, direction, grass_height, vertex_count)
		print("      Plane " + str(i + 1) + " complete, vertex_count=" + str(vertex_count))
	
	print("  Committing surface tool...")
	var array_mesh = surface_tool.commit()
	if array_mesh == null:
		print("  ❌ surface_tool.commit() returned null!")
		return null
	print("  ✅ Mesh created with " + str(array_mesh.get_surface_count()) + " surfaces")
	return array_mesh

## Add a single grass plane to the mesh
## direction: which direction the plane faces (normalized)
## Returns: updated vertex count for next plane
static func _add_grass_plane(surface_tool: SurfaceTool, direction: Vector3, height: float, vertex_offset: int) -> int:
	var voxel_size = 1.0
	var half_size = voxel_size / 2.0
	
	# Ensure direction is normalized and compute right vector perpendicular to it
	var normal = direction.normalized()
	var right = normal.cross(Vector3.UP).normalized()
	if right.length() == 0.0:
		right = Vector3(1, 0, 0)
	
	# Create the 4 vertices of the quad
	# Position quad to extend full voxel width, centered at origin
	# Y extends from 0 (voxel surface) to height (grass tip)
	var base_pos = -right * half_size  # Start at -0.5 on the perpendicular axis
	
	var v0 = base_pos
	var v1 = base_pos + right * voxel_size
	var v2 = base_pos + right * voxel_size + Vector3(0, height, 0)
	var v3 = base_pos + Vector3(0, height, 0)
	
	# Normal facing direction
	# (Plane is vertical, facing outward along direction)
	
	# Add vertices with UV coordinates
	# Front face
	surface_tool.set_normal(normal)
	surface_tool.set_uv(Vector2(0, 0))
	surface_tool.add_vertex(v0)
	
	surface_tool.set_normal(normal)
	surface_tool.set_uv(Vector2(1, 0))
	surface_tool.add_vertex(v1)
	
	surface_tool.set_normal(normal)
	surface_tool.set_uv(Vector2(1, 1))
	surface_tool.add_vertex(v2)
	
	surface_tool.set_normal(normal)
	surface_tool.set_uv(Vector2(0, 1))
	surface_tool.add_vertex(v3)
	
	# Add back face (for two-sided rendering)
	surface_tool.set_normal(-normal)
	surface_tool.set_uv(Vector2(0, 0))
	surface_tool.add_vertex(v0)
	
	surface_tool.set_normal(-normal)
	surface_tool.set_uv(Vector2(1, 1))
	surface_tool.add_vertex(v2)
	
	surface_tool.set_normal(-normal)
	surface_tool.set_uv(Vector2(1, 0))
	surface_tool.add_vertex(v1)
	
	surface_tool.set_normal(-normal)
	surface_tool.set_uv(Vector2(0, 1))
	surface_tool.add_vertex(v3)
	
	# Add indices for both faces
	var base = vertex_offset  # Use the offset passed in
	
	# Front face triangles
	surface_tool.add_index(base + 0)
	surface_tool.add_index(base + 1)
	surface_tool.add_index(base + 2)
	
	surface_tool.add_index(base + 0)
	surface_tool.add_index(base + 2)
	surface_tool.add_index(base + 3)
	
	# Back face triangles
	surface_tool.add_index(base + 4)
	surface_tool.add_index(base + 5)
	surface_tool.add_index(base + 6)
	
	surface_tool.add_index(base + 4)
	surface_tool.add_index(base + 7)
	surface_tool.add_index(base + 5)
	
	# Return the updated vertex count for the next plane
	return vertex_offset + 8
