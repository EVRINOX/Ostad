# OSTAD design system

## Art direction
Optimized realistic: plausible Bangladeshi architecture, recognizable transport silhouettes, weathered materials, muted concrete, brick, asphalt, galvanized metal and green CNG paint; realistic proportions, natural daylight and haze. Legacy scripted prototype vehicles and traffic are prohibited in a release. Use human-authored, commercially licensed vehicle meshes and source-controlled provenance. Never imitate another game's UI or assets.

## Interface
Landscape orientation; compact corner instrument and action icons leave the driving view clear. Garage and settings use dismissible panels, with transient feedback and optional hidden HUD. Use distinct icon silhouettes rather than labels for continuous controls. 
- Ink: #14221F, primary overlay/panel.
- Paper: #F4F1E7, readable high-contrast text.
- Green: #26734F, identity and vehicle accents.
- Lime: #C7D65D, active driving input.
- Use clear text, 12 px visual corner radius, 18 px outer inset, large drive controls.
- Use touch actions that allow steering and acceleration together.
- Use consistent km/h, km and BDT units; show balance and garage obligation distinctly.
- Bangla-first localization planned; validate font shaping and glyph coverage on Android before release.

## Performance
Start with Compatibility renderer. Keep PBR materials simple, use shared materials, no expensive real-time reflections. Use owner-supplied/appropriately licensed artist assets, measured mesh reductions and LODs; do not substitute generated vehicles. Limit dynamic shadows and verify draw calls and frame times on physical low-end Android devices; the initial scene is not a performance benchmark.

## Pilot visuals
The real Dhaka pilot uses mapped building footprints, estimated or tagged heights, shared asphalt, concrete facade, rooftop and ground textures (four 256×256 RGB maps), subtle lane markings on wider mapped roads, natural diffuse daylight and a short-range directional shadow. Lane markings, facades, ground and roof appearance are illustrative, not survey data. Legacy development-only models are scripted beveled Blender meshes: 4,084–6,356 triangles per vehicle and 8–9 material slots.

Balanced uses short-range shadows, 350 m camera distance, full 3D resolution and up to 8 local traffic vehicles. Low is an optional performance mode: no dynamic shadows, 240 m camera distance, 75% 3D resolution and up to 4 NPC vehicles. UI remains full resolution. A procedural daylight sky, textured batched roads and building meshes, indexed meshes, and 25 m terrain grids avoid expensive reflections or per-building materials. Traffic pools up to eight artist vehicle instances: lightweight CNG mesh plus palette-textured bus on wide roads. The player CNG uses a two-material texture atlas and the truck retains the supplied textured surfaces. Four posed static passenger variants and one bounded shelter per region add visual context. Roadside planting and street lamps share four bounded instanced meshes. Generic storefront textures, shoulder paving and a small contact shadow add context; they are illustrative, not surveyed.

Historical 0.2 geometry measurements at the bundled initial spawns (excludes player, traffic and HUD):

| Region | Loaded tiles | Static mesh batches | Triangles | Indexed vertices |
|---|---:|---:|---:|---:|
| Dhaka | 9 | 45 | 8,429 | 12,354 |
| Padma Bridge | 9 | 27 | 35,563 | 25,410 |
| Chattogram | 9 | 44 | 49,735 | 81,716 |

Bridge supports/rails, water cells and visual building details are simplified. These are geometry budgets, not measured FPS, RAM or photorealism. Profile on physical Android devices before changing budgets.

## 0.5 realism pass
Shared daylight sky and sun in all three regions, sky-based ambient/reflected light, 60 m directional shadows in Balanced, real CC0 asphalt albedo/normal maps and paving, raised illustrative curbs, and improved generic weathered window modules. Foliage remains a stylized bounded MultiMesh (maximum 36 trees, five crown lobes per tree); no new vehicle models were generated. The road normal is a texture, not physical road displacement. The north-up minimap shows actual currently loaded road segments and the next stop (not turn-by-turn routing), redraws at about 6.7 Hz, and hides with compact instruments when a modal or Hidden HUD is selected. Physics uses a bounded bicycle-style yaw model, reverse braking interlock, actual odometer displacement, terrain-conforming visual pitch/roll and deck discontinuity rejection. The collision hull stays upright for stability. No claim of photorealism or device FPS.
