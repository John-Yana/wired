REWIRE COMPLETED UI PASS

This package contains only the completed Settings/tutorial/help UI files from the sandbox clone. It does NOT contain the unfinished 10×10 campaign redesign, and it does not change assets/levels/levels.json.

Files and destination paths:

lib/ui/game_screen.dart
  Contains the readable active mode-pill label fix, the clearer bottom legend, and the Profile progress summary passed into Settings.

lib/ui/mechanic_sheet.dart
  Contains first-sight mechanic explanations, the “Never show this explanation again” option, temporary close behavior, and the permanent mechanic reference sheet.

lib/ui/settings_sheet.dart
  Contains the Settings menu entries for Profile and Tutorials, the Profile dialog, and the link to the mechanic reference.

Important:
  The active campaign data remains the original campaign. The 10×10 minimum requirement is NOT implemented in this package.
  Apply these files only to a backup or Git branch of the Flutter project.
  Run flutter pub get, flutter analyze, flutter test, and flutter run after copying them.
