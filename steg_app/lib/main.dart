// ==============================================================================
// Flutter App Entry Point (main.dart)
// ==============================================================================
// This is the starting point of the entire application.
// When the app starts, the operating system calls Dart's main() function.
//
// In this file, we:
// 1. Tell Flutter to initialize.
// 2. Set the status bar theme (making it look integrated with our app).
// 3. Define the main MaterialApp widget.
// 4. Configure a premium global dark theme (Deep Violet / Slate Navy).
// 5. Point to our home screen widget (HomeScreen).
// ==============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';

void main() {
  // 1. Ensure Flutter binding is initialized.
  // This is required if we interact with the native platform (e.g. system UI overlays)
  // before calling runApp.
  WidgetsFlutterBinding.ensureInitialized();
  
  // 2. Configure System UI Overlay Style (Status Bar and Navigation Bar colors).
  // We make the status bar transparent and use light icons, matching our dark theme.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent, // transparent status bar
      statusBarIconBrightness: Brightness.light, // white status bar icons
      systemNavigationBarColor: Color(0xFF0A0C16), // navigation bar color
      systemNavigationBarIconBrightness: Brightness.light, // navigation bar icons
    ),
  );

  // 3. Launch the application!
  runApp(const StegSecureApp());
}

/// The root widget of the application.
/// We use a StatelessWidget here because the app configuration itself doesn't change
/// while the app is running. Inside it, we return a MaterialApp.
class StegSecureApp extends StatelessWidget {
  const StegSecureApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StegSecure',
      
      // Disable the "Debug" banner on the top-right corner of the simulator.
      debugShowCheckedModeBanner: false,
      
      // Configure Theme Settings
      themeMode: ThemeMode.dark, // Always run in dark mode
      
      // Define the Dark Theme System
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        
        // Background color for screens
        scaffoldBackgroundColor: const Color(0xFF0A0C16),
        
        // Color used for cards, dialog sheets, and appbars
        cardColor: const Color(0xFF111428),
        
        // primaryColor represents the dominant theme color
        primaryColor: const Color(0xFF8B5CF6),
        
        // Styling theme-specific widgets (like text selection handles)
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B5CF6),
          secondary: Color(0xFF3B82F6),
          surface: Color(0xFF111428),
          error: Colors.red,
        ),
      ),
      
      // Define the first screen the user will see
      home: const HomeScreen(),
    );
  }
}
