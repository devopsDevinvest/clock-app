import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'login_page.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../language/language_provider.dart'; // Add this import
import '../api_constants.dart';

class RegisterPage extends StatefulWidget {
  final String companyId;
  final String companyName;

  const RegisterPage(
      {super.key, required this.companyId, required this.companyName});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  bool _isLoading = false;

  // Add a method for the logout action required by AppHeader
  void _navigateToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginPage()),
    );
  }

  bool _isValidEmail(String email) {
    final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+');
    return emailRegex.hasMatch(email);
  }

  bool _isValidPassword(String password) {
    final passwordRegex = RegExp(r'^(?=.*[0-9])(?=.*[a-zA-Z]).{8,}$');
    return passwordRegex.hasMatch(password);
  }

  

  Future<void> _register() async {
    final email = _emailController.text;
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    if (!_isValidEmail(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('invalid_email'))),
      );
      return;
    }

    if (!_isValidPassword(password)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('password_requirements'))),
      );
      return;
    }

    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('passwords_not_match'))),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });
    try {
      final response = await http.post(
        Uri.parse(ApiConstants.register),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'first_name': _firstNameController.text,
          'last_name': _lastNameController.text,
          'password': password,
          'email': email,
          'company_id': widget.companyId.toUpperCase(), // Ensure company ID is uppercase
        }),
      );

      setState(() {
        _isLoading = false;
      });

      if (response.statusCode == 201) {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      } else {
        final responseData = json.decode(response.body);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(responseData['error'] ?? langProvider.getText('registration_failed'))),
        );
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${langProvider.getText('connection_error')}: $e')),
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
        companyName: widget.companyName,
        userName: langProvider.getText('registration'),
        onLogout: _navigateToLogin,
        showLogoutButton: false, // Hide the logout button
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Determine if we're on a large screen
          final isLargeScreen = constraints.maxWidth > 600;
          final contentWidth = isLargeScreen ? 650.0 : constraints.maxWidth;
          final useVerticalLayout = constraints.maxWidth < 500;
          
          return Container(
            color: colors['background'],
            child: SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  height: constraints.maxHeight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: contentWidth),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isLargeScreen ? 32.0 : 24.0,
                        vertical: isLargeScreen ? 20.0 : 16.0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min, // Don't expand unnecessarily
                        children: [
                          SizedBox(height: isLargeScreen ? 30 : 20),
                          Icon(
                            Icons.business,
                            size: isLargeScreen ? 100 : 80,
                            color: colors['accent'],
                          ),
                          Text(
                            '${langProvider.getText('join')} ${widget.companyName}',
                            style: TextStyle(
                              fontSize: isLargeScreen ? 28 : 24,
                              fontWeight: FontWeight.bold,
                              color: colors['accent'],
                            ),
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: isLargeScreen ? 40 : 30),
                          Card(
                            elevation: 4,
                            color: colors['cardBackground'],
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(isLargeScreen ? 20 : 15),
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(isLargeScreen ? 28.0 : 20.0),
                              child: Column(
                                children: [
                                  // Name fields - horizontal on wide screens, vertical on narrow
                                  useVerticalLayout 
                                    ? Column(
                                        children: [
                                          _buildTextField(
                                            controller: _firstNameController,
                                            labelText: langProvider.getText('first_name'),
                                            icon: Icons.person,
                                            colors: colors,
                                            isLargeScreen: isLargeScreen,
                                          ),
                                          SizedBox(height: 16),
                                          _buildTextField(
                                            controller: _lastNameController,
                                            labelText: langProvider.getText('last_name'),
                                            icon: Icons.person,
                                            colors: colors,
                                            isLargeScreen: isLargeScreen,
                                          ),
                                        ],
                                      )
                                    : Row(
                                        children: [
                                          Expanded(
                                            child: _buildTextField(
                                              controller: _firstNameController,
                                              labelText: langProvider.getText('first_name'),
                                              icon: Icons.person,
                                              colors: colors,
                                              isLargeScreen: isLargeScreen,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _buildTextField(
                                              controller: _lastNameController,
                                              labelText: langProvider.getText('last_name'),
                                              icon: Icons.person,
                                              colors: colors,
                                              isLargeScreen: isLargeScreen,
                                            ),
                                          ),
                                        ],
                                      ),
                                  SizedBox(height: isLargeScreen ? 24 : 16),
                                  
                                  _buildTextField(
                                    controller: _emailController,
                                    labelText: langProvider.getText('email'),
                                    icon: Icons.email,
                                    colors: colors,
                                    isLargeScreen: isLargeScreen,
                                    keyboardType: TextInputType.emailAddress,
                                  ),
                                  SizedBox(height: isLargeScreen ? 24 : 16),
                                  
                                  _buildTextField(
                                    controller: _passwordController,
                                    labelText: langProvider.getText('password'),
                                    icon: Icons.lock,
                                    colors: colors,
                                    isLargeScreen: isLargeScreen,
                                    obscureText: true,
                                    helperText: langProvider.getText('password_requirements'),
                                  ),
                                  SizedBox(height: isLargeScreen ? 24 : 16),
                                  
                                  _buildTextField(
                                    controller: _confirmPasswordController,
                                    labelText: langProvider.getText('confirm_password'),
                                    icon: Icons.lock_outline,
                                    colors: colors,
                                    isLargeScreen: isLargeScreen,
                                    obscureText: true,
                                  ),
                                  
                                  SizedBox(height: isLargeScreen ? 40 : 30),
                                  
                                  SizedBox(
                                    width: double.infinity,
                                    height: isLargeScreen ? 56 : 50,
                                    child: _isLoading
                                        ? Center(child: CircularProgressIndicator(color: colors['accent']))
                                        : ElevatedButton(
                                            onPressed: _register,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: colors['accent'],
                                              foregroundColor: colors['textColor'],
                                              side: BorderSide(
                                                color: colors['textColor']!.withValues(alpha: 0.3),
                                                width: 2.0,
                                              ),
                                              elevation: 3,
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              textStyle: TextStyle(
                                                fontSize: isLargeScreen ? 20 : 18,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              padding: EdgeInsets.symmetric(vertical: isLargeScreen ? 16 : 12),
                                            ),
                                            child: Text(langProvider.getText('create_account')),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: isLargeScreen ? 20 : 16),
                          TextButton(
                            onPressed: _navigateToLogin,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                vertical: isLargeScreen ? 12 : 8,
                                horizontal: 16
                              ),
                            ),
                            child: Text(
                              langProvider.getText('already_have_account'),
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
            ),
          );
        },
      ),
    );
  }
  
  // Helper method to create consistent text fields
  Widget _buildTextField({
    required TextEditingController controller,
    required String labelText,
    required IconData icon,
    required Map<String, Color?> colors,
    required bool isLargeScreen,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    String? helperText,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: TextStyle(
        color: colors['textColor'],
        fontSize: isLargeScreen ? 16 : 14,
      ),
      decoration: InputDecoration(
        labelText: labelText,
        prefixIcon: Icon(icon, color: colors['accent'], size: isLargeScreen ? 24 : 20),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        labelStyle: TextStyle(color: colors['textColor']),
        helperText: helperText,
        helperStyle: helperText != null 
            ? TextStyle(color: colors['textColor']?.withValues(alpha: 0.7))
            : null,
        contentPadding: EdgeInsets.symmetric(
          vertical: isLargeScreen ? 16 : 12, 
          horizontal: isLargeScreen ? 16 : 10
        ),
      ),
    );
  }
}
