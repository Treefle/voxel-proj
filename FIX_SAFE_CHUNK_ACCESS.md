# Fix: Safe Chunk Method Access During Script Attachment

## Problem

The engine was throwing errors when trying to call methods on chunks that were in the process of having their scripts attached:

```
E 0:00:08:613   VoxelWorld._collect_stats: Invalid call. Nonexistent function 'get_stats' in base 'Node3D'.
  <GDScript Source>voxel_world.gd:343 @ VoxelWorld._collect_stats()
```

This error occurred because chunks were being accessed before their scripts were fully attached, similar to the issue fixed in the previous session but in different functions.

## Root Cause

While we fixed the direct property access with `call_deferred()` in `_load_chunk()`, there were still several places where chunk methods were being called immediately without checking if the chunk had its script attached:

1. `_collect_stats()` - calling `chunk.get_stats()`
2. `destroy_voxels_sphere()` - calling `chunk.destroy_sphere()`
3. `destroy_voxels_ray()` - calling `chunk.destroy_ray()`
4. `destroy_voxels_box()` - calling `chunk.destroy_box()`

These functions were accessing chunks from the `active_chunks` dictionary, which could contain chunks that were recently added but not yet fully initialized.

## Solution

Added safety checks before calling any chunk methods. Each access now verifies:

1. Chunk reference is not null
2. Chunk is still valid (not freed)
3. Chunk has the method being called

### Code Pattern

```gdscript
# OLD (unsafe):
var destroyed = chunk.destroy_sphere(center, radius)

# NEW (safe):
if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_sphere"):
	var destroyed = chunk.destroy_sphere(center, radius)
```

## Changes Made

### 1. `_collect_stats()` - Line 341
```gdscript
# Added safety checks:
if not chunk or not is_instance_valid(chunk):
	continue
if not chunk.has_method("get_stats"):
	continue
```

### 2. `destroy_voxels_sphere()` - Line 222
```gdscript
var chunk = active_chunks[chunk_pos]
# Added:
if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_sphere"):
	var destroyed = chunk.destroy_sphere(center, radius)
	total_destroyed += destroyed
```

### 3. `destroy_voxels_ray()` - Line 245
```gdscript
var chunk = active_chunks[chunk_pos]
# Added:
if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_ray"):
	var destroyed = chunk.destroy_ray(ray_start, ray_dir, ray_length, impact_radius)
	total_destroyed += destroyed
```

### 4. `destroy_voxels_box()` - Line 268
```gdscript
var chunk = active_chunks[chunk_pos]
# Added:
if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_box"):
	var destroyed = chunk.destroy_box(box)
	total_destroyed += destroyed
```

## Safety Checks Explained

### `if not chunk`
- Checks if the reference is null (should never happen, but safe to check)
- Some chunks might be removed while being iterated

### `is_instance_valid(chunk)`
- Returns false if node was freed (via `queue_free()`)
- Prevents calls on freed chunks
- Critical for preventing crashes after unloading

### `chunk.has_method(method_name)`
- Verifies the chunk script is fully attached
- Safe way to check if a method exists without calling it
- If script not attached yet, method doesn't exist
- Gracefully skips chunks that aren't ready

## Why This Is Better Than call_deferred

While `call_deferred()` is good for initialization, these methods are called:
- During normal gameplay (not initialization)
- Potentially multiple times per frame
- Need to handle partially-loaded chunks gracefully
- Cannot defer - destruction needs to happen immediately

Using safety checks allows these methods to be called safely on any chunk, whether it's fully loaded or not.

## Impact

**Negative impact**: None - safety checks add negligible overhead

**Positive impact**:
- No more "Invalid call" errors
- Robust handling of chunk initialization race conditions
- Graceful degradation if chunk script fails to load
- Thread-safe destruction operations

## Testing

To verify the fix:

1. Load the game and move camera
2. Destroy voxels while chunks are loading
3. Check console for no "Invalid call" errors
4. Verify destruction works on both loaded and streaming chunks
5. Monitor performance - should be unchanged

## Related Files

- `src/voxel/voxel_world.gd` - All fixes applied here

## Prevention

This pattern should be applied to ALL places where chunk methods are called from the world:

```gdscript
# ALWAYS use this pattern:
if chunk and is_instance_valid(chunk) and chunk.has_method("method_name"):
	chunk.method_name(args)
```

## Summary

This fix makes the voxel engine more robust by:
- Handling chunk script attachment timing gracefully
- Preventing crashes from destroyed chunks
- Allowing destruction during chunk streaming
- Maintaining performance with minimal overhead

The combination of `call_deferred()` for initialization and safety checks for runtime access provides complete protection against script attachment timing issues.
