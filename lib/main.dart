import 'package:flutter/material.dart';
import 'splash_screen.dart';
import 'audio_service.dart';
import 'session_manager.dart';
import 'homepage.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AudioService().initialize();

  final savedProfile = await SessionManager.restoreSession();

  runApp(MyApp(initialProfile: savedProfile));
}

class MyApp extends StatelessWidget {
  final UserProfile? initialProfile;

  const MyApp({super.key, this.initialProfile});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Poppins',
        // Ensure text scales correctly on 1080x1920
        textTheme: const TextTheme().apply(
          fontSizeFactor: 1.0,
        ),
      ),
      // Use LayoutBuilder at the top level so every screen
      // can read actual device dimensions with MediaQuery.of(context)
      builder: (context, child) {
        // Force text scale to 1.0 so UI doesn't blow up on large-DPI devices
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.noScaling,
          ),
          child: child!,
        );
      },
      home: initialProfile != null
          ? HomePage(profile: initialProfile!)
          : const SplashScreen(),
    );
  }
}