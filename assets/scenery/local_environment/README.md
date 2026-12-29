# Local environment pack – Vol. 02

Original modular exterior assets designed for OSTAD. Facades are photograph-style
generated artwork projected onto simplified geometry, rather than scanned shops.
No particular premises, business names, footbridge or OSM building is represented.

- Each model has 3 GLB LODs (near 35 m, mid 35–90 m, far beyond 90 m), one mesh
  surface, one 2048×2048 shared image; VRAM compression and mipmaps are enabled.
- The current map uses up to 5 new non-tea replacements within the existing
  7-replacement limit per tile; tea stalls retain the existing spacing and
  conservative collision reservation.
- Footbridge placement is conditional: no bridge on a busy or too-wide road,
  around other roads, elevated road/rail, occupied ground, water or uneven
  ground. The simplified collider contains the elevated deck, pillars and
  stair ramps. The road itself is not reserved as a solid footprint.
- The library contains all ten collision meshes for future use. Shops use
  WorldStream's existing exterior wall/barrier collider, not two colliders.
- Existing shop and landmark assets remain available. No geographical data,
  data IDs, gameplay routes, traffic, charging yards or public map sources
  have been replaced.
- `asset_manifest.json` lists the authored polygon counts, dimensions and bounds.
  Generated texture artwork and generator source are kept in the owner's
  separate full Vol. 02 asset archive.
- Run `godot --headless --path . --script res://tests/local_environment_test.gd`
  after import; run `bash tools/check.sh` for whole-game regressions.
  Actual Android FPS, bridge traversal, scene composition and visual quality
  still need device/playtest validation.

### Architectural detail pass

At driving distance (<90 m), the original illustrative shells retain the shared
atlas but receive cached, depth-bearing commercial facades: masonry, projecting
columns, separate opaque reflective glazing, metal frames, shutter ribs, and
framed signs with fitted extruded letters. The lettering identifies generic
building types rather than claiming a specific real business. The original
authored LODs remain visible at distance. Other mapped POI signs retain their
existing names but use fitted physical boards rather than oversized flat labels.

The additional facade uses up to three shared-material surfaces per model; text
and facade meshes are cached and do not cast extra dynamic shadows. No new
large texture atlas was added. Glass uses an approximate sky reflection, not
ray-traced reflection or a detailed interior. Nearby and distant appearance
can differ at the 90 m switch.

Flyover changes close the slab underside, align parapets at mitered road
connections, use the visible barrier height for collision and prefer nearby
height-continuous decks across streaming boundaries.

Focused test coverage: `tests/local_environment_test.gd`,
`tests/local_environment_placement_test.gd`, and
`tests/premium_environment_test.gd`. Full-map driving, street-layout,
export and Android visual/performance acceptance must still be verified on the
complete project.
