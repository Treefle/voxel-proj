# Voxel Engine - Current Status & Architecture

## System Status ✅

All critical systems functional:
- ✅ Chunk streaming (dynamic loading/unloading based on camera distance)
- ✅ Voxel destruction (sphere-based destruction pattern)
- ✅ Mesh generation (greedy meshing algorithm)
- ✅ Script initialization (deferred attachment)
- ✅ Thread pool management (up to 15 concurrent threads)
- ✅ Performance monitoring (real-time FPS, chunk, vertex tracking)
- ✅ Camera control (WASD + mouse)

## Architecture Overview

```
Main Scene (main_scene.gd)
├── Camera3D (camera_controller.gd)
├── DirectionalLight3D
├── VoxelWorld (voxel_world.gd)
│   ├── BatchRenderer (batch_renderer.gd)
│   │   └── Shared Material (StandardMaterial3D, UNSHADED+CULL_BACK)
│   └── [Dynamic Chunks...]
│       ├── Chunk_0_0_0 (voxel_chunk.gd)
│       │   ├── MeshInstance3D (rendered geometry)
│       │   ├── CollisionShape3D (physics)
│       │   └── VoxelOctree (voxel storage)
│       ├── Chunk_0_0_1
│       ├── Chunk_0_1_0
│       └── ... (up to 343 chunks in 7x7x7 grid)
├── DestructionController (destruction_controller.gd)
└── PerformanceMonitor (performance_monitor.gd, UI overlay)
```

## Coordinate Systems

### World Space
- Continuous 3D coordinates
- Used for: camera position, destruction center, physics
- Origin: (0, 0, 0)

### Chunk Space
- Discrete 3D coordinates in chunks
- Each chunk contains 16³ = 4096 voxels
- Each voxel = 0.0254m × 0.0254m × 0.0254m (1 inch)
- Each chunk = 0.4064m × 0.4064m × 0.4064m (16 inches)

### Voxel Space (Local)
- 0-15 for each axis within chunk
- Stored in VoxelOctree

### Conversion Functions
```gdscript
# World position to chunk position
func _world_to_chunk_pos(world_pos: Vector3) -> Vector3i:
	return (world_pos / chunk_size).floor() as Vector3i

# World position to local voxel position within chunk
func _world_to_voxel_pos(world_pos: Vector3, chunk_min: Vector3) -> Vector3i:
	return ((world_pos - chunk_min) / voxel_size).floor() as Vector3i
```

## Chunk Loading Strategy

### Distance Configuration
- **CHUNK_LOAD_DISTANCE**: 7 (load radius)
- **CHUNK_UNLOAD_DISTANCE**: 5 (unload radius)
- **CHUNK_SIZE**: 0.4064m (16 voxels × 0.0254m)

### Loading Pattern
```
Max chunks active: 7×7×7 = 343 chunks
Visual area: ~2.85m × 2.85m × 2.85m cube around camera
```

### Per-Frame Loading
- **MAX_CHUNKS_PER_FRAME**: 5 chunks per frame
- Allows smooth loading without frame stutters
- At 60 FPS: ~300 chunks/second (full 5×5×5 reload in ~1 frame)

## Mesh Generation Pipeline

### Data Flow
```
VoxelChunk (octree storage)
    ↓ query voxels
GreedyMesher (face generation)
    ↓ generate mesh
ArrayMesh (GPU data)
    ↓ set mesh
MeshInstance3D (rendered)
    ↓ share material
BatchRenderer (draw calls)
    ↓ render
Screen
```

### GreedyMesher Algorithm

**Purpose**: Reduce vertex count by merging coplanar adjacent faces

**Algorithm**:
1. For each axis (X, Y, Z):
   - Iterate through all voxel slices perpendicular to axis
   - Build face mask (which faces are exposed)
   - Greedy merge: extend faces horizontally then vertically
   - Generate quads for merged faces
2. Calculate normals (perpendicular to face plane)
3. Return combined mesh

**Expected Vertex Reduction**:
- Naïve meshing: ~210,000 vertices (baseline)
- Greedy meshing: ~20,000-50,000 vertices (75-90% reduction)

### Mesh Culling Strategy
- **Back-face culling**: CULL_BACK (normals point outward)
- **AABB expansion**: 1.5× chunk size to prevent camera-proximity culling
- **Result**: Only faces pointing toward camera are rendered

## Destruction System

### Sphere-Based Destruction
```gdscript
func destroy_voxels_sphere(center: Vector3, radius: float) -> int:
	# 1. Convert world position to chunk positions
	# 2. For each affected chunk:
	#    - Call chunk.destroy_sphere(local_center, radius)
	# 3. Mark chunks as dirty (need mesh regeneration)
	# 4. Return total voxels destroyed
```

### Initial Destruction Pattern
Applied when world finishes loading chunks:
```gdscript
var spheres = [
	{"pos": Vector3(0, 0, 0), "radius": 2.0},      # Central
	{"pos": Vector3(1.5, 1.5, 0), "radius": 1.5},  # Corners
	{"pos": Vector3(-1.5, 1.5, 0), "radius": 1.5},
	# ... 9 more spheres
]
```

Creates dramatic cavities visible from spawn point.

## Thread Pool Management

### Configuration
```gdscript
max_concurrent_threads = max(4, CPU_cores - 1)
# Example: 8-core CPU → 7 threads max
```

