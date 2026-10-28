# Your blank terrain scene

**Restart Godot once** after this setup, so the new Terrain3D native extension and editor tools load. Save your current work before closing the editor.

1. Open **FileSystem → scenes → maps → blank_terrain.tscn**.
2. In the Scene tree, select **Terrain**. Its sculpting tools appear beside the 3D viewport, and its textures appear in the Terrain3D asset dock.
3. Choose **Raise** or **Lower**, set a brush size/strength, and drag on the ground. Start with a modest strength. **Smooth** softens the hills; **Height** makes an area level.
4. To mark roads, choose **Paint Texture**, select **Path** in the Terrain3D texture list, and paint onto the ground. **Ground** paints the original surface back.
5. Press **Ctrl+S** to save your map and terrain data.
6. Press **F6** to walk this scene: WASD moves, mouse aims, Space jumps, and Esc releases/captures the mouse. **F8** stops the preview and returns you to editing.

This starts as a flat **256 × 256 metre** area, centered on the origin. It contains four 128 m regions, full-area collision, neutral lighting, two simple painting materials, an empty Buildings group, and a Spawn marker. No roads, hills, buildings, traps or enemy routes have been prebuilt.

The character is created only when you run the scene, keeping the editor clear. Move **Spawn** to choose where the F6 preview starts. The preview places the character above the terrain at that location. Use **Buildings** for houses dragged from `scenes/buildings`.

**F5** continues to run the existing co-op game and Relic Hollow. **F6** is a local terrain-editing walkthrough; this blank scene is not yet wired into a defense round. Once the layout is ready, we can connect its relic, routes and co-op spawn points.

## Saving and adding space

The Terrain node uses `terrain/blank/data` for its region files. Keep that folder with the scene; sculpting edits live in those files. Material settings and the paint list are saved beside it as `terrain_material.tres` and `terrain_assets.tres`. They are dedicated to this map.

Select the Terrain3D **Add Region** tool to add more ground outside the starting square. The terrain material hides ground outside allocated regions, so visible terrain always corresponds to actual editable data. Use the Region tools carefully: removing a region removes that region's terrain data.

The full terrain has collision across all allocated regions. This supports the eventual co-op map even when players are far apart. The walk preview uses Full / Game collision; the editor scene uses Full / Editor so collision can be inspected while authoring.

## Plugin

Terrain3D **1.0.2-stable**, from TokisanGames, is installed under `addons/terrain_3d` and enabled in Project Settings → Plugins. Its MIT license is included there. If the toolbar is missing after restarting, check that Terrain3D is enabled and that the **Terrain** node is selected.

Official reference: [Terrain3D editor tools](https://terrain3d.readthedocs.io/en/stable/docs/user_interface.html).
