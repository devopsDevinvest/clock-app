import '../widgets/clock_dial.dart';
import '../theme/app_theme.dart';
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
              Icon(Icons.warning_amber, color: AppColors.warning, size: 32),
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
                    color: AppColors.warning,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.warning),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Company: ${errorData['company_name']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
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
                    backgroundColor: AppColors.info,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors['accent'],
                foregroundColor: colors['onAccent'],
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
          final form = Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: _buildForm(colors, langProvider),
              ),
            ),
          );
          if (constraints.maxWidth < 900) return form;

          return Row(
            children: [
              Expanded(
                child: ColoredBox(
                  color: const Color(0xFF0B4F54),
                  child: Center(
                    child: ClockDial(
                      size: (constraints.maxHeight * 0.55).clamp(240.0, 460.0),
                      color: const Color(0xFF9CC9C9),
                      handColor: const Color(0xFFF7F5F1),
                    ),
                  ),
                ),
              ),
              Expanded(child: form),
            ],
          );
        },
      ),
    );
  }

  Widget _buildForm(Map<String, Color> colors, LanguageProvider langProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          // The image has transparent margins, so nudge it to line up with the text
          child: Transform.translate(
            offset: const Offset(-15, 0),
            child: Image.asset(
            'assets/logo.png',
            height: 56,
            errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
          ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          langProvider.getText('welcome_back'),
          style: TextStyle(
            fontSize: 34,
            height: 1.15,
            letterSpacing: -1,
            fontWeight: FontWeight.w600,
            color: colors['textColor'],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          langProvider.getText('sign_in_prompt'),
          style: TextStyle(fontSize: 15, color: colors['muted']),
        ),
        const SizedBox(height: 32),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: langProvider.getText('email'),
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _passwordController,
          obscureText: true,
          onSubmitted: (_) => _login(),
          decoration: InputDecoration(
            labelText: langProvider.getText('password'),
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _rememberMe,
          onChanged: (value) => setState(() => _rememberMe = value ?? false),
          title: Text(langProvider.getText('remember_me'),
              style: TextStyle(fontSize: 14, color: colors['textColor'])),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : ElevatedButton(
                  onPressed: _login,
                  child: Text(langProvider.getText('sign_in'),
                      style: const TextStyle(fontSize: 15)),
                ),
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const CompanyIdPage()),
          ),
          child: Text(langProvider.getText('register_prompt')),
        ),
        TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const TrialRegistrationPage()),
          ),
          child: Text(langProvider.getText('start_free_trial')),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}
