import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../everyone/login_page.dart';
import '../api_constants.dart';

class CompanyDetailPage extends StatefulWidget {
  final Map<String, dynamic> company;

  const CompanyDetailPage({super.key, required this.company});

  @override
  CompanyDetailPageState createState() => CompanyDetailPageState();
}

class CompanyDetailPageState extends State<CompanyDetailPage> {
  bool _isLoading = false;
  List<Map<String, dynamic>> _users = [];
  int _workerLimit = 5;
  final TextEditingController _workerLimitController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _workerSearchController = TextEditingController(); // Add search controller

  List<Map<String, dynamic>> _filteredWorkers = []; // Add filtered workers

  @override
  void initState() {
    super.initState();
    _workerLimit = widget.company['worker_limit'] ?? 5;
    _workerLimitController.text = _workerLimit.toString();
    _workerSearchController.addListener(_onWorkerSearchChanged); // Listen for search changes
    _fetchUsers();
  }

  @override
  void dispose() {
    _workerLimitController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _workerSearchController.dispose(); // Dispose search controller
    super.dispose();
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
  
  Future<void> _fetchUsers() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('Authentication token is missing');
      }

      // First try with the direct users endpoint
      final response = await http.get(
        Uri.parse(ApiConstants.companyUsers(widget.company['id'].toString())),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          _users = List<Map<String, dynamic>>.from(data);
          _applyWorkerSearchFilter(); // Filter after fetching
        });
      } else if (response.statusCode == 403) {
        // If access denied, try the workers endpoint for backwards compatibility
        final workersResponse = await http.get(
          Uri.parse(ApiConstants.companyWorkers(widget.company['id'].toString())),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        );

        if (workersResponse.statusCode == 200) {
          final List<dynamic> workersData = json.decode(workersResponse.body);

          // Then try to get admins separately if needed
          final adminsResponse = await http.get(
            Uri.parse('${ApiConstants.baseUrl}/api/admins?company_id=${widget.company['id']}'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
          );

          List<Map<String, dynamic>> allUsers =
              List<Map<String, dynamic>>.from(workersData);

          if (adminsResponse.statusCode == 200) {
            final List<dynamic> adminsData = json.decode(adminsResponse.body);
            allUsers.addAll(List<Map<String, dynamic>>.from(adminsData));
          }

          setState(() {
            _users = allUsers;
            _applyWorkerSearchFilter(); // Filter after fetching
          });
        } else {
          throw Exception(
              'Failed to load users: ${workersResponse.statusCode}');
        }
      } else {
        throw Exception('Failed to load users: ${response.statusCode}');
      }

      if (_users.isEmpty) {
        if (mounted) { // Add mounted check
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No users found for this company'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error fetching users: $e'),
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

  void _onWorkerSearchChanged() {
    _applyWorkerSearchFilter();
  }

  void _applyWorkerSearchFilter() {
    final query = _workerSearchController.text.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredWorkers = _users.where((user) => user['role'] == 'worker').toList();
      } else {
        _filteredWorkers = _users
            .where((user) =>
                user['role'] == 'worker' &&
                (
                  (user['first_name']?.toString().toLowerCase().contains(query) ?? false) ||
                  (user['last_name']?.toString().toLowerCase().contains(query) ?? false) ||
                  (user['email']?.toString().toLowerCase().contains(query) ?? false)
                )
            )
            .toList();
      }
    });
  }

  Future<void> _updateWorkerLimit() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('Authentication token is missing');
      }

      final newLimit = int.tryParse(_workerLimitController.text);
      if (newLimit == null || newLimit < 1) {
        throw Exception('Worker limit must be a positive number');
      }

      final response = await http.put(
        Uri.parse(ApiConstants.companyWorkerLimit(widget.company['id'].toString())),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'worker_limit': newLimit,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _workerLimit = data['worker_limit'];
        });
        if (mounted) { // Add mounted check
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Worker limit updated successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw Exception(
            'Failed to update worker limit: ${response.statusCode}');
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

  Future<void> _updateUserRole(int userId, String currentRole) async {
    // Toggle between 'admin' and 'worker'
    final newRole = currentRole == 'admin' ? 'worker' : 'admin';

    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('Authentication token is missing');
      }

      // Use a superadmin-specific endpoint for updating user roles
      final response = await http.put(
        Uri.parse(ApiConstants.userRole(userId)),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'role': newRole,
        }),
      );

      if (response.statusCode == 200) {
        _fetchUsers(); // Refresh user list with updated roles
        if (mounted) { // Add mounted check
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('User role updated to $newRole'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw Exception('Failed to update user role: ${response.statusCode}');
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

  Future<void> _updateUserDetails(int userId, String email, String password) async {
    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('Authentication token is missing');
      }

      final Map<String, dynamic> updateData = {};
      if (email.isNotEmpty) updateData['email'] = email;
      if (password.isNotEmpty) updateData['password'] = password;

      if (updateData.isEmpty) {
        throw Exception('No data to update');
      }

      final response = await http.put(
        Uri.parse(ApiConstants.updateUser(userId)),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode(updateData),
      );

      if (response.statusCode == 200) {
        _fetchUsers(); // Refresh user list
        if (mounted) { // Add mounted check
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('User details updated successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw Exception('Failed to update user details: ${response.statusCode}');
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

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final colors = themeProvider.colors;
        
        return Scaffold(
          appBar: AppHeader(
            companyName: widget.company['name'],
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
                      // Company Info Section
                      Card(
                        elevation: 4,
                        margin: const EdgeInsets.only(bottom: 24.0),
                        color: colors['cardBackground'],
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Company Information',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: colors['textColor'],
                                ),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Text('Company ID: ',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: colors['textColor'],
                                      )),
                                  Text(widget.company['id'].toString(),
                                      style: TextStyle(color: colors['textColor'])),
                                ],
                              ),
                              const SizedBox(height: 24),

                              // Worker Limit Section
                              Text(
                                'Worker Limit',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: colors['textColor'],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _workerLimitController,
                                      decoration: InputDecoration(
                                        labelText: 'Maximum Workers',
                                        border: const OutlineInputBorder(),
                                        labelStyle: TextStyle(color: colors['textColor']),
                                      ),
                                      style: TextStyle(color: colors['textColor']),
                                      keyboardType: TextInputType.number,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  ElevatedButton(
                                    onPressed: _updateWorkerLimit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: colors['accent'],
                                      foregroundColor: colors['textColor'],
                                    ),
                                    child: const Text('Update'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Current worker count: ${_users.where((user) => user['role'] == 'worker').length}/$_workerLimit',
                                style: TextStyle(
                                  color: _users.where((user) => user['role'] == 'worker').length >= _workerLimit
                                      ? Colors.red
                                      : Colors.green,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Users Section
                      Text(
                        'Users',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colors['textColor'],
                        ),
                      ),
                      const SizedBox(height: 16),
                      _users.isEmpty
                          ? Center(
                              child: Text(
                                'No users found',
                                style: TextStyle(
                                  color: colors['textColor']?.withValues(alpha: 0.6),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            )
                          : Column(
                              children: [
                                // Admin Users Section
                                if (_users.any((user) => user['role'] == 'admin'))
                                  _buildUserSection('Admins', 'admin', colors),

                                const SizedBox(height: 24),

                                // Worker Users Section
                                if (_users.any((user) => user['role'] == 'worker'))
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Search input for workers
                                      TextField(
                                        controller: _workerSearchController,
                                        decoration: InputDecoration(
                                          labelText: 'Search workers',
                                          prefixIcon: Icon(Icons.search, color: colors['accent']),
                                          border: const OutlineInputBorder(),
                                          labelStyle: TextStyle(color: colors['textColor']),
                                        ),
                                        style: TextStyle(color: colors['textColor']),
                                      ),
                                      const SizedBox(height: 12),
                                      _buildFilteredWorkerSection(colors),
                                    ],
                                  ),
                              ],
                            ),
                    ],
                  ),
                ),
        );
      }
    );
  }

  Widget _buildFilteredWorkerSection(Map<String, Color> colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Workers (${_filteredWorkers.length})',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: colors['textColor'],
          ),
        ),
        const SizedBox(height: 8),
        _filteredWorkers.isEmpty
            ? Center(
                child: Text(
                  'No workers found',
                  style: TextStyle(
                    color: colors['textColor']?.withValues(alpha: 0.6),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            : ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _filteredWorkers.length,
                itemBuilder: (context, index) {
                  final user = _filteredWorkers[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: colors['cardBackground'],
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colors['workRegular']?.withValues(alpha: 0.3),
                        child: Text(
                          '${user['first_name'][0]}${user['last_name'][0]}'.toUpperCase(),
                          style: TextStyle(
                            color: colors['workRegular'],
                          ),
                        ),
                      ),
                      title: Text(
                        '${user['first_name']} ${user['last_name']}',
                        style: TextStyle(color: colors['textColor']),
                      ),
                      subtitle: Text(
                        user['email'],
                        style: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.edit, color: colors['accent']),
                            onPressed: () => _showEditUserDialog(user),
                            tooltip: 'Edit user details',
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () => _updateUserRole(user['id'], user['role']),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors['workOB1']?.withValues(alpha: 0.2),
                            ),
                            child: Text(
                              'Make Admin',
                              style: TextStyle(
                                color: colors['workOB1'],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildUserSection(String title, String role, Map<String, Color> colors) {
    if (role == 'worker') {
      // Don't render here, handled by _buildFilteredWorkerSection
      return const SizedBox.shrink();
    }
    final filteredUsers = _users.where((user) => user['role'] == role).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title (${filteredUsers.length})',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: colors['textColor'],
          ),
        ),
        const SizedBox(height: 8),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filteredUsers.length,
          itemBuilder: (context, index) {
            final user = filteredUsers[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: colors['cardBackground'],
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: colors['workOB1']?.withValues(alpha: 0.3),
                  child: Text(
                    '${user['first_name'][0]}${user['last_name'][0]}'.toUpperCase(),
                    style: TextStyle(
                      color: colors['workOB1'],
                    ),
                  ),
                ),
                title: Text(
                  '${user['first_name']} ${user['last_name']}',
                  style: TextStyle(color: colors['textColor']),
                ),
                subtitle: Text(
                  user['email'],
                  style: TextStyle(color: colors['textColor']?.withValues(alpha: 0.7)),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(Icons.edit, color: colors['accent']),
                      onPressed: () => _showEditUserDialog(user),
                      tooltip: 'Edit user details',
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => _updateUserRole(user['id'], user['role']),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors['workRegular']?.withValues(alpha: 0.2),
                      ),
                      child: Text(
                        'Make Worker',
                        style: TextStyle(
                          color: colors['workRegular'],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _showEditUserDialog(Map<String, dynamic> user) {
    _emailController.text = user['email'] ?? '';
    _passwordController.text = ''; // Don't prefill password for security reasons
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        final themeProvider = Provider.of<ThemeProvider>(context);
        final colors = themeProvider.colors;
        
        return AlertDialog(
          backgroundColor: colors['cardBackground'],
          title: Text(
            'Edit User: ${user['first_name']} ${user['last_name']}',
            style: TextStyle(color: colors['textColor']),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _emailController,
                  decoration: InputDecoration(
                    labelText: 'Email',
                    border: const OutlineInputBorder(),
                    labelStyle: TextStyle(color: colors['textColor']),
                  ),
                  style: TextStyle(color: colors['textColor']),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _passwordController,
                  decoration: InputDecoration(
                    labelText: 'New Password (leave empty to keep unchanged)',
                    border: const OutlineInputBorder(),
                    labelStyle: TextStyle(color: colors['textColor']),
                  ),
                  style: TextStyle(color: colors['textColor']),
                  obscureText: true,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: TextStyle(color: colors['accent'])),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _updateUserDetails(
                  user['id'],
                  _emailController.text.trim(),
                  _passwordController.text.trim(),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors['accent'],
                foregroundColor: colors['textColor'],
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }
}
