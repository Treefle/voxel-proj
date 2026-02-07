# Performance Optimization Reference Guide

## Quick Performance Tips

### 1. Chunk Sizing
**Current: 16×16×16 voxels (~0.4m)**
- Larger chunks = faster chunk ops, slower mesh generation
- Smaller chunks = faster mesh updates, more memory
- Sweet spot: 16-32 depending on voxel complexity

### 2. Destruction Query Patterns

**Optimal Pattern: Sphere**
```gdscript
voxel_world.destroy_voxels_sphere(center, radius)
```
- Physics intuitive
- Easy to predict destruction volume
- ~O(n) where n = voxels in sphere

**Optimal Pattern: Ray for Projectiles**
```gdscript
voxel_world.destroy_voxels_ray(start, direction, length, radius)
```
- Better than multiple spheres along path
- More predictable performance
- Ideal for bullets/lasers

**Avoid Pattern: Large Boxes**
```gdscript
voxel_world.destroy_voxels_box(large_aabb)  # Can be slow
```
- Use many small spheres instead
- Better cache locality with octree

### 3. Memory Budget

**Per Chunk:**
- Octree nodes: ~8-16KB (sparse voxels)
- Mesh vertices: ~50-200KB
- Physics bodies: variable (0-1MB for debris)

**Total Budget (125 active chunks):**
- Octree data: ~2MB
- Mesh data: ~10-25MB
- Physics: ~20-50MB (debris)
- **Total: ~40-80MB**

### 4. GPU vs CPU Trade-offs

**Use CPU (Current Implementation):**
- Octree traversal (cache-friendly, sequential)
- Mesh generation from sparse data (irregular patterns)
- Physics integration (data dependencies)

**Use GPU (Future):**
- Dense voxel volumes (compute shaders)
- Full-volume ray-marching (pixel-parallel)
- Parallel collision detection (many spheres at once)

### 5. Profiling Hotspots

**Likely bottlenecks (in order):**
1. Marching cubes mesh generation (~60% of destruction time)
2. Collision shape creation (~20%)
3. Physics debris spawning (~10%)
4. Octree traversal (~10%)

**Optimization priority:**
1. Implement async mesh generation
2. Use simplified collision shapes (box instead of convex)
3. Reduce physics debris spawn rate
4. Implement mesh rebuilding (partial updates)

### 6. LOD Strategy

**Implement multi-level LOD:**
```gdscript
# Distance-based mesh simplification
if distance_to_camera > 50:
    use_simplified_mesh()  # 50% verts
elif distance_to_camera > 100:
    use_billboard_mesh()   # 10% verts
```

### 7. Physics Optimization

**Reduce debris overhead:**
```gdscript
const PHYSICS_CULLING_DISTANCE = 100.0  # Only near camera
const MAX_DEBRIS_PER_CHUNK = 50         # Cap active bodies
const DEBRIS_LIFETIME = 10.0            # Auto cleanup
```

**Use simpler shapes:**
- Box collision (10x faster than convex)
- Capsule collision (good compromise)
- Avoid mesh collision (expensive)

## Rendering Pipeline Settings

**Current (Optimal for Destruction):**
```ini
[rendering]
rendering_device/driver.windows="d3d12"  # Modern GPU support
render_mode=forward_plus                  # Many dynamic lights
```

**Alternative Configurations:**

*For maximum voxel count (ray-march):*
```ini
render_mode=unshaded
use_gpu_compute=true
```

*For maximum visual quality:*
```ini
render_mode=forward_plus
antialiasing=msaa_3d
ssao_enabled=true
```

## Benchmarking Your Implementation

### Test Case 1: Single Sphere Destruction
```gdscript
func benchmark_sphere() -> void:
	var start = Time.get_ticks_msec()
	for i in range(100):
		voxel_world.destroy_voxels_sphere(Vector3.ZERO, 2.0)
	var elapsed = Time.get_ticks_msec() - start
	print("100 sphere destructions: %dms (avg: %.2fms)" % [elapsed, elapsed/100.0])
```
**Target: <5ms per sphere**

### Test Case 2: Mesh Generation Speed
```gdscript
func benchmark_mesh_gen() -> void:
	var chunk = voxel_world.get_active_chunks()[0]
	var start = Time.get_ticks_msec()
	chunk._regenerate_mesh()
	var elapsed = Time.get_ticks_msec() - start
	print("Mesh generation: %dms" % elapsed)
```
**Target: <10ms for 16³ voxels**

### Test Case 3: Memory Usage
```gdscript
func benchmark_memory() -> void:
	var stats = voxel_world.get_stats()
	print("Active chunks: %d" % stats["total_chunks"])
	print("Total voxels: %d" % stats["total_voxels"])
	# In Godot, check Monitor tab for actual RAM
```
**Target: <100MB for 125 chunks**

## Production Deployment Checklist

- [ ] Profile on target hardware (PC, console specs)
- [ ] Test max destruction count per frame
- [ ] Verify frame time consistency (no stutters)
- [ ] Implement async mesh generation
- [ ] Add LOD meshes for distance culling
- [ ] Optimize collision shapes (box vs convex)
- [ ] Reduce physics debris spawn rate
- [ ] Test on minimum spec hardware
- [ ] Implement DLSS/FSR for upscaling
- [ ] Cache common mesh patterns

## Advanced Optimizations

### Compute Shader Integration
Replace Marching Cubes with GPU-accelerated version:
```glsl
// Parallel destruction processing
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
void main() {
    // Process 8³ = 512 voxels in parallel per workgroup
}
```

### Mesh Compression
Store mesh in compacted format:
- Octree-driven LOD meshes
- Instance repeated patterns
- Use mesh instancing for terrain

### Temporal Destruction
Spread destruction across multiple frames:
```gdscript
# Instead of destroying all at once:
var remaining_voxels = destroyed_count
while remaining_voxels > 0:
    var batch_size = min(100, remaining_voxels)
    destroy_batch(batch_size)
    await get_tree().process_frame
    remaining_voxels -= batch_size
```

---

**Last Updated**: 2026-02-01
