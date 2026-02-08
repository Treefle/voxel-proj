# Texture System Documentation

## Overview
The voxel engine now supports block textures with automatic UV coordinate generation. Each block type (STONE, GRASS, DIRT) has an associated texture that's automatically applied to all faces.

## Architecture

### Components

1. **TextureManager** (`src/rendering/texture_manager.gd`)
   - Handles texture-to-block-type mapping
   - Provides UV rectangle calculations for texture atlases
   - Manages fallback colors when textures unavailable
   - Creates materials with texture support

2. **TextureGenerator** (`src/rendering/texture_generator.gd`)
   - Procedurally generates textures for each block type
   - Creates simple noise-based textures at runtime
   - Saves textures to `user://textures/` directory
   - Supports custom texture sizes

3. **TextureBootstrap** (`src/rendering/texture_bootstrap.gd`)
   - Initializes textures on project startup
   - Generates textures if they don't exist
   - Can regenerate textures for testing/development

### Block Type Texture Mapping

```
Block Type     | Texture         | Fallback Color
---------------|-----------------|------------------
0 (AIR)        | None            | Transparent
1 (STONE)      | stone.png       | Gray (0.5, 0.5, 0.5)
2 (GRASS)      | grass.png       | Green (0.2, 0.8, 0.2)
3 (DIRT)       | dirt.png        | Brown (0.6, 0.5, 0.3)
```

## Usage

### Setup
1. The texture system initializes automatically when the project runs
2. TextureBootstrap generates procedural textures if they don't exist
3. Textures are stored in `user://textures/` directory

### In Code

**Getting a material for a block type:**
```gdscript
var texture_manager = TextureManager.new()
var grass_material = texture_manager.create_block_material(2)  # GRASS
```

**Getting UV coordinates for a block:**
```gdscript
var uv_rect = texture_manager.get_block_uv_rect(2)  # Returns Vector4(u_min, v_min, u_max, v_max)
```

**Getting fallback color:**
```gdscript
var grass_color = texture_manager.get_block_color(2)  # Returns green Color
```

## Texture Atlas System

The system uses a grid-based texture atlas:
- Each block type occupies one tile in a 4x4 atlas grid
- UV coordinates are automatically calculated based on block type ID
- Supports up to 16 different block types

### Custom Textures

To use custom textures instead of procedural ones:

1. Place your texture files in `user://textures/` with these names:
   - `stone.png` (STONE blocks)
   - `grass.png` (GRASS blocks)
   - `dirt.png` (DIRT blocks)

2. The TextureManager will automatically use your custom textures if they exist

## Extending the System

### Adding a New Block Type

1. Add to `VoxelType` enum in `voxel_data.gd`:
```gdscript
enum VoxelType {
    AIR = 0,
    STONE = 1,
    GRASS = 2,
    DIRT = 3,
    SAND = 4,  # New type
}
```

2. Add to TextureManager's `_init_default_textures()`:
```gdscript
block_colors[4] = Color(0.9, 0.8, 0.1, 1.0)  # Sand yellow
block_textures[4] = "user://textures/sand.png"
```

3. Add generator function to TextureGenerator:
```gdscript
@staticmethod
func generate_sand_texture(size: int = 512) -> Image:
    # Implementation here
```

4. Add to TextureBootstrap's texture generation list

### Using an Existing Texture File

Instead of procedural generation, you can reference existing texture files:

```gdscript
# In TextureManager._init_default_textures()
block_textures[4] = "res://assets/textures/custom_sand.png"
```

## Performance Notes

- Textures are loaded on-demand when materials are created
- Each block type uses the same texture across all faces (can be extended for per-face textures)
- Procedural texture generation is fast (~50ms for 512x512 image)
- Textures are cached in material instances for reuse

## Customization Options

### Change Materiel Properties

Edit the `create_block_material()` function in TextureManager to adjust:
- `metallic`: Surface metallic value (0.0-1.0)
- `metallic_specular`: Specular highlight strength
- `shading_mode`: PER_PIXEL for better detail
- `cull_mode`: Back-face culling behavior

### Change Texture Generation

Modify TextureGenerator functions to:
- Adjust base colors
- Change noise amount
- Add patterns or details
- Support different texture sizes

### Regenerate Textures at Runtime

```gdscript
var bootstrap = TextureBootstrap.new()
bootstrap.regenerate_all_textures()
```

## Troubleshooting

**Textures not showing?**
- Check `user://textures/` directory for generated texture files
- Ensure block type has a valid entry in TextureManager
- Check material assignment in batch_renderer.gd

**Textures look wrong?**
- Verify UV coordinates are being generated in marching_cubes.gd
- Check that mesh includes ARRAY_TEX_UV channel
- Ensure material has shading_mode set to PER_PIXEL

**Performance issues?**
- Reduce texture size (default 512x512)
- Use pre-baked textures instead of procedural
- Enable texture caching in materials

## Future Enhancements

- [ ] Texture atlasing for multiple textures per block type
- [ ] Per-face texture assignment (different texture per voxel face)
- [ ] Normal map support for better lighting
- [ ] Procedural terrain-based texture variation
- [ ] Dynamic texture updates for destruction/building
