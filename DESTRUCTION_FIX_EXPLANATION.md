# Destruction System Fix - Root Cause Analysis

## Problem Summary
The destruction system was only destroying ~125 voxels despite 18 large overlapping destruction spheres designed to destroy 50K+ voxels. The visual result was a single tiny voxel instead of a large cave system.

## Root Cause #1: Insufficient Initial Chunk Loading
**Issue:** Initial chunks were loaded from chunk coordinate (-2,-2,-2) to (+2,+2,+2), covering only a 5x5x5 grid = 125 chunks.

**Destruction sphere positions (world space):**
- Central: (0,0,0) radius 4.0
- Outer spheres: up to (±6, ±6, ±6) 

**Problem:** Chunks beyond radius 2 in chunk space weren't loaded when destruction was called, so spheres at positions like (3,3,0), (6,0,0), etc. found no chunks to destroy in!

**Fix Applied:**
- Increased initial `chunk_count` from 2 to 3 ((-3,-3,-3) to (+3,+3,+3))
- This creates a 7x7x7 grid = 343 chunks, covering the full destruction pattern area
- Increased `MAX_CHUNKS_PER_FRAME` from 128 to 256 for faster loading

## Root Cause #2: Octree Query Returns Only Node Centers
**Issue:** The `VoxelOctree.get_voxels_in_region()` function was fundamentally broken for destruction:

```gdscript
# Original broken code in octree.gd
func _get_voxels_recursive(node: OctreeNode, region: AABB, voxels: PackedVector3Array, depth: int) -> void:
	if node.is_leaf and node.value == 1:
		voxels.append(node.bounds.get_center())  # ❌ Returns only ONE position per node!
```

**Impact:** If an octree node contains 8x8x8 voxels, it only returned the node's center position, missing 511 out of 512 voxels!

**Fix Applied:** 
In `voxel_chunk.gd`, replaced the octree query with direct voxel iteration:

```gdscript
# New correct code in destroy_sphere()
# Instead of: var affected_voxels = octree.get_voxels_in_region(search_region)
# Now iterate through all voxel coordinates directly:

var min_voxel = min_pos.round()
var max_voxel = max_pos.round()

for x in range(int(min_voxel.x), int(max_voxel.x) + 1):
	for y in range(int(min_voxel.y), int(max_voxel.y) + 1):
		for z in range(int(min_voxel.z), int(max_voxel.z) + 1):
			var voxel_pos = Vector3(x, y, z)
			var dist = voxel_pos.distance_to(center)
			if dist <= radius:
				if chunk_bounds.has_point(voxel_pos):
					if octree.set_voxel(voxel_pos, 0):
						destroyed_count += 1
```

This properly enumerates ALL voxels in the destruction region, not just node centers.

## Changes Made

### voxel_world.gd
1. Line 71: `chunk_count = 2` → `chunk_count = 3` (125 → 343 initial chunks)
2. Line 14: `MAX_CHUNKS_PER_FRAME = 128` → `MAX_CHUNKS_PER_FRAME = 256` (faster loading)
3. Updated comments to explain chunk loading rationale

### voxel_chunk.gd
1. Rewrote `destroy_sphere()` to iterate voxel coordinates instead of using octree query
2. Rewrote `destroy_box()` with same fix
3. Both now properly enumerate all affected voxels
4. Added detailed logging showing sphere parameters

## Expected Results After Fix

1. **More chunks loaded initially:** 343 chunks instead of 125 (covers full destruction pattern)
2. **Proper voxel destruction:** Destruction spheres will now properly destroy thousands of voxels
3. **Visible cave system:** Initial destruction pattern should create a dramatic cave cavity instead of a single voxel
4. **Performance:** Destruction may be slightly slower due to voxel iteration instead of octree acceleration, but correctness takes priority

## Performance Considerations

The new iteration-based approach is O(r³) where r is the destruction radius (in voxels). For typical radii of 20-40 voxels:
- Old approach: O(log n) but only checked node centers (missed 99% of voxels)
- New approach: O(8000) but correctly destroys all voxels
- Trade-off: Correctness over theoretical efficiency

## Next Steps

1. Run the scene to verify destruction now destroys thousands of voxels
2. Confirm visual cave system appears instead of single voxel
3. If performance becomes an issue, optimize voxel iteration (e.g., use spatial hashing)
4. Consider implementing LOD destruction for very large radii
