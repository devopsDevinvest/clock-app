import 'package:clock_app_2/language/language_provider.dart';
import 'package:clock_app_2/language/translations.dart';
import 'package:clock_app_2/main.dart';
import 'package:clock_app_2/theme/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ],
      child: const MyApp(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('starts on the login page in Swedish', (tester) async {
    await pumpApp(tester);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text(Translations.get('sign_in', language: 'sv')), findsWidgets);
  });

  testWidgets('switches to English', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('SV'));
    await tester.pumpAndSettle();
    expect(find.text(Translations.get('sign_in', language: 'en')), findsWidgets);
  });

  test('language and theme choices are remembered', () async {
    final language = LanguageProvider();
    final theme = ThemeProvider();
    await pumpEventQueue(); // let both load their saved values first
    await language.toggleLanguage();
    await theme.toggleTheme();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language'), 'en');
    expect(prefs.getBool('isDarkMode'), isFalse);
  });
}
