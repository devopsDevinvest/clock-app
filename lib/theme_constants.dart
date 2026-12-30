import 'package:flutter/material.dart';

class ThemeConstants {
  static Color getBackgroundColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.light
        ? const Color(0xFFF5F5F5)  // Light mode background
        : const Color(0xFF121212); // Dark mode background
  }
}
