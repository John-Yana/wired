import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/level.dart';
import 'data/level_assets.dart';
import 'services/ad_service.dart';
import 'services/audio_service.dart';
import 'services/max_ad_service.dart';
import 'ui/launch_flow.dart';

final levelRepoProvider = Provider<LevelRepository>((ref) => LevelRepository());
final adServiceProvider = Provider<AdService>((ref) => NoopAdService());

/// Null in widget tests, where there is deliberately no platform audio route.
final audioServiceProvider = Provider<AudioService?>((ref) => null);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final repo = LevelRepository();
  final audio = AudioService();
  final ads = MaxAdService();

  await Future.wait([
    repo.loadBundled(),
    audio.init(),
    ads.init(),
  ]);

  runApp(
    ProviderScope(
      overrides: [
        levelRepoProvider.overrideWithValue(repo),
        adServiceProvider.overrideWithValue(ads),
        audioServiceProvider.overrideWithValue(audio),
      ],
      child: const RewireApp(),
    ),
  );
}

class RewireApp extends StatelessWidget {
  const RewireApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rewire',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF070B14),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF00E5FF),
            brightness: Brightness.dark,
            surface: const Color(0xFF0B1220),
          ),
          fontFamily: 'sans-serif',
          snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            backgroundColor: Color(0xFF16233A),
          ),
          bottomSheetTheme: const BottomSheetThemeData(
            modalBackgroundColor: Colors.transparent,
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13)),
            ),
          ),
          useMaterial3: true,
        ),
        home: const LaunchFlow(),
      );
}
