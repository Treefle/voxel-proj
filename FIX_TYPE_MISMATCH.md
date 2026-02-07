# Fix: Type Mismatch - MarchingCubes vs GreedyMesher

## Problem

The engine failed to load voxel_chunk.gd with a parse error:

```
E 0:00:00:781   GDScript::reload: Parse Error: Value of type "GreedyMesher" cannot be assigned to a variable of type "MarchingCubes".
  <GDScript Source>voxel_chunk.gd:66 @ GDScript::reload()
```

The code was trying to assign a `GreedyMesher` instance to a variable typed as `MarchingCubes`.

## Root Cause

During the transition from `MarchingCubes` to `GreedyMesher` for mesh generation, the variable type declaration wasn't updated to match the new implementation.

**Before:**
```gdscript
var marching_cubes: MarchingCubes = null  # Wrong type!
...
marching_cubes = GreedyMesher.new()  # Type mismatch!
```

GDScript's static typing caught this error.

## Solution

Changed the variable type declaration to match the actual usage:

**After:**
```gdscript
var marching_cubes: GreedyMesher = null  # Correct type
...
marching_cubes = GreedyMesher.new()  # ✅ Types match
```

## Files Modified

- `src/voxel/voxel_chunk.gd` - Line 31: Changed type from `MarchingCubes` to `GreedyMesher`

## Compilation Result

✅ No errors - voxel_chunk.gd now loads successfully

## Note

The variable is still named `marching_cubes` for backward compatibility and clarity (it represents the mesh generation algorithm regardless of implementation). This is fine - the important part is that the type matches the actual object being assigned.

If desired, the variable could be renamed to `greedy_mesher` for semantic clarity, but this is not necessary for functionality.
