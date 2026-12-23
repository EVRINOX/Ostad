# OSTAD — game vision and production direction (December 2026)

## Player promise
An original open-world Bangladesh transport simulator, not a recreation of another game's city, characters, UI, or assets. Recognizable places, a lived-in street at driver eye level, and the responsibility of earning a living by driving: rent a CNG/bus/pickup, collect people, travel to a real destination, manage vehicle condition and charge, pay the garage. The player should recognize Dhaka without looking at a label.

## Research before implementation
- [GDC: Building an Open-World Game Without Hiring an Army](https://gdcvault.com/play/1012448/Building-an-Open-World-Game) and [Procedural and Automation Techniques for Design and Production](https://gdcvault.com/play/1022216/Procedural-and-Automation-Techniques-for): open-world production depends on art direction, scalable authored modules, placement rules, and review, rather than simply extruding a map. Use original Bangladesh-specific designs, not existing game assets or levels.
- [JICA Data Collection Survey on Urban Transportation in Dhaka](https://openjicareport.jica.go.jp/pdf/12396149.pdf): mixed modes, roadside activity, traffic enforcement/manual traffic management, congested intersections and pedestrian movement are essential to the experience. Real street references should inform rickshaws, locally painted signs, storefronts, vendors, curb occupation, cables, and density.
- [Godot 3D optimization](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html), [visibility ranges](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html), and [MultiMesh](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html): limit active actors, batch geometry/materials, isolate detail, stream bounded world chunks. Do not claim actual frame rates without profiling on Android.
- [OpenStreetMap](https://www.openstreetmap.org/copyright) gives footprints, roads, names, some POIs and traffic controls; it is not a photogrammetry dataset. Untagged heights, facade appearance, missing rickshaws, NPC behavior and signal timing must be acknowledged as approximations.
- [Poly Haven](https://polyhaven.com/license) supplies CC0 photo-based surface materials; owner-supplied licensed artist models are the source for vehicles and pedestrian meshes. [Freesound](https://freesound.org/) supplies recorded/foley audio subject to its individual licenses.

## Art direction and gameplay
Warm, slightly hazy Bangladesh daylight with grounded proportions, weathered concrete, masonry, metal shutters, recognizable signage in Bangla, clear street silhouettes; no copied game designs, no generative vehicle or human meshes. Authenticity requires separately licensed photo or surveyed art for landmark storefronts, rickshaws, trees, police uniforms, real utility poles, vendor carts and shop contents. Generic photo-textured walls and authored panes are interim architectural modules, not exact building scans. Artist review and actual street comparisons are required.
- The road corridor must be clear of building walls and physics: derive clearance from the exact rendered road widths, including neighboring tiles; retain original map IDs and store adjustments separately.
- Sidewalk actors walk within clear segments, yield to approaching player, and have looped idle/walk models. Traffic respects mapped junction signals (simulated timing) and follows left-hand driving. Police appearances are simulated, not factual police-post locations.
- Impact response requires energy-dependent sound, chassis/camera feedback, vehicle condition and another driver's reaction; full body deformation and rigid-body crash physics are not in this milestone.
- Keep controls icon-led; only show information useful to the current job and no forced overlays. Maintain rental, route, charge, passenger and garage flows.

## Milestones and acceptance
1. Data correctness: actual Dhaka extent unchanged, clearance overlays tested, original OSM geometry preserved.
2. Streets: moving people, density limited by graphics profile, signal stopping behavior, visible simulated traffic wardens, impact feedback, existing rental/playability intact.
3. Visual acceptance: artist-authored Dhaka street tiles, varied shops in Bengali, real street reference comparison at Nilkhet, Mirpur, Farmgate, Uttara and Motijheel; hand/model photo assets, not procedural lookalikes.
4. City-scale production: robust junction routing, pedestrian crossings and avoidance, rickshaw/motorbike/bus variety, animated metro/trains, vehicle wear, improved audio/missions, quality options and device field tests.
5. Nationwide: supplier pipeline for adjacent map packages, continuous region transitions, verified road geometry/terrain, curated landmarks and districts. Ship tested map packages incrementally rather than claim full country coverage from a national index.

Performance target (not measured): 30 FPS sustained on entry-level supported Android, stable memory while driving several kilometers, scalable 3D resolution, local pools and no streaming freeze; measure actual frame time, CPU/GPU and peak RAM on-device. The current release is a development milestone, not zero-bug or photorealistic. Quality must be checked by playing, not just screenshots or unit tests.
