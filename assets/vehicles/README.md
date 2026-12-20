# Legacy developer-only placeholders

Five unbranded temporary 3D models generated through `tools/build_vehicle_assets.py` using Blender 4.3.2: CNG, Laguna, pickup, local bus and electric sedan. No third-party model meshes, logos or textures; the EV is a generic design, not a licensed Tesla model.

Historical reproduction command (not for new production assets):

```sh
blender -b --factory-startup -t 2 --python tools/build_vehicle_assets.py
```

| Vehicle | Triangles | Material slots |
| --- | ---: | ---: |
| CNG | 4,084 | 8 |
| Laguna | 6,356 | 8 |
| Pickup | 5,060 | 8 |
| Bus | 5,568 | 9 |
| EV sedan | 4,524 | 8 |

The geometry is joined into one mesh per vehicle with shared material categories and small beveled edges. This is a first visual pass, not completed production-realistic art. No LOD tiers, animated wheels, interior, final texture atlas, damage or brand likeness are implemented. Profile dimensions and prices are gameplay assumptions.


## Release asset gate

The owner explicitly requires realistic human-authored vehicles, not AI-generated or script-built substitutes. Existing placeholder meshes and NPC proxy art are retained ONLY to keep gameplay development and tests working. Do not publish or distribute an APK with them without explicit permission for an internal test. The Android build script requires a deliberate test-only opt-in while this gate is open.

For **each** of the CNG, Laguna, pickup, bus, electric sedan and traffic vehicle models:
- Obtain the source model or GLB/FBX from its human artist or a licensed library; check authenticity, commercial usage, derivative/optimization rights and repository redistribution rights separately. Retain author, model URL, license, date accessed, attribution and proof in the asset manifest. Do not commit paid/raw models to a public repository unless redistribution is permitted.
- Match Bangladeshi vehicle proportions and actual references. Use correct wheels, glass, headlights, permits/plates and bodywork; no copied logos, copyrighted simulator assets or photorealism promises.
- Retopologize/bake manually from the licensed mesh as needed, with sensible LODs, separated wheels, correct scale in meters, +Y up and front towards -Z. Target about 8k–15k triangles for the hero mesh and lower NPC LODs; verify on Android rather than enforce a speculative absolute budget.
- Verify visual quality, collision, wheel placement and shading in game. Keep original/source files and licensing information independent of export artifacts.

Candidate (not downloaded or incorporated): [CNG by asrafullislamsiam](https://sketchfab.com/3d-models/cng-011baf8efab94b37988e16756951a2b1), CC BY, artist says modeled in Blender/Substance Painter. The published mesh is ~271k triangles and lacks rear indicator textures; it needs optimization and asset QA. Sketchfab download requires a signed-in account. No Laguna, pickup, bus or EV model is yet approved.
