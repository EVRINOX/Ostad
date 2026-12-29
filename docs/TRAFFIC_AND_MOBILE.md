# Traffic recovery and mobile checks

The active Dhaka map, traffic caps, model sources, shadow settings, texture dimensions and facade depth samples stay in place. Vehicle mix, reaction times and gap choices are simulation parameters. They are not a survey of Dhaka traffic.

## Driver decisions

- CNG weight is 12, city bus 23 and double-decker 6. The previous weights were 26, 13 and 3. A city bus needs a road at least 6 m wide and a double-decker needs 8.5 m. Spawning also requires an open gap and a connected road. These weights are not quotas.
- Vehicles in the horn cone react after a short individual delay. If the kerb lane is occupied, drivers try again every 24 physics ticks while yielding. Boarding, braking and signal checks still apply. A passenger already boarding has priority.
- When traffic stops, check the nearest obstruction, the direction of travel and the adjacent lane. A driver needs more space behind when a vehicle in the next lane is closing quickly. A low-speed pull-out follows the rear axle and steering radius. The car never snaps into the target lane.
- An impact causes a 1.2 s pause. When a blocked driver needs room, the reverse is straight, limited to 1.6 m at a crossing or 2.2 m in a queue, and capped at 1.1 m/s. Check the rear corridor again while moving. Motorcycles and pedal rickshaws do not use powered reverse. After backing, the next attempt requires 6 m of displacement. The driver waits when neither direction is safe. At a crossing the vehicle ID breaks ties, so a pair need not reverse together.
- This is a local rule, not a global path solver. A gridlocked single lane, blocked rear, long bus on a tight corner or a driver obstructing both exits can still require someone else to move. Vehicles still retire outside the simulation area and at distant route ends.
- The unpacked rental pilot has no offline clearance overlay. Its worker clips overlapping frontages against mapped road rectangles, including the Nilkhet obstruction. Source map records are unchanged. The packed city keeps its existing clearance shards.

## Cost and tradeoffs

The 48 m traffic grid refreshes about every 100 ms and whenever the fleet changes. Queries use the current positions in each neighbourhood. The outer ring hands up to 12 parsed tiles to later jobs to avoid a second read. This trades temporary memory for decompression and parsing time. Ground surfaces are prepared on workers. Collision accompanies the building and small facades are committed with a soft 1.5 ms budget between blocks. One mesh or physics shape can still take longer. The minimap uses a 45 m guard band, with exact clipping at each refresh. Tree and lamp candidates live only with their source roads.

The import hook shares the five matching albedo maps and combines equivalent opaque surfaces on the Tatra body. Wheel meshes and glass remain separate. The original GLBs and licenses remain in the repository. Recheck sheet equivalence and material properties when replacing any model. Generated LODs and mip transitions still require visual inspection. The source textures remain available, so shared runtime references do not imply a smaller APK.

## Verification

Run `bash tools/check.sh` with Godot 4.8. The synthetic queue test covers blocked rear space, a pedestrian, a red light, delayed horn response, collision recovery, a perpendicular conflict, and weighted selection. The mobile budget test checks the truck's base geometry, imported texture references and quality changes under intermittent and sustained load.

For Android, start a debug build on a USB-connected device and drive the same route on both revisions. With the game in the foreground run `python3 tools/profile_android.py --seconds 900`. Use `--serial` to select one device. The helper reads SurfaceFlinger presentation timestamps and process PSS. The reported intervals are cumulative. If firmware blocks layer access or the timestamp history rolls over, use a device frame trace. The script cannot attribute a stall to the GPU.

Start each run at the same temperature and refresh rate. Match camera, time of day, weather and graphics profile. For fixed-quality comparisons disable automatic changes in the benchmark build on both revisions. Compare p95, p99 and frames longer than 50 ms near tile boundaries, in a queue and under the flyover. Check the same views of shop signs, windows, people, trees, truck glass and shadows. Repeat with automatic quality enabled and check the final five minutes for thermal slowdown. Headless checks do not establish device FPS, peak RAM or image parity.
