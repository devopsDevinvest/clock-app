import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import 'company_id_page.dart';
import 'trial_registration_page.dart';
import '../admin/admin_page.dart';
import '../superadmin/dashboard_page.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../language/language_provider.dart';
import '../widgets/app_header.dart';
import '../api_constants.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _rememberMe = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedEmail = prefs.getString('savedEmail');
      final savedPassword = prefs.getString('savedPassword');

      if (savedEmail != null && savedPassword != null) {
        setState(() {
          _emailController.text = savedEmail;
          _passwordController.text = savedPassword;
          _rememberMe = true;
        });

        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            _login();
          }
        });
      }
    } catch (e) {
      // Error handled silently - removed print statement
    }
  }

  Future<void> _login() async {
    setState(() {
      _isLoading = true;
    });
    try {
      final response = await http.post(
        Uri.parse(ApiConstants.login),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': _emailController.text,
          'password': _passwordController.text,
        }),
      );

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        final prefs = await SharedPreferences.getInstance();

        if (_rememberMe) {
          await prefs.setString('savedEmail', _emailController.text);
          await prefs.setString('savedPassword', _passwordController.text);
        } else {
          await prefs.remove('savedEmail');
          await prefs.remove('savedPassword');
        }

        await prefs.setString('email', _emailController.text);
        await prefs.setInt('userId', responseData['userId']);
        // Convert companyId to string in case it comes as an integer
        await prefs.setString(
            'companyId', responseData['companyId'].toString());
        await prefs.setString('token', responseData['token']);
        await prefs.setString('role', responseData['role']);

        if (!mounted) return;

        // Update navigation logic to handle roles correctly
        if (responseData['role'] == 'superadmin') {
          // Superadmin goes to DashboardPage
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const DashboardPage()),
            (Route<dynamic> route) => false,
          );
        } else if (responseData['role'] == 'admin') {
          // Regular admin flow remains unchanged
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const AdminPage()),
            (Route<dynamic> route) => false,
          );
        } else {
          // Regular user flow remains unchanged
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
                builder: (context) =>
                    const MyHomePage(title: 'Clock In/Out App')),
            (Route<dynamic> route) => false,
          );
        }
      } else {
        if (!mounted) return;
        String errorMsg = 'Unknown error';
        try {
          final responseData = json.decode(response.body);
          if (responseData is Map && responseData.containsKey('error')) {
            errorMsg = responseData['error'];
            
            // Handle expired company
            if (response.statusCode == 403 && responseData['expired'] == true) {
              _showExpiredCompanyDialog(Map<String, dynamic>.from(responseData));
              return;
            }
          } else {
            errorMsg = response.body.toString();
          }
        } catch (e) {
          // If not JSON, fallback to status code
          errorMsg = 'Error ${response.statusCode}';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg)),
        );
      }
    } catch (e) {
      // Removed print statement
      if (!mounted) return;
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${langProvider.getText('login_error')}: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showExpiredCompanyDialog(Map<String, dynamic> errorData) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final colors = themeProvider.colors;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: colors['cardBackground'],
          title: Row(
            children: [
              Icon(Icons.warning_amber, color: Colors.orange, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  langProvider.getText('trial_expired_title'),
                  style: TextStyle(color: colors['textColor']),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                langProvider.getText('trial_expired_message'),
                style: TextStyle(
                  fontSize: 16,
                  color: colors['textColor'],
                ),
              ),
              const SizedBox(height: 16),
              if (errorData['expired_date'] != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Company: ${errorData['company_name']}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('ID: ${errorData['company_id']}'),
                      Text(
                        '${langProvider.getText('trial_expired_on')}: ${DateTime.parse(errorData['expired_date']).toLocal().toString().split(' ')[0]}',
                      ),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                'OK',
                style: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Please contact support to upgrade your account.'),
                    backgroundColor: Colors.blue,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors['accent'],
                foregroundColor: colors['textColor'],
              ),
              child: Text('Contact Support'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    
    return Scaffold(
      appBar: AppHeader(
        companyName: langProvider.getText('clock_app'),
        onLogout: () {}, // No logout needed on login screen
        actions: [], // No additional actions needed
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
            padding: EdgeInsets.all(isLargeScreen ? 24.0 : 16.0),
            child: Center(
              child: SingleChildScrollView(
                child: Center(
                  child: Container(
                    constraints: BoxConstraints(maxWidth: contentWidth),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // App logo or icon
                        Icon(
                          Icons.access_time_rounded,
                          size: isLargeScreen ? 100 : 80,
                          color: colors['accent'],
                        ),
                        SizedBox(height: isLargeScreen ? 32 : 24),

                        // Login card with outline
                        Card(
                          elevation: 4,
                          color: colors['cardBackground'],
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(isLargeScreen ? 20 : 16),
                            side: BorderSide(
                              color: colors['accent']!.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(isLargeScreen ? 32.0 : 24.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  langProvider.getText('welcome_back'),
                                  style: TextStyle(
                                    fontSize: isLargeScreen ? 28 : 24,
                                    fontWeight: FontWeight.bold,
                                    color: colors['textColor'],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isLargeScreen ? 12 : 8),
                                Text(
                                  langProvider.getText('sign_in_prompt'),
                                  style: TextStyle(
                                    fontSize: isLargeScreen ? 16 : 14,
                                    color: colors['textColor']!.withValues(alpha: 0.7),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isLargeScreen ? 32 : 24),

                                // Email field with icon
                                TextField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  style: TextStyle(
                                    color: colors['textColor'],
                                    fontSize: isLargeScreen ? 16 : 14,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: langProvider.getText('email'),
                                    labelStyle: TextStyle(color: colors['textColor']),
                                    prefixIcon: Icon(Icons.email_outlined,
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
                                      ),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      vertical: isLargeScreen ? 16 : 12,
                                      horizontal: 16,
                                    ),
                                  ),
                                ),
                                SizedBox(height: isLargeScreen ? 24 : 16),

                                // Password field with icon
                                TextField(
                                  controller: _passwordController,
                                  obscureText: true,
                                  style: TextStyle(
                                    color: colors['textColor'],
                                    fontSize: isLargeScreen ? 16 : 14,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: langProvider.getText('password'),
                                    labelStyle: TextStyle(color: colors['textColor']),
                                    prefixIcon: Icon(Icons.lock_outline,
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
                                      ),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      vertical: isLargeScreen ? 16 : 12,
                                      horizontal: 16,
                                    ),
                                  ),
                                ),

                                SizedBox(height: isLargeScreen ? 24 : 16),

                                // Remember me checkbox
                                Row(
                                  children: [
                                    Transform.scale(
                                      scale: isLargeScreen ? 1.2 : 1.0,
                                      child: Checkbox(
                                        value: _rememberMe,
                                        activeColor: colors['accent'],
                                        checkColor: colors['textColor'],
                                        onChanged: (bool? value) {
                                          setState(() {
                                            _rememberMe = value ?? false;
                                          });
                                        },
                                      ),
                                    ),
                                    Text(
                                      langProvider.getText('remember_me'),
                                      style: TextStyle(
                                        color: colors['textColor'],
                                        fontSize: isLargeScreen ? 16 : 14,
                                      ),
                                    ),
                                  ],
                                ),

                                SizedBox(height: isLargeScreen ? 32 : 24),

                                // Login button
                                SizedBox(
                                  height: isLargeScreen ? 56 : 48,
                                  child: _isLoading
                                      ? Center(child: CircularProgressIndicator(color: colors['accent']))
                                      : ElevatedButton(
                                          onPressed: _login,
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: colors['accent'],
                                            foregroundColor: colors['textColor'],
                                            side: BorderSide(
                                              color: colors['accent']!.withValues(alpha: 0.6),
                                              width: 2.0,
                                            ),
                                            elevation: 2,
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                          child: Text(
                                            langProvider.getText('sign_in'),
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

                        SizedBox(height: isLargeScreen ? 32 : 24),

                        // Register text button
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) => const CompanyIdPage()),
                            );
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: colors['accent'],
                            padding: EdgeInsets.symmetric(
                              horizontal: 16, 
                              vertical: isLargeScreen ? 12 : 8,
                            ),
                          ),
                          child: Text(
                            langProvider.getText('register_prompt'),
                            style: TextStyle(
                              fontSize: isLargeScreen ? 16 : 14,
                            ),
                          ),
                        ),

                        // Trial registration link
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) => const TrialRegistrationPage()),
                            );
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: colors['primary'] ?? colors['accent'],
                            padding: EdgeInsets.symmetric(
                              horizontal: 16, 
                              vertical: isLargeScreen ? 12 : 8,
                            ),
                          ),
                          child: Text(
                            langProvider.getText('start_free_trial'),
                            style: TextStyle(
                              fontSize: isLargeScreen ? 16 : 14,
                              fontWeight: FontWeight.bold,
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
        }
      ),
      // Add logo at bottom right corner
      floatingActionButton: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Image.asset(
          'assets/logo.png',
          width: 80,
          height: 80,
          errorBuilder: (context, error, stackTrace) {
            // Fallback to icon if logo doesn't load
            return Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: colors['accent']?.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.business,
                size: 40,
                color: colors['accent'],
              ),
            );
          },
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}
