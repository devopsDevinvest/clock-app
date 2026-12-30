import 'package:flutter/material.dart';
import 'dart:core';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:logging/logging.dart';
import '../everyone/login_page.dart';
import '../everyone/tech_stack_page.dart';
import 'user_work_times_page.dart';
import '../main.dart';
import 'admin_scheme_page.dart';
import 'create_year_page.dart';
import 'edit_year_page.dart';
import 'generate_pdf_page.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../language/language_provider.dart';
import '../api_constants.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final Logger _logger = Logger('AdminPageState');
  List<Map<String, dynamic>> users = [];
  bool isLoading = true;
  String companyName = '';
  String userName = '';
  String companyId = ''; // Add this line
  int workerLimit = 0; // <-- Add this line
  String logoPath = ''; // <-- Add this line
  final TextEditingController _userSearchController = TextEditingController();
  List<Map<String, dynamic>> _filteredUsers = [];
  bool _showCompanyId = false; // Add this state variable

  @override
  void initState() {
    super.initState();
    _userSearchController.addListener(_onUserSearchChanged);
    _fetchUsers();
    _loadCompanyAndUserInfo();
  }

  @override
  void dispose() {
    _userSearchController.dispose();
    super.dispose();
  }

  void _onUserSearchChanged() {
    _applyUserSearchFilter();
  }

  void _applyUserSearchFilter() {
    final query = _userSearchController.text.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredUsers = List<Map<String, dynamic>>.from(users);
      } else {
        _filteredUsers = users.where((user) {
          final firstName = (user['first_name'] ?? '').toString().toLowerCase();
          final lastName = (user['last_name'] ?? '').toString().toLowerCase();
          final email = (user['email'] ?? '').toString().toLowerCase();
          return firstName.contains(query) ||
              lastName.contains(query) ||
              email.contains(query);
        }).toList();
      }
    });
  }

  Future<void> _loadCompanyAndUserInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final companyIdFromPrefs = prefs.getString('companyId');
      final token = prefs.getString('token');

      _logger.info('Loading company info for companyId: $companyIdFromPrefs');

      if (companyIdFromPrefs != null && token != null) {
        // Fetch company name
        final companyResponse = await http.get(
          Uri.parse(ApiConstants.companyById(companyIdFromPrefs)),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token'
          },
        );

        // Fetch user info
        final userResponse = await http.get(
          Uri.parse(ApiConstants.userMe),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token'
          },
        );

        if (!mounted) return;

        if (companyResponse.statusCode == 200) {
          final companyData = json.decode(companyResponse.body);
          setState(() {
            companyName = companyData['name'] ?? '';
            workerLimit = companyData['worker_limit'] ?? 0; // <-- Add this line
            logoPath = companyData['logo_path'] ?? ''; // <-- Add this line
            companyId = companyIdFromPrefs; // Store the company ID from SharedPreferences
          });
        }

        if (userResponse.statusCode == 200) {
          final userData = json.decode(userResponse.body);
          setState(() {
            userName = userData['first_name'] ?? '';
          });
        }
      }
    } catch (e) {
      _logger.severe('Error loading company name or user info: $e');
    }
  }

  Future<void> _fetchUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final response = await http.get(
      Uri.parse(ApiConstants.users),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (!mounted) return; // Add mounted check

    if (response.statusCode == 200) {
      setState(() {
        users = List<Map<String, dynamic>>.from(json.decode(response.body));
        users.sort(
            (a, b) => a['role'] == 'admin' ? -1 : 1); // Sort users by role
        isLoading = false;
        _applyUserSearchFilter(); // Filter after fetching
      });
    } else {
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('failed_load_users'))),
      );
    }
  }

  Future<void> _logout() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();

  if (!mounted) return; // Add mounted check

  // Replace pushReplacement with pushAndRemoveUntil to clear the navigation stack
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (context) => const LoginPage()),
    (route) => false, // This predicate removes all previous routes
  );
  }

  // Add this method to the _AdminPageState class
