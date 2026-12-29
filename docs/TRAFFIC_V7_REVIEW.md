# V7 traffic-wheel, road collision and mobile performance review

Base development commit: c71f753d1a566a9ef54a2e37845d20adfed24a51 (gpt-gen).

## Wheel finish
- Refit the near rotating car/bus/truck/CNG wheels to each original artist pivot, radius and axial envelope with a cached 24-segment rounded tyre and recessed rim profile. At most 480 triangles per wheel, one shared surface, no new node or texture. Alloy and heavy steel hub styles, sidewall bead, tread grooves and lug/vent shading. Lug and vent details are shader shading, not individually modelled openings.
- Keep the imported combined distant model, original axle animation, tyre contact radius, and all asset attribution. The original rickshaw and motorbike spoked geometry is retained, with a shared texture-based finish and rubber tread shading; no solid disc replaces their spokes.
- Wheel finish is only applied to traffic; the player's separately licensed vehicle models are unchanged. The far LOD intentionally retains the artist geometry to avoid four-to-six distant draw calls.
- The headless test verifies 150 fitted wheels, retained spoke geometry, one material, 480-triangle cap, actual dimensions, old far LOD, CNG's three wheels and roadside collision. Device visual review and GPU performance remain unverified.

## Road and flyover collision
- The old `IslandBarrier` node combines medians, parapets and roadside solids; a collision with this node is not necessarily a median. The 15 V6 surface-route collisions came from low flyover ramp parapets, identified against the real road data.
- A low ramp sharing the swept centreline corridor of an adjacent mapped surface road now has a local parapet opening; high grade-separated spans retain their boundaries. Some mapped approaches overlap in projection and their real engineering cross-section is not surveyed, so this is a conservative playable approximation rather than a surveyed reconstruction.
- The three CNG climb failures were traced separately to rounded *surface median* walls projecting into the swept volume of low ramps. Limit the opening to actual near-ground mapped ramp overlap with the half-median width; never remove a median just because a high flyover crosses above it.
- New real regression probes cover the 17 previous surface positions and fifteen full-size CNG envelope checks on the three low-ramp obstructions, plus a synthetic grade-separation check.
- No collision masks disabled; ordinary islands and roadside trees remain solid.

## Vehicle lighting
- Use the same explicit per-instance shader index for body/glass travel (previous conflicting indices generated a Godot warning and incorrect glass reflection binding).
- Add daytime brake glow fallback for the Hino truck with no dedicated rear-lens surface. Keep actual left/right physical lens geometry, vehicle positions and livery.
- Correct the lighting regression test to inspect actual left/right vertices, front/rear lens surfaces and the shared-lens shader rather than manufacturing false dedicated UV indicator flags. It still exercises real turning signals and player indicators.

## Scene node budget
- One static roadside body has the same 150 trunk and 60 lamp collision shapes through shape owners, rather than 210 separate CollisionShape3D scene nodes. Shared cylinder shapes keep their original radius/height. Shape transform and disabled state are deferred to avoid physics query flushing; placement data are preserved immediately for pedestrians.
- The prior 2300-node strict threshold is unchanged. Final post-change run: 1774–2186 nodes; V6 last run peaked at 2382. Geometry and object counts for trees, lamps and traffic were not reduced. Device FPS and memory are not measured.

## Validation
- Clean project import, focused wheel/shape collision regression, vehicle lighting (368 turning samples, 0 incorrect signals), mobile scene node budget, streets (15,152 route probes, 0 blocked; islands and tree still solid), and focused low-ramp/grade separation regression passed in the relevant iterations.
- The focused physical CNG driving test also passed all three previously stalled ramp approaches (about 13 metres each without a collision stop). The legacy flyover harness reports PASS (three climbs, two underpasses), and two routes reached the 7 m endpoint tolerance. The first 1,383 m route reached a 10.2 m deck but finished 321.3 m from its endpoint, which the legacy assertion failed to detect. The assertion now fails incomplete routes at the existing 7 m endpoint tolerance; a new full execution of this stricter harness remains outstanding. It is not considered fully passed. The mapped narrow elevated link overlaps a wider elevated ramp with only about 1.9 m vertical separation near (1474, -1783), whose parapet enters the CNG swept envelope. Resolving this requires correcting the deck cross-sections/vertical alignment, not disabling collision. Remaining 35-test harness: 34 passed, only the original regional triangle budget failed. Full route completion and final regression reruns are required before release. Existing unrelated regional 120k triangle limits for Padma/Chattogram were already unmet in V4; they are not relaxed.
