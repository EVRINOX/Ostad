# OSTAD design system

## Art direction
Optimized realistic: plausible Bangladeshi architecture, recognizable transport silhouettes, weathered materials, muted concrete, brick, asphalt, galvanized metal and green CNG paint; realistic proportions, natural daylight and haze. Prototype meshes are temporary.

## Interface
Landscape orientation; HUD occupies corners, leaving the driving view clear. 
- Ink: #14221F, primary overlay/panel.
- Paper: #F4F1E7, readable high-contrast text.
- Green: #26734F, identity and vehicle accents.
- Lime: #C7D65D, active driving input.
- Use clear text, 12 px visual corner radius, 18 px outer inset, large drive controls.
- Use touch actions that allow steering and acceleration together.
- Use consistent km/h, km and BDT units; show balance and garage obligation distinctly.
- Bangla-first localization planned; validate font shaping and glyph coverage on Android before release.

## Performance
Start with Compatibility renderer. Keep PBR materials simple, use shared materials, no expensive real-time reflections. Replace procedural placeholders with measured, atlas-textured original/appropriately licensed models and LOD meshes. Limit dynamic shadows and verify draw calls and frame times on physical low-end Android devices; the initial scene is not a performance benchmark.
