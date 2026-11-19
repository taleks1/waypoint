import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'firebase_options.dart';
import 'shared/widgets/waypoint_form_style.dart';
import 'shared/widgets/waypoint_design.dart';
import 'features/splash/screens/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Plus Jakarta Sans'], license);
  });
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Configure attestation only on the supported mobile platforms.
  // Debug tokens must be registered in the Firebase console and kept private.
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS)) {
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleDeviceCheckProvider(),
      );
    } catch (error) {
      // Keep manual trip planning available if attestation cannot initialize.
      debugPrint('App Check initialization failed: ${error.runtimeType}');
    }
  }
  runApp(const WaypointApp());
}

class WaypointApp extends StatelessWidget {
  const WaypointApp({super.key});

  static const fontFamily = 'Plus Jakarta Sans';
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF8FAFB);

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: teal,
      primary: teal,
      surface: Colors.white,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Waypoint',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: cream,
        fontFamily: fontFamily,
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          foregroundColor: darkTeal,
          elevation: 0,
          centerTitle: false,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        // Consistent, soft-edged styling for all existing AlertDialogs.
        // Destructive confirmations additionally use WaypointActionDialog.
        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 5,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 22, vertical: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24)),
          titleTextStyle: const TextStyle(
            fontFamily: fontFamily,
            color: darkTeal, fontSize: 21,
            fontWeight: FontWeight.w800, height: 1.2),
          contentTextStyle: const TextStyle(
            fontFamily: fontFamily,
            color: Color(0xFF61717D), fontSize: 14, height: 1.5),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: teal,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFE8ECEF),
            disabledForegroundColor: const Color(0xFF657681),
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: teal,
            disabledForegroundColor: const Color(0xFF657681),
            side: const BorderSide(color: teal),
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: teal,
          linearTrackColor: WaypointDesign.aqua,
          circularTrackColor: WaypointDesign.aqua,
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          dragHandleColor: Color(0xFFC9D7DC),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: WaypointDesign.aqua,
          contentTextStyle: const TextStyle(
            color: WaypointDesign.ink, fontFamily: fontFamily,
            fontSize: 13, fontWeight: FontWeight.w600,
          ),
          actionTextColor: WaypointDesign.teal,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: Colors.white,
          selectedColor: WaypointDesign.aqua,
          side: const BorderSide(color: Color(0xFFE0E8EC)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          labelStyle: const TextStyle(
            color: WaypointDesign.ink, fontSize: 13, fontWeight: FontWeight.w600,
          ),
        ),
        inputDecorationTheme: WaypointFormStyle.theme,
        dropdownMenuTheme: const DropdownMenuThemeData(
          inputDecorationTheme: WaypointFormStyle.theme,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: teal,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFE8ECEF),
            disabledForegroundColor: const Color(0xFF657681),
            elevation: 0,
            minimumSize: const Size(0, 48),
            shape: const StadiumBorder(),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: teal.withValues(alpha: 0.12),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            return TextStyle(
              fontFamily: fontFamily,
              color: states.contains(WidgetState.selected)
                  ? teal
                  : const Color(0xFF527487),
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
              fontSize: 11,
            );
          }),
        ),
      ),
      home: const WelcomeScreen(),
    );
  }
}
