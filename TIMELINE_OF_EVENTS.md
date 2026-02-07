# 🎬 STEP-BY-STEP: WHAT HAPPENS WHEN YOU PRESS PLAY

## Timeline of Events

### Frame 0-1: Engine Initialization
**What happens:**
1. Godot initializes the main scene
2. `Node3D._ready()` is called (root node)
3. Camera3D is created and positioned at (0.2, 0.2, 0.4)
4. Camera is set as the active viewport camera

**Console output:**
```
============================================================
🎮 VOXEL ENGINE - INITIALIZING
============================================================
✅ Camera created at: (0.2, 0.2, 0.4)
✅ VoxelWorld created
```

**What you see:**
- Blank gray screen (default Godot viewport color)
- Camera is ready but no geometry yet

---

### Frame 1-2: VoxelWorld Initialization
**What happens:**
1. `VoxelWorld._ready()` is called
2. Camera is retrieved from viewport
3. A 5×5×5 grid of chunk positions is generated (125 total)
4. All 125 chunk positions are added to `pending_chunks` array

**Console output:**
```
🌍 VOXELWORLD INITIALIZING
============================================================
✅ Camera found at: (0.2, 0.2, 0.4)
Camera looking: (0, 0, -1)
📦 Queued 125 chunks for loading
============================================================
```

**What you see:**
- Still blank gray screen
- Nothing loaded yet, just queued

---

### Frame 3 Onwards: Chunk Loading (2 per frame)

#### Frame 3-4: First 2 Chunks Load
**What happens:**
1. `_process()` runs and checks `pending_chunks_idx < pending_chunks.size()`
2. Takes first chunk from queue: `Chunk(-2, -2, -2)`
3. Calls `_load_chunk(Vector3i(-2, -2, -2))`

**In _load_chunk():**
1. Create new Node3D
2. Attach voxel_chunk.gd script
3. Set chunk_position = Vector3i(-2, -2, -2)
4. Add to scene tree with `add_child()`
5. This triggers VoxelChunk._ready()

**In VoxelChunk._ready():**
1. Calculate chunk_bounds from position
   - Position: (-2, -2, -2) × 0.4 = (-0.8, -0.8, -0.8)
   - Size: (0.4, 0.4, 0.4)
2. Create VoxelOctree with those bounds (fully solid)
3. Create MeshInstance3D child node
4. Create CollisionShape3D child node
5. Set is_dirty = true

**In _process() that same frame:**
1. Detects is_dirty = true
2. Calls `_regenerate_mesh()`

**In _regenerate_mesh():**
1. Call octree.optimize() (minimal work for solid octree)
2. Create MarchingCubes generator
3. Call generate_mesh(octree, chunk_bounds, voxel_size)

**In MarchingCubes.generate_mesh():**
1. Loop through all voxel positions in chunk_bounds
2. For each cube: determine which edges are crossed
3. Interpolate vertices along crossed edges
4. Generate triangles using lookup tables
5. Deduplicate vertices using hash map
6. Create ArrayMesh with vertices and indices

**Back in _regenerate_mesh():**
1. Assign generated_mesh to mesh_instance.mesh
2. Create StandardMaterial3D:
   - Albedo: (0.8, 0.8, 0.8) - light gray
   - Metallic: 0.2
3. Assign material to mesh_instance
4. Create convex collision shape from mesh
5. Assign collision shape

**Back in _load_chunk():**
1. Add to active_chunks dictionary
2. Connect voxels_destroyed signal

**Console output:**
```
📦 Loaded chunk: Chunk_-2_-2_-2 at world pos (-0.8, -0.8, -0.8)
✅ Chunk (-2,-2,-2) generated mesh: 24 vertices, 1 surfaces
✅ Marching Cubes: 24 vertices, 72 indices
```

**What you see:**
- Still gray screen (chunk is loaded but far from camera)

**Frame 4 continues:**
1. Same process for second chunk: Chunk(-2, -2, -1)

---

#### Frames 5-65: Remaining 123 Chunks Load
**Pattern:** 2 chunks per frame, ~60 frames to load all

**Key chunk positions relative to camera at (0.2, 0.2, 0.4):**
- Chunk(0, 0, 0): Position (0, 0, 0) - CLOSEST, in front of camera
- Chunk(0, 0, 1): Position (0, 0, 0.4) - Also very close
- Chunk(1, 0, 0): Position (0.4, 0, 0) - Close

**When chunks near camera load:**
- Frame ~15-20: Chunks around (0,0,0) load
- You start seeing gray geometry appear in viewport
- More and more chunks load, building up the structure
- Eventually entire 5×5×5 cube structure is visible

**Progressive visibility:**
1. First: Small patches of gray
2. Then: One chunk appears
3. Then: Multiple chunks form a structure
4. Finally: Complete 5×5×5 cube grid

