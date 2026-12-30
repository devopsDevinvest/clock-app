import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'translations.dart';

class LanguageProvider extends ChangeNotifier {
  String _currentLanguage = 'sv'; // Default to Swedish
  
  String get currentLanguage => _currentLanguage;
  
  LanguageProvider() {
    _loadLanguagePreference();
  }
  
  // Get a translated string
  String getText(String key) {
    return Translations.get(key, language: _currentLanguage);
  }
  
  // Switch between languages
  Future<void> toggleLanguage() async {
    _currentLanguage = _currentLanguage == 'sv' ? 'en' : 'sv';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', _currentLanguage);
    notifyListeners();
  }
  
  // Load saved language preference
  Future<void> _loadLanguagePreference() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLanguage = prefs.getString('language');
    if (savedLanguage != null) {
      _currentLanguage = savedLanguage;
      notifyListeners();
    }
  }
}
