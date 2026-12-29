# OSTAD — vegetation diversity, covered median and lighting

Base: gpt-gen commit 3e3f466b99c1a078fc86acdd4148cbea50606ae5, verified after the arterial/structure/foliage push. V4 changes were locally reviewed and approved by the owner for the gpt-gen branch.

## Vegetation
- Six pooled silhouette families: broad, umbrella, column, palm, asymmetric leaning and layered. Near and far crowns have distinct geometry; ordinary street trees use deterministic local variation in silhouette, scale, rotation and hue. The pre-existing global 150-tree limit and reduced low-graphics population are unchanged. Two extra shape families add a maximum of six MultiMesh batches; actual draw calls depend on visibility.
- The provided gdTree3D textures remain attributed under the verified upstream MIT license. Do not integrate native binaries.
- Street scenery rejects trees under a genuinely elevated bridge footprint; sparse, shorter shrubs replace repeated under-deck rows.

## Covered ground
- RoadNetwork checks the actual bridge footprint and minimum 3 m lift, including longitudinal ends. A shaded median uses existing dust, paving and drain materials for a dusty verge, narrow concrete service strip, scattered flush covers and irregular repairs. Exposed medians retain their planting.
- No additional colliders, physical obstacles, textures or shadow-casting lights. Reuses existing mesh surfaces; extra small planar quads and spatial queries require device profiling.

## Lighting
- Adjust four-part day cycle toward warmer direct sun, softer sky colours, less flat noon ambient fill, and mild additional atmospheric haze; maintain night fill. No SSAO, volumetric lighting, new lights, or renderer changes. Existing low graphics shadow policy remains.

## Tests and limitations
- Focused arterial_vegetation_test.gd passes source/road fit, bridge footprint and end bounds, sunny versus shaded median surface, six crown batches and mesh budgets, and noon light parameters.
- premium_environment_test.gd passes grade separation, bridge/deck/height continuity and lane fit.
- Actual main scene screenshots from selected Dhaka tiles, stationary camera and CPU OpenGL Compatibility renderer. The local fixture lacks full city data, one traffic texture (finish_march.jpg) and audio. Full map playthrough, mobile export, full regression, actual Android frame time and RAM remain unverified. Ground and vegetation are stylized real-time approximations, not photorealism.
