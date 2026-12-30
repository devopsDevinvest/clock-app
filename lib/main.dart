import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'worker/work_times_page.dart';
import 'everyone/login_page.dart';
import 'worker/worker_schedule_page.dart';
import 'package:provider/provider.dart';
import 'theme/theme_provider.dart';
import 'widgets/app_header.dart';
import 'language/language_provider.dart';
import 'api_constants.dart';



void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        // ...any other providers
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Use the existing ThemeProvider from the parent MultiProvider
    final themeProvider = Provider.of<ThemeProvider>(context);
    final languageProvider = Provider.of<LanguageProvider>(context);
    
    return MaterialApp(
      title: languageProvider.getText('clock_app'),
      theme: ThemeData(
        colorScheme: ColorScheme.light(
          primary: themeProvider.colors['accent']!,
          secondary: themeProvider.colors['accent']!,
          background: themeProvider.colors['background']!,
          surface: themeProvider.colors['cardBackground']!,
          onPrimary: themeProvider.colors['textColor']!,
          onSurface: themeProvider.colors['textColor']!,
          onBackground: themeProvider.colors['textColor']!,
        ),
        scaffoldBackgroundColor: themeProvider.colors['background'],
        cardColor: themeProvider.colors['cardBackground'],
        useMaterial3: true,
      ),
      home: const LoginPage(),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final Logger _logger = Logger('MyHomePageState');
  bool isClockedIn = false;
  String clockInTime = '';
  bool isServiceAvailable = true;
  bool isLoading = true;
  String companyName = '';
  String userName = ''; // Add variable to store user name
  String logoPath = ''; // <-- Add this line
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  Timer? _timer;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>?
      _snackBarController;
  List<Map<String, String>> workTimes = [];

  @override
  void initState() {
    super.initState();
    _checkServiceAvailability();
    _loadCompanyName();
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      _checkServiceAvailability();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkServiceAvailability() async {
    try {
      final response = await http
          .get(Uri.parse(ApiConstants.baseUrl + '/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        throw Exception('Service unavailable');
      }
      if (!mounted) return;
      setState(() {
        isServiceAvailable = true;
        isLoading = false;
      });
      _loadClockInState();
      _fetchWorkTimes();
      if (_snackBarController != null) {
        _snackBarController
            ?.close(); // Close the SnackBar if the service is available
        _snackBarController = null; // Reset the SnackBar controller
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isServiceAvailable = false;
        isLoading = false;
      });
      _logger.severe('Web service is down: $e');
      if (mounted && _snackBarController == null) {
        final langProvider = Provider.of<LanguageProvider>(context, listen: false);
        _snackBarController = ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(langProvider.getText('connection_error')),
            duration: const Duration(days: 365), // Make the SnackBar persistent
          ),
        );
      }
    }
  }

  Future<void> _loadClockInState() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      isClockedIn = prefs.getBool('isClockedIn') ?? false;
      clockInTime = prefs.getString('clockInTime') ?? '';
    });
  }

  Future<void> _loadCompanyName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final companyId = prefs.getString('companyId');
      final token = prefs.getString('token');

      _logger.info('Loading company info for companyId: $companyId');

      if (companyId != null && token != null) {
        // Fetch company name
        final companyResponse = await http.get(
          Uri.parse(ApiConstants.companyById(companyId)),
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
            logoPath = companyData['logo_path'] ?? ''; // <-- Add this line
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

  Future<void> _saveClockInState() async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setBool('isClockedIn', isClockedIn);
    prefs.setString('clockInTime', clockInTime);
  }

  Future<void> _fetchWorkTimes() async {
    if (!isServiceAvailable) {
      return; // Skip fetching if the service is unavailable
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final userId = prefs.getInt('userId');
      final response = await http.get(
        Uri.parse(ApiConstants.workTimes(userId: userId?.toString() ?? '')),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          workTimes = data
              .map((item) => (item as Map<String, dynamic>)
                  .map((key, value) => MapEntry(key, value.toString())))
              .toList()
              .cast<Map<String, String>>();
        });
        _logger.info('Fetched work times: $workTimes');
      } else if (response.statusCode == 302) {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      } else {
        throw Exception('Failed to load work times');
      }
    } catch (e) {
      _logger.severe('Error fetching work times: $e');
      if (!mounted) return;
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('failed_load_times'))),
      );
    }
  }

  Future<void> _clockIn() async {
    setState(() {
      isClockedIn = true;
      clockInTime = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    });
    await _saveClockInState();
  }

  Future<void> _clockOut() async {
    final clockOutTime = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('userId');
    final token = prefs.getString('token');
    final newWorkTime = {
      'clockIn': clockInTime,
      'clockOut': clockOutTime,
      'userId': userId
    };

    _logger.info('Attempting to clock out with data: $newWorkTime');

    try {
      final response = await http
          .post(
            Uri.parse(ApiConstants.workTimes(userId: userId?.toString() ?? '')),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode(newWorkTime),
          )
          .timeout(const Duration(seconds: 10));

      _logger.info('Clock out response status: ${response.statusCode}');
      _logger.info('Clock out response body: ${response.body}');

      if (response.statusCode == 201) {
        if (!mounted) return;
        setState(() {
          isClockedIn = false;
          clockInTime = '';
        });
        await _saveClockInState();
        _logger.info('Successfully clocked out');
      } else if (response.statusCode == 403) {
        _logger.warning('Token is invalid or expired, redirecting to login');
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      } else {
        throw Exception('Failed to add work time');
      }
    } catch (e) {
      _logger.severe('Error clocking out: $e');
      if (!mounted) return;
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('error'))),
      );
    }
  }

  // Removed the unused _getWorkTimes method

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();

    // Save the clock-in state before clearing
    bool wasClockedIn = prefs.getBool('isClockedIn') ?? false;
    String savedClockInTime = prefs.getString('clockInTime') ?? '';

    // Clear other SharedPreferences but keep login state
    prefs.getString('token');
    prefs.getString('companyId');
    prefs.getInt('userId');

    await prefs.clear();

    // Restore the clock-in state if needed
    if (wasClockedIn) {
      await prefs.setBool('isClockedIn', wasClockedIn);
      await prefs.setString('clockInTime', savedClockInTime);
    }

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginPage()),
    );
  }

  Future<void> _reportSickLeave() async {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    
    TimeOfDay? selectedStartTime;
    TimeOfDay? selectedEndTime;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Text(
                langProvider.getText('sick_leave'),
                style: TextStyle(color: colors['textColor']),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    langProvider.getText('please_enter_scheduled_work_hours'),
                    style: TextStyle(color: colors['textColor']),
                  ),
                  const SizedBox(height: 20),
                  ListTile(
                    title: Text(
                      langProvider.getText('start_time'),
                      style: TextStyle(color: colors['textColor']),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 9, minute: 0),
                          builder: (BuildContext context, Widget? child) {
                            return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: ColorScheme.dark(
                                    primary: colors['accent']!,
                                    onPrimary: colors['textColor']!,
                                    surface: colors['cardBackground']!,
                                    onSurface: colors['textColor']!,
                                  ),
                                ),
                                child: child!,
                              ),
                            );
                          },
                        );
                        if (picked != null) {
                          setState(() {
                            selectedStartTime = picked;
                          });
                        }
                      },
                      child: Text(
                        selectedStartTime != null
                            ? '${selectedStartTime!.hour.toString().padLeft(2, '0')}:${selectedStartTime!.minute.toString().padLeft(2, '0')}'
                            : langProvider.getText('select'),
                        style: TextStyle(color: colors['accent']),
                      ),
                    ),
                  ),
                  ListTile(
                    title: Text(
                      langProvider.getText('end_time'),
                      style: TextStyle(color: colors['textColor']),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 17, minute: 0),
                          builder: (BuildContext context, Widget? child) {
                            return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: ColorScheme.dark(
                                    primary: colors['accent']!,
                                    onPrimary: colors['textColor']!,
                                    surface: colors['cardBackground']!,
                                    onSurface: colors['textColor']!,
                                  ),
                                ),
                                child: child!,
                              ),
                            );
                          },
                        );
                        if (picked != null) {
                          setState(() {
                            selectedEndTime = picked;
                          });
                        }
                      },
                      child: Text(
                        selectedEndTime != null
                            ? '${selectedEndTime!.hour.toString().padLeft(2, '0')}:${selectedEndTime!.minute.toString().padLeft(2, '0')}'
                            : langProvider.getText('select'),
                        style: TextStyle(color: colors['accent']),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    langProvider.getText('cancel'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    if (selectedStartTime != null && selectedEndTime != null) {
                      final now = DateTime.now();
                      final clockIn = DateTime(
                        now.year,
                        now.month,
                        now.day,
                        selectedStartTime!.hour,
                        selectedStartTime!.minute,
                      );
                      final clockOut = DateTime(
                        now.year,
                        now.month,
                        now.day,
                        selectedEndTime!.hour,
                        selectedEndTime!.minute,
                      );

                      if (clockOut.isBefore(clockIn)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(langProvider.getText('end_time_must_be_later')),
                          ),
                        );
                        return;
                      }

                      Navigator.pop(context, {
                        'clockIn':
                            DateFormat('yyyy-MM-dd HH:mm').format(clockIn),
                        'clockOut':
                            DateFormat('yyyy-MM-dd HH:mm').format(clockOut),
                      });
                    }
                  },
                  child: Text(
                    langProvider.getText('submit'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');
      final token = prefs.getString('token');

      try {
        final response = await http.post(
          Uri.parse(ApiConstants.workTimes(userId: userId?.toString() ?? '')),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: json.encode({
            'clockIn': result['clockIn'],
            'clockOut': result['clockOut'],
            'userId': userId,
            'typeOfWorktime': 'sick_leave'
          }),
        );

        if (response.statusCode == 201) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(langProvider.getText('sick_leave_reported'))),
          );
        } else {
          throw Exception('Failed to report sick leave');
        }
      } catch (e) {
        _logger.severe('Error reporting sick leave: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(langProvider.getText('failed_report_sick_leave'))),
        );
      }
    }
  }

  Future<void> _reportVAB() async {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    
    TimeOfDay? selectedStartTime;
    TimeOfDay? selectedEndTime;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Text(
                langProvider.getText('vab_time'),
                style: TextStyle(color: colors['textColor']),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    langProvider.getText('please_enter_scheduled_work_hours'),
                    style: TextStyle(color: colors['textColor']),
                  ),
                  const SizedBox(height: 20),
                  ListTile(
                    title: Text(
                      langProvider.getText('start_time'),
                      style: TextStyle(color: colors['textColor']),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 9, minute: 0),
                          builder: (BuildContext context, Widget? child) {
                            return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: ColorScheme.dark(
                                    primary: colors['accent']!,
                                    onPrimary: colors['textColor']!,
                                    surface: colors['cardBackground']!,
                                    onSurface: colors['textColor']!,
                                  ),
                                ),
                                child: child!,
                              ),
                            );
                          },
                        );
                        if (picked != null) {
                          setState(() {
                            selectedStartTime = picked;
                          });
                        }
                      },
                      child: Text(
                        selectedStartTime != null
                            ? '${selectedStartTime!.hour.toString().padLeft(2, '0')}:${selectedStartTime!.minute.toString().padLeft(2, '0')}'
                            : langProvider.getText('select'),
                        style: TextStyle(color: colors['accent']),
                      ),
                    ),
                  ),
                  ListTile(
                    title: Text(
                      langProvider.getText('end_time'),
                      style: TextStyle(color: colors['textColor']),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 17, minute: 0),
                          builder: (BuildContext context, Widget? child) {
                            return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: ColorScheme.dark(
                                    primary: colors['accent']!,
                                    onPrimary: colors['textColor']!,
                                    surface: colors['cardBackground']!,
                                    onSurface: colors['textColor']!,
                                  ),
                                ),
                                child: child!,
                              ),
                            );
                          },
                        );
                        if (picked != null) {
                          setState(() {
                            selectedEndTime = picked;
                          });
                        }
                      },
                      child: Text(
                        selectedEndTime != null
                            ? '${selectedEndTime!.hour.toString().padLeft(2, '0')}:${selectedEndTime!.minute.toString().padLeft(2, '0')}'
                            : langProvider.getText('select'),
                        style: TextStyle(color: colors['accent']),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    langProvider.getText('cancel'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    if (selectedStartTime != null && selectedEndTime != null) {
                      final now = DateTime.now();
                      final clockIn = DateTime(
                        now.year,
                        now.month,
                        now.day,
                        selectedStartTime!.hour,
                        selectedStartTime!.minute,
                      );
                      final clockOut = DateTime(
                        now.year,
                        now.month,
                        now.day,
                        selectedEndTime!.hour,
                        selectedEndTime!.minute,
                      );

                      if (clockOut.isBefore(clockIn)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content:
                                  Text(langProvider.getText('end_time_must_be_later'))),
                        );
                        return;
                      }

                      Navigator.pop(context, {
                        'clockIn':
                            DateFormat('yyyy-MM-dd HH:mm').format(clockIn),
                        'clockOut':
                            DateFormat('yyyy-MM-dd HH:mm').format(clockOut),
                      });
                    }
                  },
                  child: Text(
                    langProvider.getText('submit'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');
      final token = prefs.getString('token');

      try {
        final response = await http.post(
          Uri.parse(ApiConstants.workTimes(userId: userId?.toString() ?? '')),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: json.encode({
            'clockIn': result['clockIn'],
            'clockOut': result['clockOut'],
            'userId': userId,
            'typeOfWorktime': 'vab'
          }),
        );

        if (response.statusCode == 201) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(langProvider.getText('vab_reported'))),
          );
        } else {
          throw Exception('Failed to report VAB');
        }
      } catch (e) {
        _logger.severe('Error reporting VAB: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(langProvider.getText('failed_report_vab'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);
    
    // Get screen size to ensure content fills available space
    final screenSize = MediaQuery.of(context).size;
    
    return PopScope(
      canPop: false, // Prevent back navigation
      onPopInvoked: (didPop) {
        // Handle back button press here if needed
        // No need to return anything since this is just a callback
      },
      child: Scaffold(
        key: _scaffoldKey,
        appBar: AppHeader(
          companyName: companyName,
          userName: userName,
          logoPath: logoPath, // <-- Add this line
          onLogout: _logout,
        ),
        body: isLoading
            ? Center(child: CircularProgressIndicator(color: colors['accent']))
            : Container(
                color: colors['background'],
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: ConstrainedBox( // Add this to ensure content fills screen
                      constraints: BoxConstraints(
                        minHeight: screenSize.height - 
                                  AppBar().preferredSize.height -
                                  MediaQuery.of(context).padding.top -
                                  MediaQuery.of(context).padding.bottom,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min, // Allow column to shrink
                          children: <Widget>[
                            // Schedule button moved from header to body
                            Card(
                              color: colors['accent'],
                              elevation: 3,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: colors['textColor']!.withValues(alpha: 0.3),
                                  width: 2.0,
                                ),
                              ),
                              child: InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (context) => const WorkerSchedulePage()),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.calendar_month,
                                        color: colors['textColor'],
                                        size: 26,
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        langProvider.getText('view_edit_schedule'),
                                        style: TextStyle(
                                          color: colors['textColor'],
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            
                            const SizedBox(height: 16),
                            
                            // Clock status card - increased size
                            Card(
                              elevation: 4,
                              color: colors['cardBackground'],
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18), // Slightly larger corners
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(24.0), // Increased padding (was 16)
                                child: Column(
                                  children: [
                                    Text(
                                      isClockedIn
                                          ? langProvider.getText('currently_working')
                                          : langProvider.getText('not_clocked_in'),
                                      style: TextStyle(
                                        fontSize: 24, // Larger text (was 20)
                                        fontWeight: FontWeight.bold,
                                        color: isClockedIn
                                            ? colors['accent']
                                            : colors['textColor']!.withValues(alpha: 0.6),
                                      ),
                                    ),
                                    if (isClockedIn)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 12.0), // Slightly more spacing (was 8)
                                        child: Text(
                                          '${langProvider.getText('since')} $clockInTime',
                                          style: TextStyle(
                                            fontSize: 18, // Larger text (was 16)
                                            color: colors['textColor']!.withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 28), // More vertical space (was 20)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ElevatedButton(
                                            onPressed:
                                                isClockedIn ? null : _clockIn,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: isClockedIn
                                                  ? colors['cardBackground']
                                                  : colors['accent'],
                                              foregroundColor: colors['textColor'],
                                              side: BorderSide(
                                                color: colors['textColor']!.withValues(alpha: 0.3),
                                                width: 2.0,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                  vertical: 20, horizontal: 8), // Add horizontal padding
                                              elevation: isClockedIn ? 0 : 3,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.login,
                                                  color: isClockedIn
                                                      ? colors['textColor']!.withValues(alpha: 0.6)
                                                      : colors['textColor'],
                                                  size: 24, // Slightly smaller icon for better fit
                                                ),
                                                const SizedBox(width: 8), // Less spacing for small screens
                                                Flexible(
                                                  child: FittedBox( // Use FittedBox to scale text down if needed
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      langProvider.getText('clock_in'),
                                                      style: TextStyle(
                                                        fontSize: 16, // Slightly smaller base font
                                                        fontWeight: FontWeight.bold,
                                                        color: isClockedIn
                                                          ? colors['textColor']!.withValues(alpha: 0.6)
                                                          : colors['textColor'],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: ElevatedButton(
                                            onPressed:
                                                isClockedIn ? _clockOut : null,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: isClockedIn
                                                  ? colors['accent']
                                                  : colors['cardBackground'],
                                              foregroundColor: colors['textColor'],
                                              side: BorderSide(
                                                color: colors['textColor']!.withValues(alpha: 0.3),
                                                width: 2.0,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                  vertical: 20, horizontal: 8), // Add horizontal padding
                                              elevation: isClockedIn ? 3 : 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.logout,
                                                  color: isClockedIn
                                                      ? colors['textColor']
                                                      : colors['textColor']!.withValues(alpha: 0.6),
                                                  size: 24, // Slightly smaller icon for better fit
                                                ),
                                                const SizedBox(width: 8), // Less spacing for small screens
                                                Flexible(
                                                  child: FittedBox( // Use FittedBox to scale text down if needed
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      langProvider.getText('clock_out'),
                                                      style: TextStyle(
                                                        fontSize: 16, // Slightly smaller base font
                                                        fontWeight: FontWeight.bold,
                                                        color: isClockedIn
                                                          ? colors['textColor']
                                                          : colors['textColor']!.withValues(alpha: 0.6),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Reduced spacing between clock card and absence card
                            const SizedBox(height: 16),

                            // Absence reporting card
                            Card(
                              elevation: 3,
                              color: colors['cardBackground'],
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      langProvider.getText('report_absence'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            icon: Icon(
                                              Icons.medical_services,
                                              color: colors['textColor'],
                                              size: 20,
                                            ),
                                            label: Text(
                                              langProvider.getText('sick_leave'),
                                              style: TextStyle(
                                                  fontSize: 14,
                                                  color: colors['textColor']),
                                            ),
                                            onPressed: _reportSickLeave,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: colors['accent'],
                                              side: BorderSide(
                                                color: colors['textColor']!.withValues(alpha: 0.3),
                                                width: 2.0,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                  vertical: 12),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            icon: Icon(
                                              Icons.child_care,
                                              color: colors['textColor'],
                                              size: 20,
                                            ),
                                            label: Text(
                                              langProvider.getText('vab_time'),
                                              style: TextStyle(
                                                  fontSize: 14,
                                                  color: colors['textColor']),
                                            ),
                                            onPressed: _reportVAB,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: colors['accent'],
                                              side: BorderSide(
                                                color: colors['textColor']!.withValues(alpha: 0.3),
                                                width: 2.0,
                                              ),
                                              padding: const EdgeInsets.symmetric(
                                                  vertical: 12),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Add a fixed height SizedBox instead of Spacer since we're in a ScrollView now
                            const SizedBox(height: 40),

                            // History button
                            Card(
                              elevation: 4,
                              color: colors['accent'],
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: colors['textColor']!.withValues(alpha: 0.3),
                                  width: 2.0,
                                ),
                              ),
                              child: InkWell(
                                onTap: () async {
                                  await _fetchWorkTimes();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          WorkTimesPage(workTimes: workTimes),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.all(20.0),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.history,
                                        color: colors['textColor'],
                                        size: 28,
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        langProvider.getText('view_work_history'),
                                        style: TextStyle(
                                          color: colors['textColor'],
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
