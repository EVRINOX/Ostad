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

## Pilot visuals
The real Dhaka pilot uses mapped building footprints, estimated or tagged heights, shared asphalt, concrete facade, rooftop and ground textures (four 256×256 RGB maps), subtle lane markings on wider mapped roads, natural diffuse daylight and a short-range directional shadow. Lane markings, facades, ground and roof appearance are illustrative, not survey data. Models are original beveled Blender meshes: 4,084–6,356 triangles per vehicle and 8–9 material slots.

Balanced uses short-range shadows, 350 m camera distance, full 3D resolution and up to 8 local traffic vehicles. Low is Android's default: no dynamic shadows, 240 m camera distance, 75% 3D resolution and up to 4 NPC vehicles. UI remains full resolution. A procedural daylight sky, textured batched roads and building meshes, indexed meshes, and 25 m terrain grids avoid expensive reflections or per-building materials. Traffic uses three shared MultiMesh batches, not full player-grade models.

Headless geometry measurements at the bundled initial spawns (excludes player, traffic and HUD):

| Region | Loaded tiles | Static mesh batches | Triangles | Indexed vertices |
|---|---:|---:|---:|---:|
| Dhaka | 9 | 45 | 8,429 | 12,354 |
| Padma Bridge | 9 | 27 | 35,563 | 25,410 |
| Chattogram | 9 | 44 | 49,735 | 81,716 |

Bridge supports/rails, water cells and visual building details are simplified. These are geometry budgets, not measured FPS, RAM or photorealism. Profile on physical Android devices before changing budgets.
