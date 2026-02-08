# Generate tree crown and trunk meshes
# Creates leaf clusters and wooden trunks

class_name TreeMeshGenerator

## Generate a tree leaf mesh (cube cluster)
static func generate_tree_mesh(crown_radius: float = 4.0) -> Mesh:
	var mesh = BoxMesh.new()
	mesh.size = Vector3(crown_radius * 2.0, crown_radius * 2.0, crown_radius * 2.0)
	return mesh

## Generate a trunk mesh (cylindrical)
static func generate_trunk_mesh(height: float = 8.0, radius: float = 0.6) -> Mesh:
	var mesh = CylinderMesh.new()
	mesh.height = height
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 8  # Fewer segments for performance
	return mesh
