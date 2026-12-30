import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../everyone/login_page.dart';
import 'create_company_page.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../api_constants.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  SharedPreferences? _prefs;
  String? _userRole;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUserRole();
  }

  Future<void> _loadUserRole() async {
    _prefs = await SharedPreferences.getInstance();
    setState(() {
      _userRole = _prefs?.getString('role');
      _isLoading = false;
    });

    // Redirect non-superadmins immediately
    if (_userRole != 'superadmin') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _redirectToLogin();
      });
    }
  }

  void _redirectToLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginPage()),
      (Route<dynamic> route) => false,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Access denied: Superadmin permission required')),
    );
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

  @override
  Widget build(BuildContext context) {
    // Show loading indicator while checking credentials
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // Only allow superadmins to view this page
    if (_userRole != 'superadmin') {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Access denied: Superadmin permission required'),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _redirectToLogin,
                child: const Text('Return to Login'),
              ),
            ],
          ),
        ),
      );
    }

    // Superadmin dashboard view
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final colors = themeProvider.colors;
        return Scaffold(
          appBar: AppHeader(
            companyName: 'Superadmin Dashboard',
            onLogout: _logout,
          ),
          body: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Superadmin Dashboard',
                  style: TextStyle(
                    fontSize: 24, 
                    fontWeight: FontWeight.bold,
                    color: colors['textColor'],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                _buildCompanyManagementCard(colors),
              ],
            ),
          ),
          backgroundColor: colors['background'],
        );
      }
    );
  }

  Widget _buildCompanyManagementCard(Map<String, Color> colors) {
    return Card(
      elevation: 4,
      margin: const EdgeInsets.all(8.0),
      color: colors['cardBackground'],
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const CreateCompanyPage()),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.business,
                size: 80,
                color: colors['accent'],
              ),
              const SizedBox(height: 24),
              Text(
                'Company Management',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: colors['textColor'],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                'Create and manage company accounts',
                style: TextStyle(
                  fontSize: 16,
                  color: colors['textColor'],
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
