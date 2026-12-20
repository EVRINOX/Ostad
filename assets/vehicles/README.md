# Original vehicle assets

Five unbranded mobile-oriented 3D models authored through `tools/build_vehicle_assets.py` using Blender 4.3.2: CNG, Laguna, pickup, local bus and electric sedan. No third-party model meshes, logos or textures; the EV is a generic design, not a licensed Tesla model.

Regenerate with:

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
