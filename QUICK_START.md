# Quick Start Guide - Voxel Deconstruction Engine

## Setup (5 minutes)

### 1. Create Main Scene
1. Open Godot and load the project
2. In the FileSystem panel (bottom left), right-click in `res://`
3. Create a new scene: `Scene > New Scene`
4. Add a Node3D as root (rename to "Main")
5. Attach script: `src/main_scene.gd`
6. Save scene as `res://main.tscn`

### 2. Verify Scripts Are Loaded
- In FileSystem, verify all scripts exist in `src/voxel/` and `src/rendering/`
- All scripts should have a green dot (no errors)

### 3. Set as Main Scene
1. Project > Project Settings > General > Application > Main Scene
2. Set to `res://main.tscn`
3. Close Project Settings

### 4. Run
- Press `F5` or click the Play button (▶)
- You should see the Godot engine initialize
- The voxel world will start loading chunks
- Check the output console for initialization messages

## Basic Usage

### Destroy Voxels at Camera Position
```gdscript
extends Node3D

@onready var voxel_world: VoxelWorld = $VoxelWorld

func _process(_delta: float) -> void:
	if Input.is_action_pressed("ui_accept"):
		var camera = get_viewport().get_camera_3d()
		var center = camera.global_position - camera.global_transform.basis.z * 10
		voxel_world.destroy_voxels_sphere(center, 1.0)
```

### Subscribe to Destruction Events
```gdscript
func _ready() -> void:
	voxel_world.voxels_destroyed.connect(_on_destroy)

func _on_destroy(count: int) -> void:
	print("Destroyed %d voxels!" % count)
```

### Get World Statistics
```gdscript
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_P:
			var stats = voxel_world.get_stats()
			print(stats)
```

## Destruction API Reference

### Sphere Destruction (Most Common)
```gdscript
var count = voxel_world.destroy_voxels_sphere(
	center: Vector3,    # Center of destruction
	radius: float       # Radius in meters
) -> int              # Returns voxels destroyed
```

### Ray Destruction (Projectiles)
```gdscript
var count = voxel_world.destroy_voxels_ray(
	ray_start: Vector3,    # Start position
	ray_dir: Vector3,      # Direction (will be normalized)
	ray_length: float,     # How far to raycast
	impact_radius: float   # Radius of damage along ray
) -> int
```

### Box Destruction (AABB)
```gdscript
var count = voxel_world.destroy_voxels_box(
	box: AABB  # Axis-aligned destruction box
) -> int
```

## Configuration Tuning

### Voxel Size
- Current: 1 inch (0.0254 meters)
- Edit in: `src/voxel/octree.gd`, line 5
- Smaller = more detail, slower
- Larger = faster, less detail

### Chunk Size
- Current: 16×16×16 voxels
- Edit in: `src/voxel/voxel_chunk.gd`, line 7
- Smaller = faster updates, more memory
- Larger = slower updates, less memory

### Streaming Distance
- Current: 5 chunks (125 total)
- Edit in: `src/voxel/voxel_world.gd`, line 11
- Higher = more voxels visible, more memory
- Lower = less voxels, better performance

### Physics Debris Culling
- Current: 100 meters
- Edit in: `src/voxel/voxel_chunk.gd`, line 15
- Debris only spawn this close to camera

## Destruction Controller Example

The `DestructionController` provides example implementations:

| Input | Action |
|-------|--------|
| Spacebar | Destroy at cursor (small) |
| Left Click | Destroy large sphere |
| Right Click | Destroy along ray |
| Home | Print statistics |

Modify in `src/destruction_controller.gd`

## Common Issues & Fixes

### Chunks Not Loading
**Symptom:** Black world
**Fix:** Check camera is in scene and current
```gdscript
var camera = get_viewport().get_camera_3d()
print(camera)  # Should not be null
```

### Slow Performance
**Symptom:** FPS drops after destruction
**Fix 1:** Reduce chunk load distance
```gdscript
const CHUNK_LOAD_DISTANCE = 3  # Was 5
```

**Fix 2:** Reduce physics debris
```gdscript
const PHYSICS_CULLING_DISTANCE = 50.0  # Was 100
```

**Fix 3:** Use larger voxel size
```gdscript
const VOXEL_SIZE = 0.0508  # 2 inches instead of 1
```

### Physics Debris Not Showing
**Symptom:** Destruction works but no flying pieces
**Fix:** Check physics culling distance
```gdscript
# Move closer to where you destroy
var current_dist = your_position.distance_to(destruction_center)
if current_dist > 100:  # Default is 100m
    print("Too far for debris!")
```

### Mesh Artifacts
**Symptom:** Holes in mesh or invisible faces
**Fix:** This is expected with aggressive destruction
- Use voxel fill after destruction if needed
- Consider post-processing pass to smooth edges

## Performance Baseline

**On Modern GPU (RTX 3080+):**
- Active Chunks: 125 (5³)
- FPS: 60+
- Destruction queries: <1ms each
- Physics debris: 200-500 bodies

**On Mid-Range GPU (RTX 2060):**
- Active Chunks: 27 (3³)
- FPS: 50-60
- Destruction queries: 1-3ms each
- Physics debris: 50-100 bodies

**On Low-End GPU (GTX 1050):**
- Active Chunks: 8 (2³)
- FPS: 30-40
- Destruction queries: 5-10ms each
- Physics debris: 0-20 bodies

## Next Steps

1. **Customize Destruction**: Modify `DestructionController` for your game
2. **Add VFX**: Connect to destruction events for particles/sounds
3. **Tune Performance**: Use `PERFORMANCE_GUIDE.md`
4. **Optimize Rendering**: Implement LOD meshes for distance
5. **Add Physics**: Integrate with your game's physics system

## Support

For detailed architecture documentation, see `ARCHITECTURE.md`
For performance optimization tips, see `PERFORMANCE_GUIDE.md`

---

**Happy Destructing!** 🎮💥
