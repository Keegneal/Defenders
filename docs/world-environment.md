# Violet courtyard environment

Open `scenes/maps/conwy_village.tscn` and select **Lighting → WorldEnvironment**. Its Environment references `environments/cursed_courtyard.tres`, shared by the level in the editor and the running game.

- **Sky → Sky Material → Shader Parameters:** Cloud Color, Rift Color, Night Color, Horizon Color, Sky Brightness, Cloud Coverage, and Drift Speed. Lower coverage fills more of the sky with clouds. Set Drift Speed to zero for a still sky.
- **Fog:** Density, Height, Height Density, and Light Color control the restrained purple haze. This pass uses regular distance/height fog and does not require volumetric fog.
- **Ambient Light:** Color and Energy control visibility in shadow. The sky uses separate lighting so purple clouds do not wash out the whole scene.
- **Glow:** Intensity and HDR Threshold control the halo around emissive objects.
- **SSAO:** provides contact shading under objects and at wall edges; disable it for a cheaper preset.

Select **Lighting → Moonlight** for the cool key light. The four lights under **Torches** provide warmer orange pools with shadows. Their FlamePlaceholder blocks expose **Emission Energy**, which survives the greybox tool updating their geometry.

The seamless cloud texture is generated from FastNoiseLite; there is no downloaded sky artwork or external image dependency. The shader uses a few texture samples per pixel and a constant low-cost radiance pass. Sky reflections are disabled for this rough greybox environment. Clouds animate in the editor and at runtime.

This is an atmosphere pass over the existing greybox. Geometry, routes, collision, player spawns, blue-core gameplay, and network logic are unchanged. Press **F5** to see it in the full game.
