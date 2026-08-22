REWIRE FULL CAMPAIGN LEVEL REPLACEMENT

This archive contains a complete replacement for the active Flutter asset:
assets/levels/levels.json

It contains all 5,106 level records. Copy the assets folder from this archive into the root of the Flutter project and replace the existing assets/levels/levels.json.

Do not use hot reload for this asset replacement. Stop the running app completely, copy the file, run flutter pub get if needed, then launch the app again. The app loads levels.json during main() startup.

The original project mechanics and Dart code are not included in this archive and were not changed by this package.

Static validation completed:
- 5,106 records
- minimum board dimensions 8x8
- 2 to 5 wires per level
- contiguous routes
- no overlapping solution cells
- minimum route turns enforced
- Chapter 3+ levels contain trigger data
