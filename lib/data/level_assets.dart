import 'package:flutter/services.dart' show rootBundle;

import 'level.dart';

/// Flutter-only asset loading, kept OUT of level.dart so the rules engine
/// stays pure Dart and its tests run headlessly with `dart test` - no Flutter
/// toolchain, no binding, no device.
extension LevelRepositoryAssets on LevelRepository {
  Future<void> loadBundled() async {
    loadFromString(await rootBundle.loadString('assets/levels/levels.json'));
  }
}
