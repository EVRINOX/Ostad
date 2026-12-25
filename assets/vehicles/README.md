# Owner-supplied model sources (0.4)

The supplied archive `license.txt` files identify all five models as CC BY 4.0 and permit commercial use with attribution. Exact source/author URLs and license text are in [ATTRIBUTION.txt](../ATTRIBUTION.txt), included in the game through Settings > Model credits. Raw archives remain with the owner. Optimized GLBs are adapted source artwork, not generated replacement vehicles.

| Model | Original triangles | Optimized triangles | Materials |
|---|---:|---:|---:|
| CNG (asrafullislamsiam) | 271,288 including stray trees | 19,205 | 2 |
| Traffic CNG | Same source | 2,499 | 2 |
| Bus (businessyuen) | 6,094 | 6,094 | 1 |
| Tatra 815 (Randonavt) | 235,253 | 16,603 | 25 |
| Bus shelter (kruchu) | 2,752 | 2,752 | 6 |
| NPC pack (ANTISEMITIC, source username) | 215,344 across 20 | ~2,200 each, 4 retained | 1 each |

The player vehicles have meter-normalized, ground-aligned geometry, forward axis -Z, and catalog collision dimensions. Optimization changed scale/orientation, removed unrelated CNG tree geometry, reduced triangles, atlased opaque CNG colors, tinted CNG glass, and resized embedded textures (typically 512px, 256px normals; 2048px player CNG atlas, imported at 1024px). Four NPC meshes are posed from the source T-pose. They are static, not skeletal animated; wheels are not independently animated. The supplied bus and truck are not verified replicas of Bangladesh-specific fleets. The shelter is illustrative, not a surveyed structure.

The project owner requested these assets for now. Laguna, pickup and electric sedan are unavailable; don't recreate those with generated meshes. Legacy saved rentals for retired vehicles close without charging rent; earned virtual fares are preserved.

Reproducible asset conversion:
1. Extract the five supplied archives into an external directory with their base filenames as folders.
2. Run `blender -b -t 4 --python tools/import_artist_assets.py -- /path/to/unpacked` from project root.
3. Run `python3 tools/resize_asset_textures.py` (Pillow).
4. Godot import, `bash tools/check.sh`, visual and real-device QA. The generated asset stats are in [artist_asset_stats.json](../artist_asset_stats.json).

No production release or FPS claim until device testing. For additional assets, preserve artist/source/license/changes in credits and use actual vehicle reference dimensions; do not commit paid/restricted assets.
