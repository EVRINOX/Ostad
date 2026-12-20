# Dhaka University / Nilkhet regional sample

Source: OpenStreetMap API 0.6 map extract, retrieved on 2026-12-20.
Bounding box (west, south, east, north): 90.3865, 23.7295, 90.3935, 23.7365.
Projection origin: latitude 23.7330, longitude 90.3900.

[Original source request](https://api.openstreetmap.org/api/0.6/map?bbox=90.3865,23.7295,90.3935,23.7365) (a live endpoint, so its content may change).

`source.osm.gz` is a sanitized subset of that response: original OSM IDs, coordinates, road and building ways and selected game-relevant tags. Contributor usernames, user IDs, timestamps, changesets, contact details, node tags and unrelated features were removed. Ways returned by the map endpoint can extend beyond the bounding box; the game importer clips roads to the bounds. The source is real data, not the synthetic test fixture.

## Data license
© OpenStreetMap contributors. This database and its derived map chunks are available under the [Open Data Commons Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/). See [OSM copyright and attribution](https://www.openstreetmap.org/copyright). The sample data and derived database remain separate from game code/art. Share and attribute derived databases in accordance with ODbL; keep source provenance with regional packages.

No claim of survey accuracy or completeness: OSM coverage and tags change, building height is often absent, and OSM source does not include elevations, facade photography or actual traffic. The separately generated region elevation grid samples Mapzen / AWS Terrain Tiles (Terrarium, SRTM and other open sources) at 25 m intervals. See elevation.json for the source tile identifiers; the elevation is not survey-grade.
