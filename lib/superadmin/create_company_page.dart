import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'company_detail_page.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../everyone/login_page.dart';
import '../api_constants.dart'; // Importing API constants
import '../language/language_provider.dart';

class CreateCompanyPage extends StatefulWidget {
  const CreateCompanyPage({super.key});

  @override
  CreateCompanyPageState createState() => CreateCompanyPageState();
}

class CreateCompanyPageState extends State<CreateCompanyPage>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _companyNameController = TextEditingController();
  final TextEditingController _searchController = TextEditingController(); // Add search controller
  bool _isLoading = false;
  List<Map<String, dynamic>> _companies = [];
  List<Map<String, dynamic>> _filteredCompanies = []; // Add filtered list
  bool _isSuperadmin = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchController.addListener(_onSearchChanged); // Listen for search changes
    _checkSuperadminStatus().then((_) {
      if (_isSuperadmin) {
        _fetchCompanies();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _companyNameController.dispose();
    _searchController.dispose(); // Dispose search controller
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Refresh data when app is resumed
      _fetchCompanies();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh companies when returning to this screen
    _fetchCompanies();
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

  Future<void> _checkSuperadminStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('role') ?? '';

    setState(() {
      _isSuperadmin = role == 'superadmin';
    });

    if (!_isSuperadmin) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Unauthorized: Superadmin access required')),
        );
        Navigator.of(context).pop();
      });
    }

    return; // Make sure this completes before initState continues
  }

  Future<void> _fetchCompanies() async {
    if (!_isSuperadmin) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('Authentication token is missing');
      }

      final response = await http.get(
        Uri.parse(ApiConstants.companies),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _companies = List<Map<String, dynamic>>.from(data);
          _applySearchFilter(); // Filter after fetching
        });
      } else {
        throw Exception('Failed to load companies: ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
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

  void _onSearchChanged() {
    _applySearchFilter();
  }

  void _applySearchFilter() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredCompanies = List<Map<String, dynamic>>.from(_companies);
      } else {
        _filteredCompanies = _companies
            .where((company) =>
                (company['name'] as String).toLowerCase().contains(query))
            .toList();
      }
    });
  }

  Future<void> _createCompany() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      try {
        final prefs = await SharedPreferences.getInstance();
        final token = prefs.getString('token');

        if (token == null) {
          throw Exception('Authentication token is missing');
        }

        final companyName = _companyNameController.text.trim();

        final response = await http.post(
          Uri.parse(ApiConstants.companies),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: json.encode({
            'name': companyName,
          }),
        );

        if (response.statusCode == 201) {
          final data = json.decode(response.body);
          if (mounted) { // Add mounted check here before using context
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                    'Company "${data['name']}" created with ID: ${data['id']}'),
                backgroundColor: Colors.green,
              ),
            );
            _companyNameController.clear();
            _fetchCompanies(); // Refresh company list
            _searchController.clear(); // Clear search on new company
          }
        } else {
          String errorMessage =
              'Failed to create company (Status: ${response.statusCode})';
          try {
            // Try to parse error response as JSON
            if (response.body.trim().startsWith('{')) {
              final errorData = json.decode(response.body);
              errorMessage = errorData['error'] ?? errorMessage;
            } else {
              // If not JSON, take the first line of the response
              final firstLine = response.body.split('\n').first;
              errorMessage =
                  'Failed to create company: ${response.statusCode} - $firstLine';
            }
          } catch (_) {
            // Use default error message if JSON parsing fails
            errorMessage = 'Failed to create company: ${response.statusCode}';
          }
          throw Exception(errorMessage);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: $e'),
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

  Future<void> _deleteCompany(Map<String, dynamic> company) async {
    final languageProvider = context.read<LanguageProvider>();
    
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return _DeleteCompanyDialog(
          company: company,
          languageProvider: languageProvider,
        );
      },
    );

    if (confirmed == true) {
      setState(() {
        _isLoading = true;
      });

      try {
        final prefs = await SharedPreferences.getInstance();
        final token = prefs.getString('token');

        if (token == null) {
          throw Exception('Authentication token is missing');
        }

        final response = await http.delete(
          Uri.parse(ApiConstants.deleteCompany(company['id'])),
          headers: {'Authorization': 'Bearer $token'},
        );

        if (response.statusCode == 200) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(languageProvider.getText('company_deleted_success')),
                backgroundColor: Colors.green,
              ),
            );
            _fetchCompanies(); // Refresh company list
          }
        } else {
          String errorMessage = languageProvider.getText('failed_delete_company');
          try {
            if (response.body.trim().startsWith('{')) {
              final errorData = json.decode(response.body);
              errorMessage = errorData['error'] ?? errorMessage;
            }
          } catch (_) {
            errorMessage = '${languageProvider.getText('failed_delete_company')}: ${response.statusCode}';
          }
          throw Exception(errorMessage);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${languageProvider.getText('error')}: $e'),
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
    if (!_isSuperadmin) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Unauthorized'),
        ),
        body: const Center(
          child: Text('You need to be a superadmin to access this page'),
        ),
      );
    }

    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final colors = themeProvider.colors;
        
        return Scaffold(
          appBar: AppHeader(
            companyName: 'Company Management',
            onLogout: _logout,
            actions: [
              // Schedule button has been moved to the floating action button column
            ],
          ),
          backgroundColor: colors['background'],
          body: _isLoading
              ? Center(child: CircularProgressIndicator(color: colors['accent']))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Create Company Card
                      Card(
                        elevation: 4,
                        margin: const EdgeInsets.only(bottom: 24.0),
                        color: colors['cardBackground'],
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Create New Company',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: colors['textColor'],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _companyNameController,
                                  decoration: InputDecoration(
                                    labelText: 'Company Name',
                                    border: const OutlineInputBorder(),
                                    prefixIcon: Icon(Icons.business, color: colors['accent']),
                                    labelStyle: TextStyle(color: colors['textColor']),
                                  ),
                                  style: TextStyle(color: colors['textColor']),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please enter a company name';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: _createCompany,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: colors['accent'],
                                      foregroundColor: colors['textColor'],
                                      padding: const EdgeInsets.symmetric(vertical: 16),
                                    ),
                                    child: const Text('Create Company'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Companies List
                      Text(
                        'Existing Companies',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colors['textColor'],
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Search input
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          labelText: 'Search companies',
                          prefixIcon: Icon(Icons.search, color: colors['accent']),
                          border: const OutlineInputBorder(),
                          labelStyle: TextStyle(color: colors['textColor']),
                        ),
                        style: TextStyle(color: colors['textColor']),
                      ),
                      const SizedBox(height: 16),
                      _filteredCompanies.isEmpty
                          ? Center(
                              child: Text(
                                'No companies found',
                                style: TextStyle(
                                  color: colors['textColor']?.withValues(alpha: 0.6),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _filteredCompanies.length,
                              separatorBuilder: (context, index) => Divider(color: colors['textColor']?.withValues(alpha: 0.2)),
                              itemBuilder: (context, index) {
                                final company = _filteredCompanies[index];
                                return Card(
                                  color: colors['cardBackground'],
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: colors['accent'],
                                      child: Text(
                                        company['name'][0],
                                        style: TextStyle(
                                          color: colors['textColor'],
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      company['name'],
                                      style: TextStyle(color: colors['textColor']),
                                    ),
                                    subtitle: Text(
                                      'ID: ${company['id']}',
                                      style: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: Icon(Icons.delete, color: Colors.red),
                                          tooltip: context.read<LanguageProvider>().getText('delete_company_tooltip'),
                                          onPressed: () => _deleteCompany(company),
                                        ),
                                        Icon(Icons.arrow_forward_ios, color: colors['accent']),
                                      ],
                                    ),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              CompanyDetailPage(company: company),
                                        ),
                                      ).then((_) =>
                                          _fetchCompanies()); // Refresh list when returning
                                    },
                                  ),
                                );
                              },
                            ),
                    ],
                  ),
                ),
        );
      }
    );
  }
}

