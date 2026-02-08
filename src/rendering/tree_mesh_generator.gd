# Generate tree crown and trunk meshes
# Creates leaf clusters and wooden trunks

class_name TreeMeshGenerator

## Generate a single-voxel leaf mesh (cross-plane)
static func generate_tree_mesh(leaf_size: float = 1.0) -> Mesh:
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var size = max(0.01, leaf_size)
	var vertex_count = 0
	# Two perpendicular planes to form a single voxel leaf asset
	vertex_count = _add_leaf_plane(surface_tool, Vector3(0, 0, 1), size, vertex_count)
	vertex_count = _add_leaf_plane(surface_tool, Vector3(1, 0, 0), size, vertex_count)

	var array_mesh = surface_tool.commit()
	if array_mesh == null:
		return null
	return array_mesh

## Add a single leaf plane to the mesh
static func _add_leaf_plane(surface_tool: SurfaceTool, direction: Vector3, size: float, vertex_offset: int) -> int:
	var half_size = size / 2.0

	# Determine the right vector perpendicular to direction
	var right: Vector3
	if abs(direction.x) > 0.1:
		right = Vector3(0, 0, 1)
	else:
		right = Vector3(1, 0, 0)

	# Center the quad at origin (single voxel volume)
	var base_pos = -right * half_size + Vector3(0, -half_size, 0)

	var v0 = base_pos
	var v1 = base_pos + right * size
	var v2 = base_pos + right * size + Vector3(0, size, 0)
	var v3 = base_pos + Vector3(0, size, 0)

	var normal = direction.cross(Vector3.UP).normalized()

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

	# Back face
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

	# Indices
	var base = vertex_offset
	# Front
	surface_tool.add_index(base + 0)
	surface_tool.add_index(base + 1)
	surface_tool.add_index(base + 2)

	surface_tool.add_index(base + 0)
	surface_tool.add_index(base + 2)
	surface_tool.add_index(base + 3)

	# Back
	surface_tool.add_index(base + 4)
	surface_tool.add_index(base + 5)
	surface_tool.add_index(base + 6)

	surface_tool.add_index(base + 4)
	surface_tool.add_index(base + 7)
	surface_tool.add_index(base + 5)

	return vertex_offset + 8

## Generate a trunk mesh (cylindrical)
static func generate_trunk_mesh(height: float = 8.0, radius: float = 0.6) -> Mesh:
	var mesh = CylinderMesh.new()
	mesh.height = height
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 8  # Fewer segments for performance
	return mesh
