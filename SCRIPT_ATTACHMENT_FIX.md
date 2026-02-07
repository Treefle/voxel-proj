# Script Attachment and Initialization Fix

## Problem
When loading chunks dynamically in the voxel engine, the following errors occurred:
```
E 0:00:01:021 VoxelWorld._apply_destruction_to_chunk: Invalid call. Nonexistent function 'destroy_sphere' in base 'Node3D'.
E 0:00:01:020 VoxelWorld._load_chunk: Invalid assignment of property or key 'skip_initial_generation'
```

These errors happened because the chunk script was not fully attached to the node when trying to access its methods and properties.

## Root Cause
When creating and attaching a script to a node dynamically in GDScript:
```gdscript
var chunk = Node3D.new()
chunk.set_script(load("res://src/voxel/voxel_chunk.gd"))
add_child(chunk)
```

The script attachment is **asynchronous**. The `_ready()` function is called during `add_child()`, but the script is not fully initialized for method calls until the next frame. Attempting to access methods or properties immediately after `add_child()` results in "Invalid call" or "Invalid assignment" errors.

## Solution: Deferred Initialization

### 1. Updated `voxel_world.gd` - `_load_chunk()` function

Uses `call_deferred()` to delay property/method calls until the next frame when script attachment is complete:

```gdscript
func _load_chunk(chunk_pos: Vector3i) -> void:
	# Create a Node3D and attach the VoxelChunk script
	var chunk = Node3D.new()
	chunk.set_script(load("res://src/voxel/voxel_chunk.gd"))
	chunk.name = "Chunk_%d_%d_%d" % [chunk_pos.x, chunk_pos.y, chunk_pos.z]
	
	# Add to scene tree (triggers _ready())
	add_child(chunk)
	
	# Track active chunk immediately
	active_chunks[chunk_pos] = chunk
	_rebuild_active_chunks_array()
	
	# Connect signal immediately (should work even if script is still loading)
	if chunk.has_signal("voxels_destroyed"):
		chunk.voxels_destroyed.connect(_on_voxels_destroyed)
	
	stats["total_chunks"] += 1
	chunk_loaded.emit(chunk)
	
	# Defer chunk initialization until next frame (script attachment completes)
	chunk.call_deferred("set", "chunk_position", chunk_pos)
	
	if initialized:
		# Defer destruction application
		chunk.call_deferred("_initialize_from_world", chunk_pos)
	else:
		# Just mark as ready for later initialization
		chunk.call_deferred("set", "skip_initial_generation", true)
```

Key points:
- Properties are set via `call_deferred("set", property_name, value)`
- Methods are called via `call_deferred(method_name, args...)`
- This defers execution until the next frame when script attachment is complete

### 2. Added `voxel_chunk.gd` - `_initialize_from_world()` method

New method that is called via `call_deferred` to complete initialization:

```gdscript
## Initialize chunk from world (called after script attachment)
## Just mark as ready for mesh generation - destruction is applied by the world
func _initialize_from_world(chunk_pos: Vector3i) -> void:
	# Mark ready for mesh generation
	# Initial destruction has already been applied by _create_initial_destruction in VoxelWorld
	skip_initial_generation = false
	is_dirty = true
```

This method:
- Is called after script attachment is complete
- Marks the chunk as ready for mesh generation
- Does not apply destruction (world applies it via `_create_initial_destruction()`)

## Initialization Flow

### Initial Scene Load
1. **main_scene.gd** creates camera and waits for a frame
2. **main_scene.gd** creates VoxelWorld and waits for a frame
3. **voxel_world.gd _ready()** queues initial chunks (5x5x5 = 125 chunks)
4. **voxel_world.gd _process()** loads chunks incrementally (5 per frame)
   - Each chunk calls `_load_chunk(chunk_pos)`
   - Sets properties via `call_deferred`
5. **After all chunks loaded**, `_create_initial_destruction()` applies destruction pattern
6. **Then** `initialized = true` is set
7. **Then** all chunks are marked `skip_initial_generation = false` and `is_dirty = true`
8. **Mesh generation** starts on next frame

### Dynamic Chunk Loading During Gameplay
1. **Camera movement** triggers `_update_chunk_visibility()`
2. **New chunks needed** are added to pending_chunks queue
3. **_process()** calls `_load_chunk()` for each pending chunk
4. `call_deferred` sets properties and calls `_initialize_from_world`
5. **Destruction already applied** (from world-wide pattern)
6. **Mesh generation** starts when conditions are met

## Key Timing Points

| Event | Frame | Script Attached? | Methods Safe? |
|-------|-------|------------------|---------------|
| `Node3D.new()` | N | ❌ | ❌ |
| `set_script()` | N | ⏳ Partial | ❌ |
| `add_child()` returns | N | ⏳ Partial | ❌ |
| `_ready()` called | N | ⏳ Partial | ❌ |
| `call_deferred()` registered | N | ⏳ Partial | ❌ |
| **Next frame starts** | N+1 | ✅ | ✅ |
| `call_deferred()` executes | N+1 | ✅ | ✅ |

## Testing

The fix ensures:
1. ✅ No "Invalid call" errors when calling chunk methods
2. ✅ No "Invalid assignment" errors when setting chunk properties
3. ✅ Proper mesh generation on newly loaded chunks
4. ✅ Destruction pattern correctly applied to all chunks
5. ✅ Thread pool properly manages mesh generation tasks

## Performance Impact

**Minimal**: Using `call_deferred` adds only one frame of latency per chunk load, which is negligible in a streaming system where chunks load gradually.

## Implementation Details

### Why `call_deferred` Works

`call_deferred` queues a function call on an object in the call order. This allows:
- Script to fully attach and initialize
- `_ready()` to complete
- Node to be fully in the scene tree
- All properties and methods to be available

When the deferred call executes on the next frame, all initialization is complete and safe to access.

### Alternative Approaches Considered

1. **No deferral** ❌ - Causes immediate errors
2. **Wait in loop** ❌ - Blocks engine, poor performance
3. **Await process_frame** ❌ - More complex, same result
4. **Manual script loading** ❌ - Doesn't solve timing issue

`call_deferred` is the idiomatic GDScript solution for this pattern.

## Related Changes

- **voxel_world.gd**: Modified `_load_chunk()` to use `call_deferred`
- **voxel_chunk.gd**: Added `_initialize_from_world()` method
- **voxel_world.gd**: Already had `_create_initial_destruction()` for world-level destruction

## Verification Checklist

- [x] No parse errors
- [x] No compilation errors
- [x] `call_deferred` usage correct
- [x] Method signature matches expected args
- [x] Properties set before dependent code runs
- [x] Destruction properly coordinated between world and chunks
- [x] Mesh generation triggers after initialization

## Future Improvements

Consider encapsulating chunk initialization in a factory method:
```gdscript
func _create_chunk(chunk_pos: Vector3i) -> Node3D:
	var chunk = Node3D.new()
	chunk.set_script(load("res://src/voxel/voxel_chunk.gd"))
	add_child(chunk)
	chunk.call_deferred("initialize", chunk_pos, initialized)
	return chunk
```

This would centralize the initialization logic and make it easier to extend.