class _DeleteCompanyDialog extends StatefulWidget {
  final Map<String, dynamic> company;
  final LanguageProvider languageProvider;

  const _DeleteCompanyDialog({
    required this.company,
    required this.languageProvider,
  });

  @override
  _DeleteCompanyDialogState createState() => _DeleteCompanyDialogState();
}

class _DeleteCompanyDialogState extends State<_DeleteCompanyDialog> {
  final TextEditingController _confirmationController = TextEditingController();
  bool _canDelete = false;

  @override
  void initState() {
    super.initState();
    _confirmationController.addListener(_checkConfirmation);
  }

  @override
  void dispose() {
    _confirmationController.dispose();
    super.dispose();
  }

  void _checkConfirmation() {
    setState(() {
      _canDelete = _confirmationController.text.trim() == widget.company['name'];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final colors = themeProvider.colors;
        
        return AlertDialog(
          backgroundColor: colors['cardBackground'],
          title: Text(
            widget.languageProvider.getText('confirm_delete_company'),
            style: TextStyle(color: colors['textColor']),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.languageProvider.getText('delete_company_warning'),
                  style: TextStyle(
                    color: colors['textColor'],
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.languageProvider.getText('delete_company_items'),
                  style: TextStyle(color: colors['textColor']),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.languageProvider.getText('delete_company_irreversible'),
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  '${widget.languageProvider.getText('company_name_to_confirm')}:',
                  style: TextStyle(
                    color: colors['textColor'],
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors['accent']?.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    widget.company['name'],
                    style: TextStyle(
                      color: colors['accent'],
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmationController,
                  decoration: InputDecoration(
                    labelText: widget.languageProvider.getText('type_company_name'),
                    border: const OutlineInputBorder(),
                    labelStyle: TextStyle(color: colors['textColor']),
                  ),
                  style: TextStyle(color: colors['textColor']),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                widget.languageProvider.getText('cancel'),
                style: TextStyle(color: colors['textColor']),
              ),
            ),
            ElevatedButton(
              onPressed: _canDelete ? () => Navigator.of(context).pop(true) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _canDelete ? Colors.red : Colors.grey,
                foregroundColor: Colors.white,
              ),
              child: Text(widget.languageProvider.getText('delete_company')),
            ),
          ],
        );
      },
    );
  }
}