**Console output (partial example):**
```
📦 Loaded chunk: Chunk_0_0_0 at world pos (0, 0, 0)
✅ Chunk (0,0,0) generated mesh: 24 vertices, 1 surfaces
✅ Marching Cubes: 24 vertices, 72 indices

📦 Loaded chunk: Chunk_0_0_1 at world pos (0, 0, 0.4)
✅ Chunk (0,0,1) generated mesh: 24 vertices, 1 surfaces
✅ Marching Cubes: 24 vertices, 72 indices

... (continues for all 125 chunks)
```

---

### Frame 65+: All Chunks Loaded

**What happens:**
1. All pending_chunks processed
2. pending_chunks_idx >= pending_chunks.size()
3. _process() no longer loads new chunks
4. Only runs _update_chunk_visibility() and _collect_stats()

**What you see:**
- Complete 5×5×5 cube structure
- Each chunk is 0.4m (16 inches) on a side
- Total structure: 2m × 2m × 2m
- Light gray color with metallic sheen
- Proper lighting and shadows
- Smooth surfaces (marching cubes output)

**Console becomes quiet:**
- No more loading messages
- FPS count stable (60+ on modern hardware)

---

## Destruction Testing (Optional)

**When you press SPACEBAR:**

1. Get camera position
2. Calculate destruction point 1 meter in front of camera
3. Call `voxel_world.destroy_voxels_sphere(center, radius=0.5)`
4. This broadcasts to all active chunks
5. Each chunk calculates intersection with sphere
6. Voxels inside sphere are destroyed
7. Chunk marks itself as `is_dirty = true`
8. Next frame: `_regenerate_mesh()` runs
9. Mesh updates to show the crater

**Visual result:**
- Sphere-shaped cavity appears in the structure
- Smooth crater surface
- Piece of the cube is now hollow

---

## Performance Profile

### Memory Usage (Typical)
- Octrees: ~2-5 MB
- Meshes: ~1-2 MB
- Materials: <100 KB
- Scene tree: ~500 KB
- **Total: ~5-10 MB**

### CPU Time (Per Frame)
- Chunk loading: 0.5-2ms
- Mesh rendering: <1ms per chunk
- Physics simulation: <1ms (if enabled)
- Update stats: <1ms
- **Total: 1-5ms (120-1000 FPS capable)**

### GPU Time (Per Frame)
- Mesh rendering: <1ms for ~125 chunks
- Material shading: <1ms
- **Total: <2ms (500+ FPS capable)**

### Full Initial Load (All 125 chunks)
- Time: ~1-2 seconds
- Peak memory: ~50MB
- Peak CPU usage: 10-20%

---

## Spatial Layout

```
Camera Position: (0.2, 0.2, 0.4)
Looking at: (0, 0, 0)

Chunk Grid (X × Y × Z):
  From: (-2, -2, -2) × 0.4 = (-0.8, -0.8, -0.8)
  To:   (2, 2, 2) × 0.4 = (0.8, 0.8, 0.8)
  Size: 1.6m × 1.6m × 1.6m

Camera relative to grid:
  (0.2, 0.2, 0.4) is inside chunk (0, 0, 1)
  Looking toward chunk (0, 0, 0) - directly ahead

Chunk (0,0,0):
  World position: (0, 0, 0)
  Size: 0.4m × 0.4m × 0.4m
  This is the most visible chunk
```

---

## Debugging Breakpoints

If something goes wrong, check these points:

### 1. Did Camera Initialize?
```
Expected: ✅ Camera created at: (0.2, 0.2, 0.4)
If missing: Scene initialization failed
```

### 2. Did Chunks Queue?
```
Expected: 📦 Queued 125 chunks for loading
If missing: _ready() not called on VoxelWorld
```

### 3. Did First Chunk Load?
```
Expected: 📦 Loaded chunk: Chunk_-2_-2_-2 at world pos (-0.8, -0.8, -0.8)
If missing: _process() not running or _load_chunk() failed
```

### 4. Did Mesh Generate?
```
Expected: ✅ Chunk (-2,-2,-2) generated mesh: 24 vertices, 1 surfaces
If missing: Marching Cubes algorithm failed or octree empty
```

### 5. Do You See Anything?
```
Expected: Gray cube structure visible
If gray screen: Chunks far from camera, or mesh not rendering, or material missing
If black screen: Material issue, lighting issue, or backface culling
If crash: Script error, likely in octree or marching cubes
```

---

## Success Criteria

✅ **You'll know it's working when:**

1. Console shows initialization messages (all 4 checkmarks above)
2. Console shows "Loaded chunk" and "generated mesh" messages
3. Gray geometry appears in viewport within ~3-5 seconds
4. Structure grows progressively
5. After ~60 frames (1 second), you see complete cube
6. FPS counter shows 60+
7. No red error messages in console

✅ **Press SPACEBAR to confirm destruction:**

1. You'll see a crater appear where you're looking
2. Console shows "Destroyed: X voxels"
3. Structure updates in real-time

---

**Expected Playtime to Full Visibility: 1-2 seconds**
**Expected FPS: 60+ on any modern GPU**
**Expected Memory: 10-20 MB**

