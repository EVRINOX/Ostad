# Dhaka authenticity and performance refinement (V6)
Base: gpt-gen cf402bff80418c8f225fb7a0e407b4c3b9bfd34f. Includes the local V5 road, water, median and naming changes in DHAKA_CORRIDOR_REVIEW.md.

## Changes and provenance
- Four existing, license-attributed local/coach bus models now have geometry-fitted wiper arms, blades and maintenance hatch handles. Offline tools/refine_bus_details.py adds precisely 192 triangles per model, about 18 KB, retaining the same body surface, wheel rig, UV atlas, dimensions, and existing asset license. Do not use the unlicensed simulator mod collection. Local_bus remains non-commercial only.
- Subtle bus-specific lower-panel road dust, roughness and rain staining reuse the livery shader without additional texture fetches. All city operators keep their authored paint. Full visible envelopes (mirrors included) govern traffic capacity for local buses and coaches, not just body collision width.
- Mapped or named POI buildings no longer inherit arbitrary generic photo-signs. Named uses come from contained POIs; conflicts leave the existing type. Real frontage geometry for commercial/civic structures uses existing near-only buffers: separate columns, sill/slab shadow lines, door glazing, frames, canopy and plinth; industrial frontages have actual shutter ribs. Limit upper-storey projections, retain facade shader details at distance. Not a surveyed or photo-scanned representation of specific buildings.
- Farmgate and Kakoli pedestrian spans were placed against source-backed approximate points and road clearance. Middle Badda and Shahbagh source locations did not resolve to a safe fit, so no bridge is fabricated there. No claim of full city crossing inventory.
- Original Hatirjheel OSM polygon, tiled across 33 tiles, and original bridge/road source records remain intact. Existing terrain-conforming water is an approximation, not a surveyed water level.

## Budget
- All seven actual map samples have zero median building-centroid intrusion. Loaded world triangles decreased in every sampled Dhaka site when compared with V4. Additional facade geometrical detail is batched and range-culled. Actual Android FPS, memory, and visual review remain pending.
- Do not misrepresent loaded mesh count as visible GPU triangles or as FPS.
- The old non-city 120,000 triangle target was already exceeded by Padma (137,835) and Chattogram (234,438) in V4. A diagnostic compared against the measured prior ceiling; the original test remains unchanged and the old design target remains unmet outside the Dhaka city scope. Current Padma is unchanged; Chattogram is 233,036. Dhaka's original 110,000 world-triangle and 185,000 near-detail targets remain intact.
- Synthetic queue test follows computed lane geometry and checks no position teleport rather than the stale 1.75 m offset. The synthetic bridge test explicitly supplies a mock site, and rejects nonexistent sites.
- Existing full vehicle test now compares actual selected model dimensions and checks bus shader glazing codes rather than the stale seven-bus count or obsolete dedicated glass code. It retains signal checks and verifies every city-bus livery exists.

## Outstanding validation — development branch only
- Real mapped names now use correctly shaped, lit Label3D glyphs on real 3D boards because some arbitrary Bengali names produced TextMesh convex decomposition errors; vetted local asset signs retain extruded lettering.
- Static local GLB LOD wrapper nodes are flattened without altering geometry, and spare traffic bodies have a global cap of 12. Node count fell from 2,557 to 2,382, still above the strict <2,300 threshold.
- Exact-source clean headless import, real corridor, bus geometry, local facade, mobile geometry and steering tests passed. Diagnostic Dhaka spawn world/near triangle counts were 98,482 / 180,950.
- Full regression is not green: vehicle lighting assertion, three failed flyover approaches, 15 mapped-route island barrier intersections out of 15,152 probes and performance scene nodes (2,382 vs <2,300 after the optimization). A speculative change to the median probe did not clear its intersections and was reverted. Published to the gpt-gen development branch at the owner’s explicit request despite outstanding test failures; not release-ready. The original regional triangle target also remains unmet.
