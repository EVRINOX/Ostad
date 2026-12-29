# OSTAD — arterial scale, flyover and vegetation (local review)

Base: gpt-gen commit b27cc71b9cf08a600372496156ccca9cce7aa3b8; includes the preceding environment refinement draft. Prepared locally and approved by the owner for the gpt-gen branch.

## Road scale
- For non-bridge trunk, primary and secondary roads with explicit lane counts of two or more and nominal 3.1 m/lane inferred widths, derive a bounded runtime design width to support 3.4 m lanes plus clearance where feasible. Example total widths: 6.2 to 7.16 m, 9.3 to 10.56 m, and 12.4 to 13.96 m. Do not change surveyed/non-nominal widths, local streets, bridge deck dimensions, centerlines, or original map IDs and data.
- One design width is shared by mesh, traffic, collision and adjacent scenery/plot clearance. For a measured 2.92 m bus envelope including mirrors, a 3.4 m lane provides 0.48 m total lateral clearance. Original vehicle meshes are not resized. This policy is an illustrative bounded approximation, not a survey correction.
- Narrow decks use feasible lane capacity; the bridge structure is not widened. New corridor clearance is applied at runtime to the existing clearance overlay and illustrative infill. Benchmark this extra processing on Android.

## Structure and landscape
- Separate bridge structure into a shadow-casting batched mesh, retaining shared road geometry and collision. Existing lowest graphics mode can still disable sun shadows. New concrete treatment adds formwork seams, staining, chamfers, bearing seams and tapered rounded column geometry.
- Replace spherical-looking crowns with varied branch geometry and alpha-cut foliage cards textured from the supplied gdTree3D demo (twig.png, Branches1.png, bark.jpg). Use compressed mipmapped textures and near/far pooled MultiMesh batches. Near broadleaf crown geometry is bounded at 260 triangles in the focused test; far LOD is lower. Preserve the existing tree population budget. No native plugin dependency.
- The exact upstream revision has an MIT license and all three supplied texture Git hashes match upstream demo files. Attribution and the upstream license notice are included in assets/scenery/tree3d_source.

## Validation
- Godot 4.8 import and main script parse completed.
- PASS: tests/arterial_vegetation_test.gd (nominal widening, source preservation, local/bridge road retention, shared lane fit, corridor/plot clearance and bounded tree LOD).
- PASS: tests/premium_environment_test.gd (bridge mesh/height continuity, barrier, raised Bangla signage and lane fit).
- Native actual main scene rendered at 1280 x 720 using OpenGL Compatibility with CPU llvmpipe; screenshots taken at stationary controlled positions in Nilkhet and Moghbazar using selected Dhaka map shards. These are not Blender renders, AI images or a complete gameplay run. Tree detail and bridge structure use a free camera.
- Full street layout test was started but was not completed. Local fixture lacks the full city and some assets, including traffic/buses/finish_march.jpg and audio. Full regression, full-map driving, Android APK and target device FPS/RAM measurements remain pending. Visual limitations include repeated tree crown silhouettes, simple ground/grass appearance, and approximate building detail. Not release-ready.
