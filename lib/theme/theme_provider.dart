import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider with ChangeNotifier {
  bool _isDarkMode = true;
  bool get isDarkMode => _isDarkMode;

  // Base work type colors - these define the color identity
  final workTypeColors = {
    'workRegular': const Color(0xFF00ADB5),   // Teal
    'workSickLeave': const Color(0xFFE53935), // Red
    'workVacation': const Color(0xFF1E88E5),  // Blue
    'workVAB': const Color(0xFF7E57C2),       // Purple
    'workOB1': const Color(0xFFF9A825),       // Orange/Yellow
    'workOB2': const Color(0xFFFFB300),       // Amber
    'workOB3': const Color(0xFF43A047),       // Green
  };

  // Theme colors
  final darkColors = {
    'background': const Color(0xFF222831),
    'cardBackground': const Color(0xFF393E46),
    'accent': const Color(0xFF00ADB5),
    'textColor': const Color(0xFFEEEEEE),
    
    // Work time colors for dark mode - slightly lighter/brighter
    'workRegular': const Color(0xFF00ADB5),   // Teal (unchanged)
    'workSickLeave': const Color(0xFFE57373), // Lighter red for dark mode
    'workVacation': const Color(0xFF4FC3F7),  // Lighter blue for dark mode
    'workVAB': const Color(0xFF9575CD),       // Lighter purple for dark mode
    'workOB1': const Color(0xFFFFB74D),       // Lighter orange for dark mode
    'workOB2': const Color(0xFFFFD54F),       // Lighter amber for dark mode
    'workOB3': const Color(0xFF81C784),       // Lighter green for dark mode
  };

  final lightColors = {
    'background': const Color(0xFFEEEEEE),
    'cardBackground': const Color(0xFFFFFFFF),
    'accent': const Color(0xFF00ADB5),
    'textColor': const Color(0xFF222831),
    
    // Work time colors for light mode - deeper/more saturated
    'workRegular': const Color(0xFF00838F),   // Deeper teal for light mode
    'workSickLeave': const Color(0xFFD32F2F), // Deeper red for light mode
    'workVacation': const Color(0xFF0277BD),  // Deeper blue for light mode
    'workVAB': const Color(0xFF5E35B1),       // Deeper purple for light mode
    'workOB1': const Color(0xFFEF6C00),       // Deeper orange for light mode
    'workOB2': const Color(0xFFFF8F00),       // Deeper amber for light mode
    'workOB3': const Color(0xFF2E7D32),       // Deeper green for light mode
  };

  Map<String, Color> get colors => _isDarkMode ? darkColors : lightColors;

  ThemeProvider() {
    _loadThemePreference();
  }

  Future<void> _loadThemePreference() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('isDarkMode') ?? true;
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