Future<void> _showChangePasswordDialog(int userId, String userName) async {
  final TextEditingController passwordController = TextEditingController();
  final formKey = GlobalKey<FormState>();

  final bool? result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) {
      final themeProvider = Provider.of<ThemeProvider>(context);
      final colors = themeProvider.colors;
      final langProvider = Provider.of<LanguageProvider>(context);
      
      return AlertDialog(
        backgroundColor: colors['cardBackground'],
        title: Text('${langProvider.getText('change_password')} $userName', 
          style: TextStyle(color: colors['textColor'])),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: passwordController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: langProvider.getText('new_password'),
              labelStyle: TextStyle(color: colors['textColor']),
              helperText: langProvider.getText('password_requirements'),
              helperStyle: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: colors['accent']!),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: colors['accent']!, width: 2),
              ),
            ),
            style: TextStyle(color: colors['textColor']),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return langProvider.getText('please_enter_password');
              }
              if (value.length < 8) {
                return langProvider.getText('password_min_8_chars');
              }
              if (!value.contains(RegExp(r'[A-Za-z]')) || !value.contains(RegExp(r'[0-9]'))) {
                return langProvider.getText('password_must_contain_letter_and_number');
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(langProvider.getText('cancel'), style: TextStyle(color: colors['accent'])),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(context).pop(true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors['accent'],
            ),
            child: Text(langProvider.getText('change_password'), style: TextStyle(color: colors['textColor'])),
          ),
        ],
      );
    },
  );

  if (result == true) {
    await _updateUserPassword(userId, passwordController.text, userName);
  }
}

Future<void> _updateUserPassword(int userId, String newPassword, String userName) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    
    final response = await http.put(
      Uri.parse(ApiConstants.userById(userId)),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({
        'password': newPassword,
      }),
    );

    if (!mounted) return;

    if (response.statusCode == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Password updated for $userName')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update password: ${response.body}')),
      );
    }
  } catch (e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Error: $e')),
    );
  }
}

