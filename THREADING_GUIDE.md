# Multi-Threaded Mesh Generation (6-Thread Pool)

## What Changed

### Thread Pool Configuration
- **MAX_MESH_THREADS = 6** - Can use up to 6 threads simultaneously
- **Per-chunk threads** - Each chunk spawns threads for its mesh generation
- **Array-based tracking** - `mesh_generation_threads` array safely manages thread lifecycle

### Architecture
```
Main Thread (60 FPS)
├─ Check completed threads
├─ Collect mesh results
├─ Apply meshes to scene
└─ Spawn new threads if chunk dirty

Background Threads (up to 6)
├─ Thread 1: Generate mesh for Chunk A
├─ Thread 2: Generate mesh for Chunk B
├─ Thread 3: Generate mesh for Chunk C
├─ Thread 4: Generate mesh for Chunk D
├─ Thread 5: Generate mesh for Chunk E
└─ Thread 6: Generate mesh for Chunk F
```

### Thread Safety
✅ **Safe because:**
- Each thread only reads from its own octree (no concurrent writes)
- Mesh generation is pure function (no side effects)
- Results collected on main thread only
- No mutex/lock contention

### Performance Monitor Updates
Now shows:
- **Available CPUs**: Your system's core count
- **Active Mesh Threads**: Current threads running (e.g., "3/6")
- **Chunk Gen Progress**: How many chunks being processed vs total

Example display:
```
═══ THREADS ═══
Available CPUs: 8
Active Mesh Threads: 4/6
Chunk Gen Progress: 4/8
```

## Expected Performance Gains

| Scenario | Threads | Speedup |
|----------|---------|---------|
| 1 chunk | 1 | 1x (baseline) |
| 4 chunks | 4 | ~3.5x |
| 8 chunks | 6 | ~5.5x |

**Maximum throughput**: Generate up to **6 mesh chunks per frame** instead of 1

## How to Adjust

To increase thread count, edit in `voxel_chunk.gd`:
```gdscript
const MAX_MESH_THREADS = 6  # Change this number (limited by CPU cores)
```

Recommended values:
- Quad-core CPU: 4 threads
- 6-core CPU: 6 threads  
- 8-core CPU: 8 threads
- 12+ core CPU: 8 threads (diminishing returns)
