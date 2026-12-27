# Dhaka corridor correction (V5, local review)

Base: gpt-gen at cf402bff80418c8f225fb7a0e407b4c3b9bfd34f.

## Changes
- Keep original OSM centerlines, IDs, explicit/distinct widths and bridge decks. Increase nominal inferred multi-lane arterial widths: two 3.1 m lanes now share a 7.80 m corridor (3.72 m usable lanes); three share 11.45 m. AI uses identical lane geometry and checks visible bus envelope plus clearance. No arbitrary traffic or building rescaling.
- Exclude mapped and illustrative buildings from same-grade opposing-carriageway median reserves and water. Cut remaining overlaps against ground carriageway geometry. The underlying original data is unchanged. Infill remains illustrative.
- Honor ground-level mapped U-loop / U-turn connectors with a larger median opening. This does not invent missing connectors or legal U-turn restrictions. No arbitrary opening under an elevated ramp.
- Preserve OSM building names and types; assign specific use only from a matching contained POI; fabricated infill receives no mapped business identity. Avoid destructive name truncation and random apartment boards. Generic frontage is still an approximation, not a surveyed facade.
- Restore full source coverage of Hatirjheel OSM way 315929350, stored originally in 8_-14.json within tiles_019.bin. Clip the 458-vertex polygon into 33 independent 250 m tiles; summed clipped area 714,767.46 square metres. No inferred shoreline. Offline generator: tools/build_mapped_water_overlay.gd (verified identical output). Meshes follow terrain triangles slightly above ground (not a surveyed level-water surface). Prevent duplicate original polygon rendering and reject trees/buildings inside the recorded footprint.
- Footbridge sites are approximate source locations, not surveyed 3D models. Farmgate's published OSM crossing resolves to a road and passes support clearance checks; Middle Badda's published directory point does not resolve to a major carriageway within 26 m in the available map. Skip rather than place incorrectly. Reserve approaches before invented infill; use batched mesh and one collision body per crossing. 
- Retain existing local bus geometry, licensed liveries and traffic LOD; stop random paint override and guard missing texture loading. No replacement bus geometry or new third-party material is supplied.

## Tests / limitations
- Focused arterial_vegetation_test.gd, premium_environment_test.gd and dhaka_corridor_test.gd passed against Godot 4.8 with a partial actual-city fixture. Updated numeric assertions to new design widths.
- Actual city runtime: 9 tiles at each tested location. Rampura (2950,-3200): zero mapped-building centroids in median reserve. Hatirjheel (2000,-3500): 6 mapped-water meshes. Middle Badda (3803,-4995): 1 water mesh and no safe mapped footbridge. Farmgate (7,-2813): 1 pedestrian bridge. Zero mapped-building centroids in median reserve across all four sampled windows.
- Full city dataset, complete automated suite, complete route playthrough, packed export, Android FPS/RAM and visual acceptance not verified. Bus model geometry/appearance, exact building facades, all legal turning locations and additional mapped pedestrian crossings remain work to complete. 