Future<void> _deleteUser(int userId, String userName) async {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    // Show confirmation dialog
    final bool confirm = await showDialog(
          context: context,
          builder: (BuildContext context) {
            final themeProvider = Provider.of<ThemeProvider>(context);
            final colors = themeProvider.colors;
            final langProvider = Provider.of<LanguageProvider>(context);
            return AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Text(
                langProvider.getText('confirm_delete'),
                style: TextStyle(color: colors['textColor']),
              ),
              content: Text(
                '${langProvider.getText('delete_user_confirmation')} $userName?',
                style: TextStyle(color: colors['textColor']),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    langProvider.getText('cancel'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(
                    langProvider.getText('delete'),
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirm) return;

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    final response = await http.delete(
      Uri.parse(ApiConstants.userById(userId)),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (!mounted) return;

    if (response.statusCode == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(langProvider.getText('user_deleted')),
          backgroundColor: colors['accent'],
        ),
      );
      _fetchUsers(); // Refresh the list
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(langProvider.getText('failed_delete_user')),
          backgroundColor: colors['workSickLeave'],
        ),
      );
    }
  }

  Future<void> _showAddUserDialog() async {
    final TextEditingController firstNameController = TextEditingController();
    final TextEditingController lastNameController = TextEditingController();
    final TextEditingController emailController = TextEditingController();
    final TextEditingController passwordController = TextEditingController();
    String selectedRole = 'worker';
    final formKey = GlobalKey<FormState>();

    // Check current user's role
    final prefs = await SharedPreferences.getInstance();
    final currentUserRole = prefs.getString('role') ?? 'admin';

    final bool? result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            final themeProvider = Provider.of<ThemeProvider>(context);
            final colors = themeProvider.colors;
            final langProvider = Provider.of<LanguageProvider>(context);
            
            return AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Text(
                langProvider.getText('add_new_user'),
                style: TextStyle(color: colors['textColor']),
              ),
              content: SizedBox(
                width: MediaQuery.of(context).size.width * 0.8,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: firstNameController,
                        decoration: InputDecoration(
                          labelText: langProvider.getText('first_name'),
                          prefixIcon: Icon(Icons.person, color: colors['accent']),
                          labelStyle: TextStyle(color: colors['textColor']),
                          border: const OutlineInputBorder(),
                        ),
                        style: TextStyle(color: colors['textColor']),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return langProvider.getText('all_fields_required');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: lastNameController,
                        decoration: InputDecoration(
                          labelText: langProvider.getText('last_name'),
                          prefixIcon: Icon(Icons.person_outline, color: colors['accent']),
                          labelStyle: TextStyle(color: colors['textColor']),
                          border: const OutlineInputBorder(),
                        ),
                        style: TextStyle(color: colors['textColor']),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return langProvider.getText('all_fields_required');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: emailController,
                        decoration: InputDecoration(
                          labelText: langProvider.getText('email'),
                          prefixIcon: Icon(Icons.email, color: colors['accent']),
                          labelStyle: TextStyle(color: colors['textColor']),
                          border: const OutlineInputBorder(),
                        ),
                        style: TextStyle(color: colors['textColor']),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return langProvider.getText('all_fields_required');
                          }
                          if (!value.contains('@')) {
                            return langProvider.getText('invalid_email');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: langProvider.getText('password'),
                          prefixIcon: Icon(Icons.lock, color: colors['accent']),
                          labelStyle: TextStyle(color: colors['textColor']),
                          border: const OutlineInputBorder(),
                          helperText: langProvider.getText('password_requirements'),
                          helperStyle: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
                        ),
                        style: TextStyle(color: colors['textColor']),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return langProvider.getText('all_fields_required');
                          }
                          if (value.length < 8) {
                            return langProvider.getText('password_min_8_chars');
                          }
                          if (!value.contains(RegExp(r'[A-Za-z]')) || !value.contains(RegExp(r'[0-9]'))) {
                            return langProvider.getText('password_must_contain_letter_and_number');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedRole,
                        decoration: InputDecoration(
                          labelText: langProvider.getText('select_role'),
                          prefixIcon: Icon(Icons.admin_panel_settings, color: colors['accent']),
                          labelStyle: TextStyle(color: colors['textColor']),
                          border: const OutlineInputBorder(),
                        ),
                        dropdownColor: colors['cardBackground'],
                        style: TextStyle(color: colors['textColor']),
                        items: [
                          DropdownMenuItem(
                            value: 'worker',
                            child: Text(langProvider.getText('worker')),
                          ),
                          // Allow both admins and superadmins to create admin users
                          if (currentUserRole == 'admin' || currentUserRole == 'superadmin')
                            DropdownMenuItem(
                              value: 'admin',
                              child: Text(langProvider.getText('admin')),
                            ),
                        ],
                        onChanged: (String? newValue) {
                          if (newValue != null) {
                            setState(() {
                              selectedRole = newValue;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  child: Text(
                    langProvider.getText('cancel'),
                    style: TextStyle(color: colors['accent']),
                  ),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors['accent'],
                    foregroundColor: colors['textColor'],
                  ),
                  child: Text(langProvider.getText('create_user')),
                  onPressed: () {
                    if (formKey.currentState!.validate()) {
                      Navigator.of(context).pop(true);
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      await _createUser(
        firstNameController.text,
        lastNameController.text,
        emailController.text,
        passwordController.text,
        selectedRole,
      );
    }
  }

  Future<void> _createUser(String firstName, String lastName, String email, String password, String role) async {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('Authentication token is missing');
      }

      final response = await http.post(
        Uri.parse(ApiConstants.addUser),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'first_name': firstName,
          'last_name': lastName,
          'email': email,
          'password': password,
          'role': role,
        }),
      );

      if (!mounted) return;

      if (response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(langProvider.getText('user_created_success')),
            backgroundColor: Colors.green,
          ),
        );
        _fetchUsers(); // Refresh the users list
      } else {
        String errorMessage = langProvider.getText('failed_create_user');
        try {
          if (response.body.trim().startsWith('{')) {
            final errorData = json.decode(response.body);
            errorMessage = errorData['error'] ?? errorMessage;
            
            // Handle specific error cases
            if (errorMessage.contains('Email already exists')) {
              errorMessage = langProvider.getText('email_already_exists');
            }
          }
        } catch (_) {
          errorMessage = '${langProvider.getText('failed_create_user')}: ${response.statusCode}';
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${langProvider.getText('error')}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showHelpDialog() {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: colors['background'],
          title: Row(
            children: [
              Icon(Icons.help_outline, color: colors['accent']),
              const SizedBox(width: 8),
              Text(
                langProvider.getText('app_instructions'),
                style: TextStyle(color: colors['textColor']),
              ),
            ],
          ),
          content: Container(
            constraints: const BoxConstraints(maxWidth: 500, maxHeight: 600),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    langProvider.getText('help_getting_started'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colors['accent'],
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  _buildHelpSection(
                    langProvider.getText('help_create_years'),
                    langProvider.getText('help_create_years_desc'),
                    Icons.calendar_today,
                    colors,
                  ),
                  
                  _buildHelpSection(
                    langProvider.getText('help_ob_settings'),
                    langProvider.getText('help_ob_settings_desc'),
                    Icons.settings,
                    colors,
                  ),
                  
                  _buildHelpSection(
                    langProvider.getText('help_worker_management'),
                    langProvider.getText('help_worker_management_desc'),
                    Icons.people,
                    colors,
                  ),
                  
                  _buildHelpSection(
                    langProvider.getText('help_schedule_management'),
                    langProvider.getText('help_schedule_management_desc'),
                    Icons.schedule,
                    colors,
                  ),
                  
                  _buildHelpSection(
                    langProvider.getText('help_time_tracking'),
                    langProvider.getText('help_time_tracking_desc'),
                    Icons.access_time,
                    colors,
                  ),
                  
                  _buildHelpSection(
                    langProvider.getText('help_reports'),
                    langProvider.getText('help_reports_desc'),
                    Icons.picture_as_pdf,
                    colors,
                  ),
                  
                  const SizedBox(height: 16),
                  Text(
                    langProvider.getText('help_key_features'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: colors['accent'],
                    ),
                  ),
                  const SizedBox(height: 8),
                  
                  // Parse the features list and display as bullet points
                  ...langProvider.getText('help_features_list').split('|').map((feature) =>
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        feature,
                        style: TextStyle(color: colors['textColor']),
                      ),
                    ),
                  ).toList(),
                  
                  const SizedBox(height: 24),
                  
                  // Tech Stack button
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          colors['accent']!.withValues(alpha: 0.1),
                          colors['accent']!.withValues(alpha: 0.05),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors['accent']!.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.code, color: colors['accent'], size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Technology Stack',
                                style: TextStyle(
                                  color: colors['textColor'],
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'View the technologies powering this app',
                                style: TextStyle(
                                  color: colors['textColor']!.withValues(alpha: 0.7),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios, color: colors['accent'], size: 16),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const TechStackPage()),
                );
              },
              icon: Icon(Icons.code, color: colors['accent'], size: 18),
              label: Text(
                'Tech Stack',
                style: TextStyle(color: colors['accent']),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                langProvider.getText('got_it'),
                style: TextStyle(color: colors['accent']),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHelpSection(String title, String description, IconData icon, Map<String, Color> colors) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colors['accent'], size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors['textColor'],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Text(
              description,
              style: TextStyle(
                fontSize: 14,
                color: colors['textColor']?.withOpacity(0.8),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);
    
    // Get screen width for responsive layout
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;
    
    return FutureBuilder<SharedPreferences>(
      future: SharedPreferences.getInstance(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final prefs = snapshot.data!;
        final role = prefs.getString('role');

        if (role != 'admin') {
          // Redirect non-admin users to the main page
          Future.microtask(() => Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                    builder: (context) =>
                        const MyHomePage(title: 'Clock In/Out App')),
              ));
          return const Center(child: CircularProgressIndicator());
        }

        // --- Insert worker count display here ---
        final int workerCount = users.where((u) => u['role'] == 'worker').length;

        return Scaffold(
          appBar: AppHeader(
            companyName: companyName,
            userName: userName,
            onLogout: _logout,
            actions: [],
            logoPath: logoPath, // <-- Pass logoPath to AppHeader
          ),
          body: isLoading
              ? Center(child: CircularProgressIndicator(color: colors['accent']))
              : Stack(
                  children: [
                    Container(
                      color: colors['background'],
                      child: isWideScreen
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Left: Search bar + user grid
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Worker count display
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                                        child: Row(
                                          children: [
                                            Icon(Icons.people, color: colors['accent']),
                                            const SizedBox(width: 8),
                                            Text(
                                              '${langProvider.getText('workers')}: $workerCount/${workerLimit > 0 ? workerLimit : "?"}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: workerLimit > 0 && workerCount >= workerLimit
                                                    ? Colors.red
                                                    : Colors.green,
                                                fontSize: 16,
                                              ),
                                            ),
                                            if (workerLimit > 0 && workerCount >= workerLimit) ...[
                                              const SizedBox(width: 12),
                                              Flexible(
                                                child: Text(
                                                  langProvider.getText('change_subscription_to_add_workers'),
                                                  style: TextStyle(
                                                    color: Colors.red[700],
                                                    fontWeight: FontWeight.w500,
                                                    fontSize: 14,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      // Search bar
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                                        child: SizedBox(
                                          width: 400,
                                          child: TextField(
                                            controller: _userSearchController,
                                            decoration: InputDecoration(
                                              labelText: langProvider.getText('search_users'),
                                              prefixIcon: Icon(Icons.search, color: colors['accent']),
                                              border: const OutlineInputBorder(),
                                              labelStyle: TextStyle(color: colors['textColor']),
                                            ),
                                            style: TextStyle(color: colors['textColor']),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      // User grid
                                      Expanded(
                                        child: _buildUserGrid(colors, langProvider),
                                      ),
                                    ],
                                  ),
                                ),
                                // Right: Admin actions sidebar
                                Container(
                                  width: 300,
                                  height: double.infinity,
                                  decoration: BoxDecoration(
                                    color: colors['cardBackground'],
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black,
                                        blurRadius: 5,
                                        offset: const Offset(-2, 0),
                                      ),
                                    ],
                                  ),
                                  child: _buildActionPanel(colors, langProvider),
                                ),
                              ],
                            )
                          : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Worker count display
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                            child: Row(
                              children: [
                                Icon(Icons.people, color: colors['accent']),
                                const SizedBox(width: 8),
                                Text(
                                  '${langProvider.getText('workers')}: $workerCount/${workerLimit > 0 ? workerLimit : "?"}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: workerLimit > 0 && workerCount >= workerLimit
                                        ? Colors.red
                                        : Colors.green,
                                    fontSize: 16,
                                  ),
                                ),
                                // Show subscription message if at or above limit
                                if (workerLimit > 0 && workerCount >= workerLimit) ...[
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: Text(
                                      langProvider.getText('change_subscription_to_add_workers'),
                                      style: TextStyle(
                                        color: Colors.red[700],
                                        fontWeight: FontWeight.w500,
                                        fontSize: 14,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // --- User search input ---
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: TextField(
                              controller: _userSearchController,
                              decoration: InputDecoration(
                                labelText: langProvider.getText('search_users'),
                                prefixIcon: Icon(Icons.search, color: colors['accent']),
                                border: const OutlineInputBorder(),
                                labelStyle: TextStyle(color: colors['textColor']),
                              ),
                              style: TextStyle(color: colors['textColor']),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // ...existing code for layout...
                          Expanded(
                            child: isWideScreen 
                              // Wide screen layout with side panel
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Main content area - user grid
                                    Expanded(
                                      flex: 3,
                                      child: _buildUserGrid(colors, langProvider),
                                    ),
                                    
                                    // Side panel with action buttons
                                    Container(
                                      width: 300, // Increased from 250 to 300
                                      height: double.infinity,
                                      decoration: BoxDecoration(
                                        color: colors['cardBackground'],
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black,
                                            blurRadius: 5,
                                            offset: const Offset(-2, 0),
                                          ),
                                        ],
                                      ),
                                      child: _buildActionPanel(colors, langProvider),
                                    ),
                                  ],
                                )
                              // Mobile layout with list view and floating action buttons
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: _filteredUsers.length,
                                  separatorBuilder: (context, index) =>
                                      const Divider(height: 2),
                                  itemBuilder: (context, index) => _buildUserCard(_filteredUsers[index], colors, langProvider),
                                ),
                          ),
                        ],
                      ),
                    ),
                    // Help button positioned in bottom right
                    Positioned(
                      bottom: 20,
                      right: 20,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Company ID display (tap to toggle)
                          if (_showCompanyId)
                            Container(
                              margin: const EdgeInsets.only(right: 12),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: colors['cardBackground'],
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: colors['accent']!, width: 1),
                              ),
                              child: Text(
                                '${langProvider.getText('company_id')}: $companyId',
                                style: TextStyle(
                                  color: colors['textColor'],
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          // Tap to show/hide company ID
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _showCompanyId = !_showCompanyId;
                              });
                            },
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: colors['accent']?.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: colors['accent']!, width: 1),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.info_outline,
                                    size: 14,
                                    color: colors['accent'],
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _showCompanyId ? langProvider.getText('company_id') : langProvider.getText('tap_for_id'),
                                    style: TextStyle(
                                      color: colors['accent'],
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Help button
                          FloatingActionButton(
                            onPressed: _showHelpDialog,
                            backgroundColor: colors['accent'],
                            foregroundColor: colors['textColor'],
                            child: const Icon(Icons.help_outline),
                            tooltip: langProvider.getText('help'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
          // Only show floating action buttons on mobile screens
          floatingActionButton: isWideScreen 
              ? null 
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10.0),
                  child: _buildActionButtons(colors, langProvider),
                ),
        );
      },
    );
  }

  // New method to build user grid for wide screens
  Widget _buildUserGrid(Map<String, Color> colors, LanguageProvider langProvider) {
    final screenWidth = MediaQuery.of(context).size.width;
    final crossAxisCount = screenWidth > 1200 ? 3 : 2;
    
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: 2.2,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
      ),
      itemCount: _filteredUsers.length,
      itemBuilder: (context, index) => _buildUserCard(_filteredUsers[index], colors, langProvider),
    );
  }

  // Extract user card building to a separate method
  Widget _buildUserCard(Map<String, dynamic> user, Map<String, Color> colors, LanguageProvider langProvider) {
    final bool isAdmin = user['role'] == 'admin';
    
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: colors['cardBackground'],
      elevation: isAdmin ? 1 : 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isAdmin
              ? Colors.grey[400]! // Use a neutral color for admin border
              : colors['accent']!,
          width: 1.0,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: isAdmin
              ? Colors.grey[400]! // Use a neutral color for admin avatar
              : colors['accent'],
          child: Icon(
            isAdmin ? Icons.admin_panel_settings : Icons.person,
            color: colors['textColor'],
          ),
        ),
        title: Text(
          '${user['first_name']} ${user['last_name']}',
          style: TextStyle(
            color: colors['textColor'],
            fontWeight: isAdmin ? FontWeight.bold : FontWeight.normal,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(user['email'], style: TextStyle(color: colors['textColor']!)),
            const SizedBox(height: 4),
            Text(
              isAdmin 
                ? langProvider.getText('administrator') 
                : langProvider.getText('worker'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isAdmin
                    ? Colors.red[700]
                    : Colors.green[700],
              ),
            ),
          ],
        ),
        isThreeLine: true,
        trailing: isAdmin
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.edit,
                      color: colors['accent'],
                      size: 20,
                    ),
                    onPressed: () => _showChangePasswordDialog(
                      user['id'],
                      '${user['first_name']} ${user['last_name']}',
                    ),
                    tooltip: langProvider.getText('change_password_tooltip'),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete,
                      color: Colors.red,
                    ),
                    onPressed: () => _deleteUser(
                      user['id'],
                      '${user['first_name']} ${user['last_name']}',
                    ),
                    tooltip: langProvider.getText('delete_tooltip'),
                  ),
                ],
              ),
        onTap: isAdmin
            ? null
            : () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => UserWorkTimesPage(
                      userId: user['id'] as int,
                      userName:
                          '${user['first_name']} ${user['last_name']}',
                    ),
                  ),
                );
              },
      ),
    );
  }

  // Side panel for wide screen layout
  Widget _buildActionPanel(Map<String, Color> colors, LanguageProvider langProvider) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Panel header
          Text(
            langProvider.getText('admin_actions'),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: colors['textColor'],
            ),
          ),
          const SizedBox(height: 8),
          Divider(color: colors['accent'], thickness: 2),
          const SizedBox(height: 20),
          
          // Add User button
          _buildActionButton(
            icon: Icons.person_add,
            label: langProvider.getText('add_user'),
            color: Colors.green,
            textColor: Colors.white,
            onPressed: _showAddUserDialog,
          ),
          const SizedBox(height: 16),
          
          // Action buttons - same as floating action buttons but styled for side panel
          _buildActionButton(
            icon: Icons.calendar_month,
            label: langProvider.getText('view_edit_schedule'),
            color: colors['accent']!,
            textColor: colors['textColor']!,
            onPressed: () {
              try {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AdminSchemePage()),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${langProvider.getText('error')}: $e')),
                );
              }
            },
          ),
          const SizedBox(height: 16),
          
          _buildActionButton(
            icon: Icons.picture_as_pdf,
            label: langProvider.getText('generate_pdf'),
            color: colors['accent']!,
            textColor: colors['textColor']!,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const GeneratePdfPage()),
              );
            },
          ),
          const SizedBox(height: 16),
          
          _buildActionButton(
            icon: Icons.add_circle_outline,
            label: langProvider.getText('create_year'),
            color: colors['accent']!,
            textColor: colors['textColor']!,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const CreateYearPage()),
              );
            },
          ),
          const SizedBox(height: 16),
          
          _buildActionButton(
            icon: Icons.edit_calendar,
            label: langProvider.getText('edit_year'),
            color: colors['accent']!,
            textColor: colors['textColor']!,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const EditYearPage()),
              );
            },
          ),
          
          const Spacer(),
          
        ],
      ),
    );
  }

  // Helper method for building action buttons
  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color textColor,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: textColor),
      label: Text(label, style: TextStyle(color: textColor)),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 2,
      ),
    );
  }

  // Column of floating action buttons for mobile layout
  Widget _buildActionButtons(Map<String, Color> colors, LanguageProvider langProvider) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // Add User button
        SizedBox(
          width: 160,
          child: ElevatedButton.icon(
            onPressed: _showAddUserDialog,
            icon: const Icon(Icons.person_add, color: Colors.white),
            label: Text(langProvider.getText('add_user'), style: const TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              side: const BorderSide(
                color: Colors.white,
                width: 2.0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // View/Edit Schedule button
        SizedBox(
          width: 160,
          child: ElevatedButton.icon(
            onPressed: () {
              try {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AdminSchemePage()),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${langProvider.getText('error')}: $e')),
                );
              }
            },
            icon: Icon(Icons.calendar_month, color: colors['textColor']),
            label: Text(langProvider.getText('view_edit_schedule'), style: TextStyle(color: colors['textColor'])),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors['accent'],
              foregroundColor: colors['textColor'],
              side: BorderSide(
                color: colors['textColor']!,
                width: 2.0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Generate PDF button
        SizedBox(
          width: 160,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const GeneratePdfPage()),
              );
            },
            icon: Icon(Icons.picture_as_pdf, color: colors['textColor']),
            label: Text(langProvider.getText('generate_pdf'), style: TextStyle(color: colors['textColor'])),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors['accent'],
              foregroundColor: colors['textColor'],
              side: BorderSide(
                color: colors['textColor']!,
                width: 2.0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Create Year button
        SizedBox(
          width: 160,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const CreateYearPage()),
              );
            },
            icon: Icon(Icons.add_circle_outline, color: colors['textColor']),
            label: Text(langProvider.getText('create_year'), style: TextStyle(color: colors['textColor'])),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors['accent'],
              foregroundColor: colors['textColor'],
              side: BorderSide(
                color: colors['textColor']!,
                width: 2.0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Edit Year button
        SizedBox(
          width: 160,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const EditYearPage()),
              );
            },
            icon: Icon(Icons.edit_calendar, color: colors['textColor']),
            label: Text(langProvider.getText('edit_year'), style: TextStyle(color: colors['textColor'])),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors['accent'],
              foregroundColor: colors['textColor'],
              side: BorderSide(
                color: colors['textColor']!,
                width: 2.0,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
