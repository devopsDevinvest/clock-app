import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'register_page.dart';
import 'login_page.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../language/language_provider.dart'; // Add this import
import '../api_constants.dart';

class CompanyIdPage extends StatefulWidget {
  const CompanyIdPage({super.key});

  @override
  State<CompanyIdPage> createState() => _CompanyIdPageState();
}

class _CompanyIdPageState extends State<CompanyIdPage> {
  final TextEditingController _companyIdController = TextEditingController();
  bool _isLoading = false;

  // Add a method for the logout action required by AppHeader
  void _navigateToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginPage()),
    );
  }

  Future<void> _checkCompanyId() async {
    final companyId = _companyIdController.text.trim().toUpperCase();
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    if (companyId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('enter_company_id'))),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await http.get(
        Uri.parse(ApiConstants.companyById(companyId)),
        headers: {'Content-Type': 'application/json'},
      );

      setState(() {
        _isLoading = false;
      });

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        final companyName = responseData['name'];

        // Pass the company ID as a string instead of trying to parse it as an integer
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                RegisterPage(companyId: companyId, companyName: companyName),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(langProvider.getText('invalid_company_id'))),
        );
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${langProvider.getText('error')}: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);
    
    return Scaffold(
      appBar: AppHeader(
        companyName: langProvider.getText('company_registration'),
        onLogout: () {},
        showLogoutButton: false, // Hide the logout button
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Determine if we're on a large screen
          final isLargeScreen = constraints.maxWidth > 600;
          final contentWidth = isLargeScreen ? 550.0 : constraints.maxWidth;
          
          return Container(
            color: colors['background'],
            width: double.infinity,
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isLargeScreen ? 32.0 : 20.0),
                child: Center(
                  child: Container(
                    constraints: BoxConstraints(maxWidth: contentWidth),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Company Icon
                        Icon(
                          Icons.business,
                          size: isLargeScreen ? 100 : 80,
                          color: colors['accent'],
                        ),
                        SizedBox(height: isLargeScreen ? 32 : 24),

                        // Card container for form
                        Card(
                          elevation: 4,
                          color: colors['cardBackground'],
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(isLargeScreen ? 20 : 16),
                            side: BorderSide(
                              color: colors['textColor']!.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(isLargeScreen ? 32.0 : 24.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  langProvider.getText('enter_company_id_title'),
                                  style: TextStyle(
                                    fontSize: isLargeScreen ? 24 : 20,
                                    fontWeight: FontWeight.bold,
                                    color: colors['textColor'],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isLargeScreen ? 12 : 8),
                                Text(
                                  langProvider.getText('company_id_subtitle'),
                                  style: TextStyle(
                                    fontSize: isLargeScreen ? 16 : 14,
                                    color: colors['textColor']!.withValues(alpha: 0.7),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isLargeScreen ? 32 : 24),

                                // Improved text field
                                TextField(
                                  controller: _companyIdController,
                                  keyboardType: TextInputType.text,
                                  textCapitalization: TextCapitalization.characters, // Auto-uppercase
                                  onChanged: (value) {
                                    // Convert to uppercase as user types
                                    final upperValue = value.toUpperCase();
                                    if (value != upperValue) {
                                      _companyIdController.value = _companyIdController.value.copyWith(
                                        text: upperValue,
                                        selection: TextSelection.collapsed(offset: upperValue.length),
                                      );
                                    }
                                  },
                                  style: TextStyle(
                                    color: colors['textColor'],
                                    fontSize: isLargeScreen ? 16 : 14
                                  ),
                                  decoration: InputDecoration(
                                    labelText: langProvider.getText('company_id'),
                                    labelStyle: TextStyle(color: colors['textColor']),
                                    hintText: langProvider.getText('company_id_hint'),
                                    hintStyle: TextStyle(color: colors['textColor']!.withValues(alpha: 0.5)),
                                    prefixIcon: Icon(Icons.corporate_fare,
                                        color: colors['accent']),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: colors['accent']!,
                                        width: 2,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: colors['textColor']!.withValues(alpha: 0.3),
                                        width: 1,
                                      ),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      vertical: isLargeScreen ? 16 : 12,
                                      horizontal: 16,
                                    ),
                                  ),
                                ),
                                SizedBox(height: isLargeScreen ? 40 : 30),

                                // Enhanced button
                                SizedBox(
                                  height: isLargeScreen ? 56 : 50,
                                  child: _isLoading
                                      ? Center(child: CircularProgressIndicator(color: colors['accent']))
                                      : ElevatedButton(
                                          onPressed: _checkCompanyId,
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: colors['accent'],
                                            foregroundColor: colors['textColor'],
                                            side: BorderSide(
                                              color: colors['textColor']!.withValues(alpha: 0.3),
                                              width: 2.0,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            elevation: 2,
                                          ),
                                          child: Text(
                                            langProvider.getText('verify_company'),
                                            style: TextStyle(
                                              fontSize: isLargeScreen ? 18 : 16,
                                              fontWeight: FontWeight.bold,
                                              color: colors['textColor'],
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: isLargeScreen ? 24 : 20),

                        // Helper text
                        Text(
                          langProvider.getText('no_company_id'),
                          style: TextStyle(
                            fontSize: isLargeScreen ? 15 : 13,
                            color: colors['textColor']!.withValues(alpha: 0.7),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        
                        SizedBox(height: isLargeScreen ? 20 : 16),
                        // Back to login button
                        TextButton(
                          onPressed: _navigateToLogin,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.symmetric(
                              vertical: isLargeScreen ? 12 : 8,
                              horizontal: 16,
                            ),
                          ),
                          child: Text(
                            langProvider.getText('back_to_login'),
                            style: TextStyle(
                              color: colors['accent'],
                              fontSize: isLargeScreen ? 16 : 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
