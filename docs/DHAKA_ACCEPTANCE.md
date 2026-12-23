# Dhaka vertical-slice acceptance

- Actual map: open city and assert manifest index > 5,000; maintain at most nine active chunks.
- Job: choose CNG, rent, follow the route to Nilkhet, stop beside the waiting rider, drive to Mirpur 10, brake/stop and verify fare +Tk 300. Next destination Uttara; continue or return. Drive the entire route manually on Android before release.
- Inventory: reopen during rental, inspect fleet, prevent swapping rented vehicle, settle from garage; bus and truck remain available.
- Audio: verify different recorded engine loops, horn, road and street ambience, immediate mute on a phone. These are recordings from real-world sources, not location-specific Dhaka recordings.
- Graphics: view road surfaces, building footprints, mapped signs and elevated rail alignment; sample ten or more chunks along the route. Check dynamic lighting, texture readability, and performance on a low-end ARM Android device.
- Controls: simultaneous steering/accelerator, braking, reverse, camera, map, settings. Expanded map and inventory lock drive input.
- Headless tests verify state, map/route data and touch input; they cannot certify frame rate, sound quality, or on-device visual quality.
- Remaining production dependencies: actual locally modeled façades/landmarks, pedestrian walking/boarding animation, train/station assets and traffic signal simulation, dynamic turn-aware routing, nationwide seamless streaming, mobile device QA and rewarded ads SDK.