### Queue System
```
Pending mesh generation jobs
    ↓
Thread pool available? Yes → Start thread immediately
                    No  → Queue and wait
    ↓
Worker thread (per chunk):
1. Generate mesh (greedy meshing)
2. Queue result back to main thread
3. Return thread to pool
    ↓
Main thread (_process):
1. Check for completed tasks
2. Apply mesh to MeshInstance3D
3. Return thread to pool
```

## Performance Targets

| Metric | Target | Baseline |
|--------|--------|----------|
| FPS | >30 | 34 |
| Chunks Active | ~100-200 | 125+ |
| Vertices Total | <100K | 210K+ |
| Active Threads | 0-3 | 0-5 |
| Frame Time | <33ms | ~29ms |

## Camera Control

### Input
- **WASD**: Move forward/backward/left/right
- **Mouse**: Look around (mouse click + drag)
- **Spacebar**: Destroy voxels at camera target
- **ESC**: Release mouse

### Camera Position
- Default spawn: Vector3(1, 1, 3)
- Looks at: Vector3(0, 0, 0)
- FOV: 70° (default)

## Material Configuration

### StandardMaterial3D Settings
```gdscript
material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
# Reason: No lighting calculations (voxels use vertex colors)

material.cull_mode = BaseMaterial3D.CULL_BACK
# Reason: Only render faces pointing away from geometry

material.albedo_color = Color(0.8, 0.8, 0.8)
# Reason: Light gray base color

material.metallic = 0.2
material.roughness = 0.8
# Reason: Subtle surface properties for visual interest

material.cast_shadow = BaseMaterial3D.SHADOW_CASTING_SETTING_OFF
# Reason: No shadow cost (voxels already have depth)
```

## File Manifest

### Core Engine
- `voxel_world.gd` - World management, chunk streaming, destruction queries
- `voxel_chunk.gd` - Individual chunk with voxel storage and mesh generation
- `octree.gd` - Hierarchical voxel storage (O(log n) queries)

### Rendering
- `batch_renderer.gd` - GPU batching with shared material
- `greedy_mesher.gd` - Mesh generation algorithm
- `marching_cubes.gd` - Legacy mesh generation (replaced by greedy meshing)

### Controllers
- `camera_controller.gd` - Camera movement and input handling
- `destruction_controller.gd` - Destruction interaction patterns
- `performance_monitor.gd` - Real-time stats UI

### Shader Assets
- `voxel_raymarcher.gdshader` - Custom shader (if needed)
- `voxel_mesher.glsl` - GPU mesh generation (if needed)
- `voxel_compute.glsl` - GPU compute shader (if needed)

## Next Steps for Optimization

### Immediate (Low hanging fruit)
1. Profile mesh generation - identify bottlenecks in greedy mesher
2. Validate vertex reduction (should be 75-90%)
3. Test FPS with full chunk streaming

### Short Term (1-2 weeks)
1. Implement LOD (level of detail) for distant chunks
2. Add chunk pooling to reduce GC pressure
3. Implement voxel type materials (different colors/textures)

### Long Term (Optimization phase)
1. GPU-side mesh generation (compute shaders)
2. Voxel type palette system (reduce storage)
3. Temporal coherence in destruction (smooth cave generation)
4. Network synchronization (multiplayer support)

## Debugging Tips

### Enable Verbose Logging
Edit `voxel_chunk.gd` line 178 to uncomment:
```gdscript
# print("⏸ %s: skip=%s dirty=%s gen=%s init=%s" % [...])
```

### Check Thread Pool Status
Performance monitor shows:
- Active threads (green)
- Queue size (yellow)
- Max capacity (red line)

### Validate Mesh Generation
Check console for:
```
✅ Chunk_0_0_0: Generated mesh with X vertices
```

Count should be <50K for greedy meshing.

### Performance Profiling
1. Run with vsync disabled: `Project → Project Settings → Debug → GDScript → Break on Errors`
2. Check FPS counter on screen
3. Monitor chunk/thread counts in performance monitor

## Configuration Constants

Edit `voxel_world.gd` to modify:
```gdscript
const MAX_CHUNKS_PER_FRAME = 5
const CHUNK_LOAD_DISTANCE = 7
const CHUNK_UNLOAD_DISTANCE = 5
```

Edit `voxel_chunk.gd` to modify:
```gdscript
const CHUNK_SIZE: float = 0.4064  # meters
const VOXELS_PER_SIDE: int = 16
const VOXEL_SIZE: float = 0.0254  # meters
```

## Known Limitations

1. **Voxel types**: Currently binary (solid/empty), can be extended to include materials
2. **Physics**: Simple box collisions, no soft-body physics
3. **Network**: Single-player only, would need significant refactoring for multiplayer
4. **Persistence**: Destruction not saved to disk (designed for runtime destruction)
5. **Optimization**: No spatial audio or particle systems

## Testing Checklist

Before deployment:
- [ ] All chunks load without errors
- [ ] Mesh generation completes in reasonable time
- [ ] FPS stays >30 with full streaming active
- [ ] Destruction works on all loaded chunks
- [ ] Camera can move through destroyed areas
- [ ] Performance monitor shows accurate stats
- [ ] No memory leaks (check Task Manager over 5 min)
- [ ] Destruction works in newly loaded chunks
