# Original mobile surface textures

Four deterministic, tileable 256×256 RGB maps: asphalt aggregate, concrete rooftop, generic concrete facade/window module and grass/soil. They are procedural art, not photographs or exact real building appearances. Regenerate with `python3 tools/build_surface_textures.py`. No external dependencies. Import mipmaps, use linear filtering, and reuse the same material per world layer.

## 0.5 street materials
- `road_albedo.jpg` and `road_normal.jpg`: Asphalt 02 (Rob Tuytel, Poly Haven, CC0), downsampled to 512px.
- `paving_albedo.jpg`: Concrete Pavement (Charlotte Baglioni, Poly Haven, CC0), 512px.
- `facade.png`: original generic window module composited over the CC0 Concrete texture by Rob Tuytel, 256px. Rebuild with `tools/build_facade.py` and the Poly Haven diffuse map. The original 256px procedural asphalt stays for the developer-only synthetic scene.
All road/pavement textures have mipmaps; the road normal uses OpenGL orientation. Source links in `assets/ATTRIBUTION.txt`. No photographed building or road location is implied by these generic surfaces.

## 0.8 street and facade sheets
`tools/build_street_materials.py SOURCE_DIR` derives `road_albedo/road_normal` (cracks removed so they no longer repeat), `ground_dust`, `kerb_paint`, `wall_plaster`, `facade_plaster/brick/office`, `shop_bays` and `leaves` from the CC0 Poly Haven photographs listed above. SOURCE_DIR must hold the 0.7 versions of the JPGs, e.g. extracted from commit 58e36fd. Windows, shop interiors, kerb paint and leaves are drawn at real dimensions; shop signs name generic trades only, never real businesses.

## 0.15 lanes
`tools/build_lane_art.py` draws `lane_concrete`, `drain` and `posters` from noise and the bundled Bangla font. All poster texts are invented; no real person, number or business appears.
