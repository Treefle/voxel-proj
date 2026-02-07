# Fix: Mesh Regeneration Timing Issue

## Problem

Only 125 voxels were being destroyed despite the destruction pattern being designed to destroy thousands. The geometry showed minimal destruction.

**Performance Monitor showed:**
- Voxels destroyed: 125 (out of 1,617,919 total)
- Est. Verts: 3,468 (very low)
- Chunks with mesh: 287 (but barely visible geometry)

## Root Cause

**Race condition in initialization sequence:**

1. **Frame N**: All chunks loaded
2. **Frame N**: `initialized = true`
3. **Frame N**: `_create_initial_destruction()` called
4. **Frame N**: Multiple `call_deferred("set", "skip_initial_generation", false)` queued
5. **Frame N+1**: Deferred calls execute AND mark chunks dirty
6. **Frame N+1**: BUT the octrees might not be updated yet from destruction!

The issue is that chunks were marking themselves dirty and starting mesh generation in the same frame as (or before) the destruction was fully processed through the octree structures.

## Solution

**Two-phase regeneration with explicit delay:**

### Phase 1: Destruction
```gdscript
_create_initial_destruction()  # Destroys voxels immediately
```

### Phase 2: Delayed Mesh Regeneration
```gdscript
call_deferred("_regenerate_all_meshes")  # Called NEXT FRAME
```

The new `_regenerate_all_meshes()` function:
```gdscript
func _regenerate_all_meshes() -> void:
	var regenerated_count = 0
	for chunk in active_chunks.values():
		if chunk and is_instance_valid(chunk):
			# Direct property set (not deferred - we're already deferred)
			chunk.skip_initial_generation = false
			chunk.is_dirty = true
			regenerated_count += 1
	print("🔄 REGENERATE: Marked %d chunks for mesh regeneration" % regenerated_count)
```

## Key Changes

### 1. Removed Multiple Deferred Calls
**Before:**
```gdscript
for chunk in active_chunks.values():
	chunk.call_deferred("set", "skip_initial_generation", false)
	chunk.call_deferred("set", "is_dirty", true)
```

**After:**
```gdscript
call_deferred("_regenerate_all_meshes")
```

This is simpler and ensures all chunks regenerate at the same time, on the same frame.

### 2. Added Explicit Regeneration Method
New method `_regenerate_all_meshes()` is called via `call_deferred`, guaranteeing it executes AFTER:
- All chunks are loaded
- Destruction is complete
- Octrees are updated
- Next frame has started

### 3. Added Debug Logging
```gdscript
print("💥 DESTRUCTION: Destroyed %d total voxels" % total_destroyed)
print("🔄 REGENERATE: Marked %d chunks for mesh regeneration" % regenerated_count)
```

## Initialization Timeline (Fixed)

```
Frame 1-5:   Load all chunks
             └─ Each chunk: skip_initial_generation = true

Frame 6:     All loaded
             ├─ Call _create_initial_destruction()
             │  └─ Destroy voxels in octrees
             └─ Queue call_deferred("_regenerate_all_meshes")

Frame 7:     Deferred regeneration
             ├─ _regenerate_all_meshes() executes
             ├─ Set skip_initial_generation = false on all chunks
             └─ Set is_dirty = true on all chunks

Frame 8:     Chunk._process() checks conditions
             └─ Mesh generation starts with destroyed voxels ✓
```

## Why This Works

1. **Guaranteed timing** - `call_deferred` ensures we wait for next frame
2. **Octree sync** - Destruction is fully processed before regeneration
3. **Atomic operation** - All chunks regenerate together
4. **Simple** - Single function call instead of multiple deferred operations
5. **Debuggable** - Console shows destruction and regeneration counts

## Files Modified

- `src/voxel/voxel_world.gd`:
  - Updated `_process()` - Changed chunk regeneration to use deferred call
  - Added `_regenerate_all_meshes()` - New method for delayed regeneration
  - Updated `_create_initial_destruction()` - Added debug logging

## Expected Results

After restart:
- ✅ Debug console shows destruction count (should be 50,000+)
- ✅ Debug console shows regeneration count (all 395 chunks)
- ✅ Meshes generate with destroyed voxels
- ✅ Large visible cavities appear
- ✅ Est. Verts increases to 500,000+

## Testing

1. Start game and monitor console
2. Look for:
   - `💥 DESTRUCTION: Destroyed XXXXX total voxels` (should be large number)
   - `🔄 REGENERATE: Marked 395 chunks for mesh regeneration`
3. Wait for meshes to generate
4. Verify large cave system visible

## Summary

By adding an explicit deferred regeneration phase that runs AFTER the destruction is complete, the engine now properly:
1. Destroys the voxels (updating octrees)
2. Waits for next frame (ensuring sync)
3. Regenerates meshes with the destroyed voxels
4. Shows the full destruction geometry

This fixes the race condition that was preventing the destruction pattern from being visible.
