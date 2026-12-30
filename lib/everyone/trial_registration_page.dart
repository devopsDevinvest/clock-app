import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/theme_provider.dart';
import '../language/language_provider.dart';
import '../language/translations.dart';
import '../widgets/app_header.dart';
import '../api_constants.dart';
import '../admin/admin_page.dart';
import 'login_page.dart';

class TrialRegistrationPage extends StatefulWidget {
  const TrialRegistrationPage({super.key});

  @override
  TrialRegistrationPageState createState() => TrialRegistrationPageState();
}

class TrialRegistrationPageState extends State<TrialRegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _companyNameController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _companyNameController.dispose();
    super.dispose();
  }

  Future<void> _createTrialCompany() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      try {
        final companyName = _companyNameController.text.trim();

        final response = await http.post(
          Uri.parse(ApiConstants.trialCompany),
          headers: {
            'Content-Type': 'application/json',
          },
          body: json.encode({
            'name': companyName,
          }),
        );

        if (response.statusCode == 201) {
          final data = json.decode(response.body);
          if (mounted) {
            _showSuccessDialog(data);
          }
        } else {
          String errorMessage = Translations.get('failed_create_trial_company', language: Provider.of<LanguageProvider>(context, listen: false).currentLanguage)
            + ' (Status: ${response.statusCode})';
          try {
            if (response.body.trim().startsWith('{')) {
              final errorData = json.decode(response.body);
              errorMessage = errorData['error'] ?? errorMessage;
            }
          } catch (_) {}
          throw Exception(errorMessage);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${Translations.get('error', language: Provider.of<LanguageProvider>(context, listen: false).currentLanguage)}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }

  void _showSuccessDialog(Map<String, dynamic> companyData) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return _AdminRegistrationDialog(companyData: companyData);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final languageProvider = Provider.of<LanguageProvider>(context);
    final lang = languageProvider.currentLanguage;
    final colors = themeProvider.colors;

    return Scaffold(
      appBar: AppHeader(
        companyName: Translations.get('trial_registration', language: lang),
        onLogout: () {},
        showLogoutButton: false,
        actions: [], // No additional actions needed
      ),
      backgroundColor: colors['background'],
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isLargeScreen = constraints.maxWidth > 600;
          final contentWidth = isLargeScreen ? 550.0 : constraints.maxWidth;

          return Container(
            width: double.infinity,
            padding: EdgeInsets.all(isLargeScreen ? 24.0 : 16.0),
            child: Center(
              child: SingleChildScrollView(
                child: Container(
                  constraints: BoxConstraints(maxWidth: contentWidth),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Trial icon
                      Icon(
                        Icons.business_outlined,
                        size: isLargeScreen ? 100 : 80,
                        color: colors['accent'],
                      ),
                      SizedBox(height: isLargeScreen ? 32 : 24),

                      // Trial registration card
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
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  Translations.get('start_free_trial', language: lang),
                                  style: TextStyle(
                                    fontSize: isLargeScreen ? 28 : 24,
                                    fontWeight: FontWeight.bold,
                                    color: colors['textColor'],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isLargeScreen ? 12 : 8),
                                Text(
                                  Translations.get('trial_description', language: lang),
                                  style: TextStyle(
                                    fontSize: isLargeScreen ? 16 : 14,
                                    color: colors['textColor']!.withValues(alpha: 0.7),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: isLargeScreen ? 32 : 24),

                                // Company name field
                                TextFormField(
                                  controller: _companyNameController,
                                  style: TextStyle(color: colors['textColor']),
                                  decoration: InputDecoration(
                                    labelText: Translations.get('company_name', language: lang),
                                    hintText: Translations.get('enter_company_name', language: lang),
                                    prefixIcon: Icon(Icons.business, color: colors['accent']),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: colors['accent']!.withValues(alpha: 0.3)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: colors['accent']!, width: 2),
                                    ),
                                    filled: true,
                                    fillColor: colors['cardBackground'],
                                    labelStyle: TextStyle(color: colors['textColor']),
                                    hintStyle: TextStyle(color: colors['textColor']!.withValues(alpha: 0.5)),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return Translations.get('company_name_required', language: lang);
                                    }
                                    if (value.trim().length < 2) {
                                      return Translations.get('company_name_min_length', language: lang);
                                    }
                                    return null;
                                  },
                                ),

                                SizedBox(height: isLargeScreen ? 32 : 24),

                                // Features info
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: colors['accent']!.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: colors['accent']!.withValues(alpha: 0.3)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        Translations.get('trial_includes', language: lang),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: colors['textColor'],
                                          fontSize: 16,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ...Translations.get('trial_features', language: lang)
                                        .split('|')
                                        .map((feature) => Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                          child: Row(
                                            children: [
                                              Icon(Icons.check_circle_outline, color: Colors.green, size: 16),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  feature.trim(),
                                                  style: TextStyle(color: colors['textColor']),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ))
                                        .toList(),
                                    ],
                                  ),
                                ),

                                SizedBox(height: isLargeScreen ? 32 : 24),

                                // Create trial button
                                SizedBox(
                                  height: isLargeScreen ? 56 : 48,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _createTrialCompany,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: colors['accent'],
                                      foregroundColor: colors['textColor'],
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      elevation: 2,
                                    ),
                                    child: _isLoading
                                        ? CircularProgressIndicator(color: colors['textColor'])
                                        : Text(
                                            Translations.get('start_30_day_trial', language: lang),
                                            style: TextStyle(
                                              fontSize: isLargeScreen ? 18 : 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      SizedBox(height: isLargeScreen ? 32 : 24),

                      // Back to login link
                      TextButton(
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (context) => const LoginPage()),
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
                          Translations.get('back_to_login', language: lang),
                          style: TextStyle(
                            fontSize: isLargeScreen ? 16 : 14,
                          ),
                        ),
                      ),
                    ],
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

class _AdminRegistrationDialog extends StatefulWidget {
  final Map<String, dynamic> companyData;
  
  const _AdminRegistrationDialog({required this.companyData});

  @override
  _AdminRegistrationDialogState createState() => _AdminRegistrationDialogState();
}

class _AdminRegistrationDialogState extends State<_AdminRegistrationDialog> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _registerAdmin() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      try {
        final response = await http.post(
          Uri.parse(ApiConstants.registerAdmin),
          headers: {
            'Content-Type': 'application/json',
          },
          body: json.encode({
            'first_name': _firstNameController.text.trim(),
            'last_name': _lastNameController.text.trim(),
            'email': _emailController.text.trim(),
            'password': _passwordController.text,
            'company_id': widget.companyData['id'],
          }),
        );

        if (response.statusCode == 201) {
          final data = json.decode(response.body);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('token', data['token']);
          await prefs.setString('email', data['email'] ?? _emailController.text.trim());
          await prefs.setInt('userId', data['userId']);
          await prefs.setString('companyId', data['companyId'].toString());
          await prefs.setString('role', data['role']);
          await prefs.setString('firstName', data['first_name']);
          await prefs.setString('lastName', data['last_name']);

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(Translations.get('admin_account_created_success', language: Provider.of<LanguageProvider>(context, listen: false).currentLanguage)),
                backgroundColor: Colors.green,
              ),
            );
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const AdminPage()),
              (route) => false,
            );
          }
        } else {
          String errorMessage = Translations.get('failed_register_admin', language: Provider.of<LanguageProvider>(context, listen: false).currentLanguage)
            + ' (Status: ${response.statusCode})';
          try {
            if (response.body.trim().startsWith('{')) {
              final errorData = json.decode(response.body);
              errorMessage = errorData['error'] ?? errorMessage;
            }
          } catch (_) {}
          throw Exception(errorMessage);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${Translations.get('registration_error', language: Provider.of<LanguageProvider>(context, listen: false).currentLanguage)}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final languageProvider = Provider.of<LanguageProvider>(context);
    final lang = languageProvider.currentLanguage;
    final colors = themeProvider.colors;

    return AlertDialog(
      backgroundColor: colors['cardBackground'],
      title: Row(
        children: [
          Icon(Icons.check_circle, color: Colors.green, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              Translations.get('trial_company_created', language: lang),
              style: TextStyle(color: colors['textColor']),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: MediaQuery.of(context).size.width * 0.8,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Company info
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors['accent']!.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors['accent']!.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Translations.get('company_details', language: lang),
                        style: TextStyle(
                          fontWeight: FontWeight.bold, 
                          fontSize: 16,
                          color: colors['textColor'],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${Translations.get('company_name', language: lang)}: ${widget.companyData['name']}',
                        style: TextStyle(color: colors['textColor']),
                      ),
                      Text(
                        '${Translations.get('company_id', language: lang)}: ${widget.companyData['id']}',
                        style: TextStyle(color: colors['textColor']),
                      ),
                      Text(
                        '${Translations.get('trial_days_remaining', language: lang)}: ${widget.companyData['days_remaining']}',
                        style: TextStyle(color: colors['textColor']),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // Registration form
                Text(
                  Translations.get('create_admin_account', language: lang),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: colors['textColor'],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  Translations.get('create_admin_account_description', language: lang),
                  style: TextStyle(
                    fontSize: 14,
                    color: colors['textColor']?.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 16),

                // First Name
                TextFormField(
                  controller: _firstNameController,
                  style: TextStyle(color: colors['textColor']),
                  decoration: InputDecoration(
                    labelText: Translations.get('first_name', language: lang),
                    labelStyle: TextStyle(color: colors['textColor']),
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person, color: colors['accent']),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return Translations.get('first_name_required', language: lang);
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Last Name
                TextFormField(
                  controller: _lastNameController,
                  style: TextStyle(color: colors['textColor']),
                  decoration: InputDecoration(
                    labelText: Translations.get('last_name', language: lang),
                    labelStyle: TextStyle(color: colors['textColor']),
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person_outline, color: colors['accent']),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return Translations.get('last_name_required', language: lang);
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Email
                TextFormField(
                  controller: _emailController,
                  style: TextStyle(color: colors['textColor']),
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: Translations.get('email', language: lang),
                    labelStyle: TextStyle(color: colors['textColor']),
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email, color: colors['accent']),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return Translations.get('email_required', language: lang);
                    }
                    if (!value.contains('@')) {
                      return Translations.get('invalid_email_address', language: lang);
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Password
                TextFormField(
                  controller: _passwordController,
                  style: TextStyle(color: colors['textColor']),
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: Translations.get('password', language: lang),
                    labelStyle: TextStyle(color: colors['textColor']),
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.lock, color: colors['accent']),
                    helperText: Translations.get('password_requirements', language: lang),
                    helperStyle: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword ? Icons.visibility : Icons.visibility_off,
                        color: colors['accent'],
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return Translations.get('password_required', language: lang);
                    }
                    if (value.length < 8) {
                      return Translations.get('password_min_length', language: lang);
                    }
                    if (!value.contains(RegExp(r'[A-Za-z]')) || !value.contains(RegExp(r'[0-9]'))) {
                      return Translations.get('password_must_contain_letter_and_number', language: lang);
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Confirm Password
                TextFormField(
                  controller: _confirmPasswordController,
                  style: TextStyle(color: colors['textColor']),
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: Translations.get('confirm_password', language: lang),
                    labelStyle: TextStyle(color: colors['textColor']),
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(Icons.lock_outline, color: colors['accent']),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword ? Icons.visibility : Icons.visibility_off,
                        color: colors['accent'],
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return Translations.get('confirm_password_required', language: lang);
                    }
                    if (value != _passwordController.text) {
                      return Translations.get('passwords_do_not_match', language: lang);
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const LoginPage()),
              (route) => false,
            );
          },
          child: Text(
            Translations.get('skip_create_later', language: lang),
            style: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
          ),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _registerAdmin,
          style: ElevatedButton.styleFrom(
            backgroundColor: colors['accent'],
            foregroundColor: colors['textColor'],
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(Translations.get('create_admin_account', language: lang)),
        ),
      ],
    );
  }
}
       
