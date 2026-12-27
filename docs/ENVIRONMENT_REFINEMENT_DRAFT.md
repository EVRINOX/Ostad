# OSTAD environment refinement — local review draft
Base: `gpt-gen` commit `b27cc71b9cf08a600372496156ccca9cce7aa3b8`.
No GitHub write or push was performed for this draft.

## Changes
- Keep the map's source positions and widths in meters. Derive directional lane
  capacity once from width, explicit lane tag where feasible, and curb/parapet
  margin; markings and traffic share the calculation. Two-way roads use
  symmetric lane allocation when directional tags are unavailable. Travel lanes are capped at 3.55 m and spare corridor is shoulder. Reject
  vehicles that cannot fit their lane, including when choosing future edges. The actual imported CNG, hatchback and Dhaka bus AABBs measured 1.352×1.706×2.646 m, 1.849×1.510×3.731 m and 2.920×3.499×11.347 m (width×height×length). The measured wider visual envelopes, including mirrors, govern route/lane fit without changing original meshes or body collision dimensions.
- Preserve physical dimensions of original vehicle models. Scale decorative
  model collision/placement envelopes consistently with their render scale.
  Tea shop retains its roomy site selection but reserves its actual visual size.
- Prevent coplanar crossing ribbons from fighting through a sub-centimetre
  per-way render depth offset. Thin the raised paint. Add chamfered bridge
  profiles, tapered octagonal piers, soffit, expansion seals, and sparse,
  batch-built lamp poles; collision still follows visible parapet.
- Move bank/office sign in front of fins and break the office fins at sign level.
  Add a canopy, door handles, window transoms, shutter ribs, and near-range
  product shelves, varied faceted fruit, fish and package fronts sampled from the existing atlas. Preserve the photographic backdrop and distant original LOD.
- Do not change OSM survey dimensions to force vehicles into a road; lane-fit
  filtering is an approximation where asymmetric/directional lane tags are
  absent. Existing building appearance and illustrative infill remain approximate.

## Validation and limitations
Focused Godot 4.8 tests: local environment import/geometry, physical placement,
bridge/height/traffic lane agreement and narrow-lane vehicle fit. All use the
isolated fixture with the actual local assets; the full city map and unrelated
assets were unavailable locally. Preview scenes use source-generated geometry,
actual repository textures, and three existing unscaled traffic model meshes.
They are synthetic layouts rendered in Blender with approximate materials and
daylight, not live full-game screenshots. No mobile FPS or zero-bug claim.
Full-map routing, street layout, collision and target-device frame-time testing
remain required before merging/pushing.
