import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider with ChangeNotifier {
  bool _isDarkMode = false;
  bool get isDarkMode => _isDarkMode;

  static const darkColors = {
    'background': Color(0xFF171C1D),
    'cardBackground': Color(0xFF20272A),
    'accent': Color(0xFF5BBFC0),
    'onAccent': Color(0xFF0D2324),
    'textColor': Color(0xFFEDEBE6),
    'muted': Color(0xFF9BA5A6),
    'border': Color(0xFF333C3F),

    'workRegular': Color(0xFF5BBFC0),
    'workSickLeave': Color(0xFFE08A80),
    'workVacation': Color(0xFF86B4D9),
    'workVAB': Color(0xFFB39DD0),
    'workOB1': Color(0xFFDDA06E),
    'workOB2': Color(0xFFE0BC6A),
    'workOB3': Color(0xFF8FBF9C),
  };

  static const lightColors = {
    'background': Color(0xFFF7F5F1),
    'cardBackground': Color(0xFFFFFFFF),
    'accent': Color(0xFF00757B),
    'onAccent': Color(0xFFFFFFFF),
    'textColor': Color(0xFF1E2A2C),
    'muted': Color(0xFF657072),
    'border': Color(0xFFE3DFD7),

    'workRegular': Color(0xFF00757B),
    'workSickLeave': Color(0xFFB0473D),
    'workVacation': Color(0xFF356C9B),
    'workVAB': Color(0xFF755C96),
    'workOB1': Color(0xFFA85C22),
    'workOB2': Color(0xFF9A6B0C),
    'workOB3': Color(0xFF45784F),
  };

  Map<String, Color> get colors => _isDarkMode ? darkColors : lightColors;

  ThemeProvider() {
    _loadThemePreference();
  }

  Future<void> _loadThemePreference() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('isDarkMode') ?? false;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    _isDarkMode = !_isDarkMode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', _isDarkMode);
    notifyListeners();
  }
  
  // Helper method to get color for a specific work time type
  Color getWorkTimeTypeColor(String type) {
    switch (type.toLowerCase()) {
      case 'sick_leave':
        return colors['workSickLeave']!;
      case 'vacation':
        return colors['workVacation']!;
      case 'vab':
        return colors['workVAB']!;
      case 'ob1':
        return colors['workOB1']!;
      case 'ob2':
        return colors['workOB2']!;
      case 'ob3':
        return colors['workOB3']!;
      case 'regular':
      default:
        return colors['workRegular']!;
    }
  }
}