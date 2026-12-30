import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/theme_provider.dart';
import 'package:provider/provider.dart';
import '../widgets/app_header.dart';
import '../everyone/login_page.dart';
import '../language/language_provider.dart'; // Add this import
import 'package:intl/date_symbol_data_local.dart';
import '../api_constants.dart';

class UserWorkTimesPage extends StatefulWidget {
  final int userId;
  final String userName;

  const UserWorkTimesPage(
      {super.key, required this.userId, required this.userName});

  @override
  UserWorkTimesPageState createState() => UserWorkTimesPageState();
}

class UserWorkTimesPageState extends State<UserWorkTimesPage> {
  final Logger _logger = Logger('UserWorkTimesPageState');
  List<Map<String, String>> workTimes = [];
  bool isLoading = true;
  bool isAdmin = false;
  String? selectedYear;
  String? selectedMonth;
  int vacationDays = 0;
  // Add a state variable to track the selected view
  String _selectedView = 'Summary';
  // Add a list to store years from the API
  List<String> availableYears = [];

  // Add monthly summary data
  Map<String, dynamic> monthlySummary = {
    'total_time': 0.0,
    'ob1_time': 0.0,
    'ob2_time': 0.0,
    'ob3_time': 0.0,
  };

  // Replace the hardcoded _allMonths list with a method that returns translated months
  List<String> _allMonths = [];
  // Add English month names for API calls
  final List<String> _englishMonths = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];
  bool _localeReady = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    selectedYear = now.year.toString(); // Set to current year

    // Initialize months with translated values
    _initializeMonths();

    // Set default month after initializing the months list
    selectedMonth = _allMonths[now.month - 1];

    // Initialize locale data for date formatting
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final String locale = langProvider.currentLanguage == 'sv' ? 'sv_SE' : 'en_US';
    initializeDateFormatting(locale).then((_) {
      setState(() {
        _localeReady = true;
      });
      // Fetch company years from API first
      _fetchAvailableYears().then((_) {
        _fetchWorkTimes();
        _fetchVacationDays();
        _fetchMonthlySummary();
        _checkAdminStatus();
      });
    });
  }

  // New method to initialize months with translations
  void _initializeMonths() {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    _allMonths = [
      langProvider.getText('january'),
      langProvider.getText('february'),
      langProvider.getText('march'),
      langProvider.getText('april'),
      langProvider.getText('may'),
      langProvider.getText('june'),
      langProvider.getText('july'),
      langProvider.getText('august'),
      langProvider.getText('september'),
      langProvider.getText('october'),
      langProvider.getText('november'),
      langProvider.getText('december')
    ];
  }

  // Add this method to fetch monthly summary
  Future<void> _fetchMonthlySummary() async {
  if (selectedYear == null || selectedMonth == null) return;

  try {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    // Use index + 1 for month number, works for any language
    final monthNum = _allMonths.indexOf(selectedMonth!) + 1;

    final response = await http.get(
      Uri.parse('${ApiConstants.baseUrl}/api/work_times/summary?year=$selectedYear&month=$monthNum&user_id=${widget.userId}'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (!mounted) return;

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      setState(() {
        monthlySummary = {
          'total_time': (data['total_time'] ?? 0.0).toDouble(),
          'ob1_time': (data['ob1_time'] ?? 0.0).toDouble(),
          'ob2_time': (data['ob2_time'] ?? 0.0).toDouble(),
          'ob3_time': (data['ob3_time'] ?? 0.0).toDouble(),
          'vacation_time': (data.containsKey('vacation_time')
                  ? data['vacation_time']
                  : 0.0)
              .toDouble(),
          'sick_time':
              (data.containsKey('sick_time') ? data['sick_time'] : 0.0)
                  .toDouble(),
          'vab_time': (data.containsKey('vab_time') ? data['vab_time'] : 0.0)
              .toDouble(),
        };
      });
    } else {
      throw Exception('Failed to fetch monthly summary');
    }
  } catch (e) {
    _logger.severe('Error fetching monthly summary: $e');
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

  Future<void> _fetchWorkTimes() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final response = await http.get(
      Uri.parse('${ApiConstants.baseUrl}/api/work_times?user_id=${widget.userId}'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (!mounted) return; // Add mounted check

    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      setState(() {
        workTimes = data.map((item) => Map<String, String>.from(item)).toList();
        isLoading = false;
      });
      _logger.info('Fetched work times for user ${widget.userId}: $workTimes');
    } else {
      _logger.severe('Failed to load work times: ${response.body}');
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('failed_load_times'))),
      );
    }
  }

  Future<void> _fetchVacationDays() async {
    if (selectedYear == null || selectedMonth == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      
      // Convert translated month name to English month name for API call
      final monthIndex = _allMonths.indexOf(selectedMonth!);
      final englishMonth = monthIndex >= 0 ? _englishMonths[monthIndex] : selectedMonth!;
      
      final url = ApiConstants.monthlyVacationDays(widget.userId.toString(), selectedYear!, englishMonth);
      
      _logger.info('Fetching vacation days from URL: $url');
      _logger.info('Translated month: $selectedMonth, English month: $englishMonth');
      
      final response = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      );

      _logger.info('Vacation days response status: ${response.statusCode}');
      _logger.info('Vacation days response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          vacationDays = data['vacation_days'] ?? 0;
        });
        _logger.info('Updated vacation days to: $vacationDays');
      } else {
        throw Exception('Failed to load vacation days');
      }
    } catch (e) {
      _logger.severe('Error fetching vacation days: $e');
    }
  }

  Future<void> _checkAdminStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('role'); // Get role from shared preferences

    if (!mounted) return;

    if (role != 'admin') {
      // Redirect non-admin users back
      Navigator.pop(context);
      return;
    }

    setState(() {
      isAdmin = true;
    });
  }


  // Add this method to fetch available years from the API
  Future<void> _fetchAvailableYears() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      final response = await http.get(
        Uri.parse(ApiConstants.years),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          availableYears = data.map((year) => year['year'].toString()).toList();
          // Sort in ascending order
          availableYears.sort((a, b) => a.compareTo(b));

          // If selected year isn't in available years, pick the first available one
          if (availableYears.isNotEmpty &&
              !availableYears.contains(selectedYear)) {
            selectedYear = availableYears.first;
          }
        });
        _logger.info('Fetched ${availableYears.length} years from API');
      } else {
        throw Exception(
            'Failed to fetch available years: ${response.statusCode}');
      }
    } catch (e) {
      _logger.severe('Error fetching available years: $e');
      // Fall back to current year if API call fails
      setState(() {
        availableYears = [DateTime.now().year.toString()];
      });
    }
  }

  // Update the _getAvailableYears method to use API data if available
  List<String> _getAvailableYears() {
    // If we have years from the API, use those
    if (availableYears.isNotEmpty) {
      return availableYears;
    }

    // Otherwise fall back to extracting from work times + current year
    Set<String> years = {};
    for (var workTime in workTimes) {
      final date = DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
      years.add(date.year.toString());
    }

    // Make sure current year is included
    years.add(DateTime.now().year.toString());

    // Convert to list and sort in ascending order
    final sortedYears = years.toList()..sort((a, b) => a.compareTo(b));
    return sortedYears;
  }

  // Replace with method that returns all months
  List<String> _getAvailableMonths() {
    return _allMonths;
  }

  // Add method to check if data exists for the selected month/year
  bool _hasDataForSelectedMonth() {
    if (selectedYear == null || selectedMonth == null) return false;
    final selectedMonthNum = _allMonths.indexOf(selectedMonth!) + 1;
    return workTimes.any((workTime) {
      final date = DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
      final year = date.year.toString();
      final monthNum = date.month;
      return year == selectedYear && monthNum == selectedMonthNum;
    });
  }

  Map<String, Duration> _calculateTotalsByType() {
    Map<String, Duration> totals = {
      'regular': Duration.zero,
      'sick_leave': Duration.zero,
      'vacation': Duration.zero,
      'vab': Duration.zero,
      'ob': Duration.zero,
    };

    for (var workTime in workTimes) {
      final date = DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
      final year = date.year.toString();
      final month = DateFormat('MMMM').format(date);

      if ((selectedYear == null || year == selectedYear) &&
          (selectedMonth == null || month == selectedMonth)) {
        final clockInTime =
            DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
        final clockOutTime =
            DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockOut']!);
        final duration = clockOutTime.difference(clockInTime);
        final type = workTime['typeOfWorktime'] ?? 'regular';
        totals[type] = (totals[type] ?? Duration.zero) + duration;
      }
    }

    return totals;
  }

  Map<String, dynamic> _getWorkTimeTypeStyle(String type) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    
    switch (type) {
      case 'sick_leave':
        return {'color': themeProvider.getWorkTimeTypeColor('sick_leave'), 'label': langProvider.getText('work_type_sick')};
      case 'vacation':
        return {'color': themeProvider.getWorkTimeTypeColor('vacation'), 'label': langProvider.getText('work_type_vacation')};
      case 'vab':
        return {'color': themeProvider.getWorkTimeTypeColor('vab'), 'label': langProvider.getText('work_type_vab')};
      case 'ob':
        return {'color': themeProvider.colors['accent'], 'label': 'OB'};
      case 'regular':
        return {'color': themeProvider.getWorkTimeTypeColor('regular'), 'label': langProvider.getText('work_type_regular')};
      case 'ob1':
        return {'color': themeProvider.getWorkTimeTypeColor('ob1'), 'label': 'OB1'};
      case 'ob2':
        return {'color': themeProvider.getWorkTimeTypeColor('ob2'), 'label': 'OB2'};
      case 'ob3':
        return {'color': themeProvider.getWorkTimeTypeColor('ob3'), 'label': 'OB3'};
      default:
        return {'color': themeProvider.colors['workRegular'], 'label': langProvider.getText('work_type_unknown')};
    }
  }

  Map<String, List<Map<String, String>>> _groupWorkTimesByMonth() {
  Map<String, List<Map<String, String>>> groupedWorkTimes = {};

  // Filter work times by selected month and year if both are selected
  List<Map<String, String>> filteredWorkTimes = workTimes;
  if (selectedYear != null && selectedMonth != null) {
    final selectedMonthNum = _allMonths.indexOf(selectedMonth!) + 1;
    filteredWorkTimes = workTimes.where((workTime) {
      final date = DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
      final year = date.year.toString();
      final monthNum = date.month;
      return year == selectedYear && monthNum == selectedMonthNum;
    }).toList();
  }

  // If filtering is active, use a single group with the selected month/year
  if (selectedYear != null && selectedMonth != null) {
    final monthYearKey = '$selectedMonth $selectedYear';
    groupedWorkTimes[monthYearKey] = filteredWorkTimes;
  } else {
    // Original grouping logic for all work times
    for (var workTime in workTimes) {
      final date = DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
      final monthKey = '${_allMonths[date.month - 1]} ${date.year}'; // Use translated month name

      if (!groupedWorkTimes.containsKey(monthKey)) {
        groupedWorkTimes[monthKey] = [];
      }
      groupedWorkTimes[monthKey]!.add(workTime);
    }
  }

  // Sort the months in reverse chronological order
  final sortedKeys = groupedWorkTimes.keys.toList()
    ..sort((a, b) {
      // Parse keys as "MonthName Year" using _allMonths for month index
      int parseKey(String key) {
        final parts = key.split(' ');
        final monthIndex = _allMonths.indexOf(parts[0]);
        final year = int.tryParse(parts[1]) ?? 0;
        return year * 100 + monthIndex; // e.g. 202405 for May 2024
      }
      return parseKey(b).compareTo(parseKey(a));
    });

  // Sort work times within each month by date in descending order
  for (var key in groupedWorkTimes.keys) {
    groupedWorkTimes[key]!.sort((a, b) {
      final dateA = DateFormat('yyyy-MM-dd HH:mm').parse(a['clockIn']!);
      final dateB = DateFormat('yyyy-MM-dd HH:mm').parse(b['clockIn']!);
      return dateB.compareTo(dateA); // Descending order
    });
  }

  return Map.fromEntries(
    sortedKeys.map((key) => MapEntry(key, groupedWorkTimes[key]!)),
  );
}

  // Create a separate widget for the work times list
  Widget _buildWorkTimesList(
      Map<String, List<Map<String, String>>> groupedWorkTimes) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);

    // Get the current locale for date formatting
    final String locale = langProvider.currentLanguage == 'sv' ? 'sv_SE' : 'en_US';

    bool hasNoEntries = groupedWorkTimes.isEmpty;
    bool hasNoFilteredEntries = selectedYear != null &&
        selectedMonth != null &&
        groupedWorkTimes.isNotEmpty &&
        groupedWorkTimes.values.every((list) => list.isEmpty);

    if (hasNoEntries || hasNoFilteredEntries) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 64,
              color: colors['textColor']!.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(
              selectedYear != null && selectedMonth != null
                  ? '${langProvider.getText('no_entries_for_period')} $selectedMonth $selectedYear'
                  : langProvider.getText('no_entries'),
              style: TextStyle(
                fontSize: 18,
                color: colors['textColor']!.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              langProvider.getText('entries_will_appear'),
              style: TextStyle(
                fontSize: 14,
                color: colors['textColor']!.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      );
    }
    
    // Get screen width to determine layout
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;

    return ListView.builder(
      itemCount: groupedWorkTimes.length,
      itemBuilder: (context, monthIndex) {
        final monthKey = groupedWorkTimes.keys.elementAt(monthIndex);
        final monthWorkTimes = groupedWorkTimes[monthKey]!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Month header with localization
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 24.0, 16.0, 8.0),
              child: Text(
                _localizeMonthYearHeader(monthKey, locale),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: colors['textColor'],
                ),
              ),
            ),
            // Divider to separate month title from entries
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Divider(
                color: colors['accent'],
                thickness: 2,
              ),
            ),
            
            // Responsive layout for work time entries - grid on wide screens, list on narrow screens
            Padding(
              padding: const EdgeInsets.only(left: 16.0, right: 16.0),
              child: isWideScreen 
                // Grid layout for wide screens
                ? GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: screenWidth > 1200 ? 3 : 2,  // 3 columns on very wide screens, 2 on medium
                      childAspectRatio: 2.2,  // Adjust this ratio based on your card content
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                    ),
                    itemCount: monthWorkTimes.length,
                    itemBuilder: (context, index) => _buildWorkTimeCard(monthWorkTimes[index], isWideScreen),
                  )
                // List layout for narrow screens  
                : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: monthWorkTimes.length,
                    itemBuilder: (context, index) => _buildWorkTimeCard(monthWorkTimes[index], isWideScreen),
                  ),
            ),
          ],
        );
      },
    );
  }

  // Extract work time card building to a separate method
  Widget _buildWorkTimeCard(Map<String, String> workTime, bool isWideScreen) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);
    
    final clockIn = workTime['clockIn']!;
    final clockOut = workTime['clockOut']!;
    final payType = workTime['payType'] ?? 'N/A';
    final typeOfWorktime = workTime['typeOfWorktime'] ?? 'regular';
    
    final date = DateFormat('yyyy-MM-dd HH:mm').parse(clockIn);
    // Use locale-aware date formatting for the date chip
    final String locale = langProvider.currentLanguage == 'sv' ? 'sv_SE' : 'en_US';
    final formattedDate = DateFormat('EEE, MMM dd', locale).format(date);
    
    // Calculate the duration for display
    final clockInTime = DateFormat('yyyy-MM-dd HH:mm').parse(clockIn);
    final clockOutTime = DateFormat('yyyy-MM-dd HH:mm').parse(clockOut);
    final duration = clockOutTime.difference(clockInTime);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final durationText = '$hours h ${minutes.toString().padLeft(2, '0')} min';
    
    // Get the appropriate style and color for this work time type
    final typeStyle = _getWorkTimeTypeStyle(typeOfWorktime);
    final typeColor = typeStyle['color'] as Color;
    
    // Different card styling based on work type
    BoxDecoration cardDecoration;
    if (typeOfWorktime == 'vacation') {
      cardDecoration = BoxDecoration(
        gradient: LinearGradient(
          colors: [
            typeColor.withValues(alpha: 0.1),
            colors['cardBackground']!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: typeColor.withValues(alpha: 0.3), width: 1),
      );
    } else if (typeOfWorktime == 'sick_leave') {
      cardDecoration = BoxDecoration(
        color: colors['cardBackground'],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: typeColor.withValues(alpha: 0.5), width: 1),
        boxShadow: [
          BoxShadow(
            color: typeColor.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      );
    } else {
      cardDecoration = BoxDecoration(
        color: colors['cardBackground'],
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      );
    }
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: isWideScreen 
        // Wide screen layout - more compact horizontal layout
        ? Container(
            decoration: cardDecoration,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row with date and type badges
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Date badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: colors['accent'],
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          formattedDate,
                          style: TextStyle(
                            color: colors['textColor'],
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      
                      // Type badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              typeOfWorktime == 'vacation' 
                                ? Icons.beach_access 
                                : typeOfWorktime == 'sick_leave'
                                  ? Icons.medical_services
                                  : typeOfWorktime == 'vab'
                                    ? Icons.child_care
                                    : Icons.work,
                              color: typeColor,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              typeStyle['label'],
                              style: TextStyle(
                                color: typeColor,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  
                  Expanded(
                    child: Center(
                      child: typeOfWorktime == 'vacation'
                        ? Text(
                            langProvider.getText('vacation_day'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: colors['textColor'],
                            ),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Times row
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.login,
                                    color: colors['textColor']!.withValues(alpha: 0.6),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    DateFormat('HH:mm').format(DateFormat('yyyy-MM-dd HH:mm').parse(clockIn)),
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: colors['textColor'],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Icon(
                                    Icons.logout,
                                    color: colors['textColor']!.withValues(alpha: 0.6),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    DateFormat('HH:mm').format(DateFormat('yyyy-MM-dd HH:mm').parse(clockOut)),
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: colors['textColor'],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // Duration row
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.timelapse,
                                    color: colors['accent'],
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    durationText,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: colors['textColor'],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                    ),
                  ),
                  
                  // OB type badge if applicable
                  if (typeOfWorktime == 'regular' && (payType == 'OB1' || payType == 'OB2' || payType == 'OB3'))
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: payType == 'OB1'
                              ? themeProvider.getWorkTimeTypeColor('ob1').withValues(alpha: 0.1)
                              : payType == 'OB2'
                                  ? themeProvider.getWorkTimeTypeColor('ob2').withValues(alpha: 0.1)
                                  : themeProvider.getWorkTimeTypeColor('ob3').withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: payType == 'OB1'
                                ? themeProvider.getWorkTimeTypeColor('ob1')
                                : payType == 'OB2'
                                    ? themeProvider.getWorkTimeTypeColor('ob2')
                                    : themeProvider.getWorkTimeTypeColor('ob3'),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          payType,
                          style: TextStyle(
                            color: payType == 'OB1'
                                ? themeProvider.getWorkTimeTypeColor('ob1')
                                : payType == 'OB2'
                                    ? themeProvider.getWorkTimeTypeColor('ob2')
                                    : themeProvider.getWorkTimeTypeColor('ob3'),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          )
        // Original mobile layout - vertical timeline layout
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left side - date column with timeline
                Column(
                  children: [
                    // Date chip
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: colors['accent'],
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        formattedDate,
                        style: TextStyle(
                          color: colors['textColor'],
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                
                // Main content area
                Expanded(
                  child: Container(
                    decoration: cardDecoration,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header row with type badge and optional OB badge
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // Type badge
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: typeColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      typeOfWorktime == 'vacation' 
                                        ? Icons.beach_access 
                                        : typeOfWorktime == 'sick_leave'
                                          ? Icons.medical_services
                                          : typeOfWorktime == 'vab'
                                            ? Icons.child_care
                                            : Icons.work,
                                      color: typeColor,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      typeStyle['label'],
                                      style: TextStyle(
                                        color: typeColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              
                              // OB type badge if applicable
                              if (typeOfWorktime == 'regular' && 
                                  (payType == 'OB1' || payType == 'OB2' || payType == 'OB3'))
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: payType == 'OB1'
                                        ? themeProvider.getWorkTimeTypeColor('ob1').withValues(alpha: 0.1)
                                        : payType == 'OB2'
                                            ? themeProvider.getWorkTimeTypeColor('ob2').withValues(alpha: 0.1)
                                            : themeProvider.getWorkTimeTypeColor('ob3').withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: payType == 'OB1'
                                          ? themeProvider.getWorkTimeTypeColor('ob1')
                                          : payType == 'OB2'
                                              ? themeProvider.getWorkTimeTypeColor('ob2')
                                              : themeProvider.getWorkTimeTypeColor('ob3'),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    payType,
                                    style: TextStyle(
                                      color: payType == 'OB1'
                                          ? themeProvider.getWorkTimeTypeColor('ob1')
                                          : payType == 'OB2'
                                              ? themeProvider.getWorkTimeTypeColor('ob2')
                                              : themeProvider.getWorkTimeTypeColor('ob3'),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          
                          // Content based on work time type
                          if (typeOfWorktime == 'vacation')
                            // For vacation, just show the date
                            Padding(
                              padding: const EdgeInsets.only(top: 12.0),
                              child: Text(
                                langProvider.getText('vacation_day'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: colors['textColor'],
                                ),
                              ),
                            )
                          else
                            // For other work types, show times and duration
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 12),
                                // Times with icons
                                Row(
                                  children: [
                                    Icon(
                                      Icons.login,
                                      color: colors['textColor']!.withValues(alpha: 0.6),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      DateFormat('HH:mm').format(DateFormat('yyyy-MM-dd HH:mm').parse(clockIn)),
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                    const SizedBox(width: 24),
                                    Icon(
                                      Icons.logout,
                                      color: colors['textColor']!.withValues(alpha: 0.6),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      DateFormat('HH:mm').format(DateFormat('yyyy-MM-dd HH:mm').parse(clockOut)),
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                  ],
                                ),
                                // Duration with icon
                                Padding(
                                  padding: const EdgeInsets.only(top: 8.0),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.timelapse,
                                        color: colors['accent'],
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        durationText,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: colors['textColor'],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  // Helper widget to create section headers
  Widget _buildSectionHeader(String title) {
    final colors = Provider.of<ThemeProvider>(context, listen: false).colors;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
          color: colors['textColor']!.withValues(alpha: 0.7),
        ),
      ),
    );
  }

  // Updated summary row with icon and better formatting
  Widget _buildSummaryRow(
      String label, double hours, IconData icon, Color color) {
    final colors = Provider.of<ThemeProvider>(context, listen: false).colors;
    Provider.of<LanguageProvider>(context, listen: false);
    
    final int wholeHours = hours.floor();
    final int minutes = ((hours - wholeHours) * 60).round();
    final String formattedTime =
        '$wholeHours h ${minutes.toString().padLeft(2, '0')} min';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(
            icon,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: colors['textColor']),
            ),
          ),
          Text(
            formattedTime,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: colors['textColor'],
            ),
          ),
        ],
      ),
    );
  }

  // Updated monthly summary container with scrollable layout
  Widget _buildMonthlySummaryContainer() {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    final totalsByType = _calculateTotalsByType();
    final bool hasData = _hasDataForSelectedMonth();
    final langProvider = Provider.of<LanguageProvider>(context);

    return Card(
      elevation: 4,
      margin: const EdgeInsets.only(bottom: 16.0, left: 16.0, right: 16.0),
      color: colors['cardBackground'],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Column(
        mainAxisSize: MainAxisSize.min, // Don't expand to fill the parent
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header container remains outside scrollview
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: colors['accent'],
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12.0),
                topRight: Radius.circular(12.0),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bar_chart,
                  color: colors['textColor'],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${langProvider.getText('monthly_summary')} ${widget.userName}',
                    style: TextStyle(
                      color: colors['textColor'],
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!hasData)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: colors['textColor']!.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      langProvider.getText('no_data'),
                      style: TextStyle(
                        fontSize: 12,
                        color: colors['textColor'],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Content area - removed Expanded so we can scroll properly
          !hasData
            // If there's no data, show a placeholder message
            ? Container(
                padding: const EdgeInsets.all(32.0),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.hourglass_empty,
                      size: 48,
                      color: colors['textColor']!.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${langProvider.getText('no_work_data_for')} ${selectedMonth ?? ""} ${selectedYear ?? ""}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors['textColor']!.withValues(alpha: 0.6),
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              )
            // When there is data, show scrollable content
            : Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Regular Time Section
                    _buildSectionHeader(langProvider.getText('regular_time')),
                    _buildSummaryRow(
                      langProvider.getText('total_hours'),
                      monthlySummary['total_time'],
                      Icons.access_time,
                      colors['accent']!,
                    ),
                    Divider(height: 24, color: colors['textColor']!.withValues(alpha: 0.2)),

                    // OB Time Section
                    _buildSectionHeader(langProvider.getText('overtime_categories')),
                    _buildSummaryRow(
                      langProvider.getText('ob1_time'),
                      monthlySummary['ob1_time'],
                      Icons.monetization_on,
                      themeProvider.getWorkTimeTypeColor('ob1'),
                    ),
                    _buildSummaryRow(
                      langProvider.getText('ob2_time'),
                      monthlySummary['ob2_time'],
                      Icons.monetization_on,
                      themeProvider.getWorkTimeTypeColor('ob2'),
                    ),
                    _buildSummaryRow(
                      langProvider.getText('ob3_time'),
                      monthlySummary['ob3_time'],
                      Icons.monetization_on,
                      themeProvider.getWorkTimeTypeColor('ob3'),
                    ),
                    Divider(height: 24, color: colors['textColor']!.withValues(alpha: 0.2)),

                    // Leave Section
                    _buildSectionHeader(langProvider.getText('leave')),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Row(
                        children: [
                          Icon(
                            Icons.beach_access,
                            color: themeProvider.getWorkTimeTypeColor('vacation'),
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              langProvider.getText('vacation_days'),
                              style: TextStyle(color: colors['textColor']),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: themeProvider.getWorkTimeTypeColor('vacation').withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              '$vacationDays ${langProvider.getText('days')}',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: themeProvider.getWorkTimeTypeColor('vacation')),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildSummaryRow(
                      langProvider.getText('sick_leave'),
                      totalsByType['sick_leave']!.inHours.toDouble() +
                          (totalsByType['sick_leave']!.inMinutes.remainder(60) /
                              60),
                      Icons.medical_services,
                      themeProvider.getWorkTimeTypeColor('sick_leave'),
                    ),
                    _buildSummaryRow(
                      langProvider.getText('vab_time'),
                      totalsByType['vab']!.inHours.toDouble() +
                          (totalsByType['vab']!.inMinutes.remainder(60) / 60),
                      Icons.child_care,
                      themeProvider.getWorkTimeTypeColor('vab'),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  // Helper method to build a styled dropdown
  Widget _buildStyledDropdown({
    required String? value,
    required List<String> items,
    required IconData icon,
    required String label,
    required Function(String?) onChanged,
  }) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors['textColor']!.withValues(alpha: 0.3),
        ),
        color: colors['cardBackground'],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Label with icon
          Row(
            children: [
              Icon(icon, size: 16, color: colors['accent']),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: colors['textColor']!.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Dropdown
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              icon: Icon(
                Icons.arrow_drop_down,
                color: colors['accent'],
              ),
              dropdownColor: colors['cardBackground'],
              items: items
                  .map((item) => DropdownMenuItem(
                        value: item,
                        child: Text(
                          item,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: colors['textColor'],
                          ),
                        ),
                      ))
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
  

  // Helper method to localize month year headers
  String _localizeMonthYearHeader(String monthYearKey, String locale) {
    try {
      // Parse the original month year string (e.g., "April 2023")
      final date = DateFormat('MMMM yyyy').parse(monthYearKey);
      // Format with the appropriate locale
      return DateFormat('MMMM yyyy', locale).format(date);
    } catch (e) {
      _logger.warning('Error formatting month header: $e');
      return monthYearKey; // Return original if there's an error
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);
    final groupedWorkTimes = _groupWorkTimesByMonth();

    if (!_localeReady) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      appBar: AppHeader(
        companyName: langProvider.getText('work_times'),
        userName: widget.userName,
        onLogout: _logout,
            actions: [
            ],
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator(color: colors['accent']))
          : Container(
              color: colors['background'],
              child: Column(
                children: [
                  // Styled control card
                  Card(
                    margin: const EdgeInsets.all(16.0),
                    elevation: 2,
                    color: colors['cardBackground'],
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          // Year and month selection with improved styling
                          Row(
                            children: [
                              Expanded(
                                child: _buildStyledDropdown(
                                  value: selectedYear,
                                  items: _getAvailableYears(),
                                  icon: Icons.calendar_today,
                                  label: langProvider.getText('year'),
                                  onChanged: (value) {
                                    setState(() {
                                      selectedYear = value;
                                      _fetchMonthlySummary();
                                      _fetchVacationDays();
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _buildStyledDropdown(
                                  value: selectedMonth,
                                  items: _getAvailableMonths(),
                                  icon: Icons.date_range,
                                  label: langProvider.getText('month'),
                                  onChanged: (value) {
                                    setState(() {
                                      selectedMonth = value;
                                      _fetchMonthlySummary();
                                      _fetchVacationDays();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),

                          // Add spacing between dropdowns and view selection
                          const SizedBox(height: 16),

                          // View selection
                          SegmentedButton<String>(
                            segments: [
                              ButtonSegment<String>(
                                value: 'Summary',
                                label: Text(langProvider.getText('summary')),
                                icon: const Icon(Icons.bar_chart),
                              ),
                              ButtonSegment<String>(
                                value: 'Work Times',
                                label: Text(langProvider.getText('work_times')),
                                icon: const Icon(Icons.list_alt),
                              ),
                            ],
                            selected: {_selectedView},
                            onSelectionChanged: (Set<String> newSelection) {
                              setState(() {
                                _selectedView = newSelection.first;

                                // Refresh summary data when switching to Summary view
                                if (_selectedView == 'Summary') {
                                  _fetchMonthlySummary();
                                  _fetchVacationDays();
                                }
                              });
                            },
                            style: ButtonStyle(
                              backgroundColor:
                                  WidgetStateProperty.resolveWith<Color>(
                                (Set<WidgetState> states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return colors['accent']!;
                                  }
                                  return colors['cardBackground']!;
                                },
                              ),
                              foregroundColor:
                                  WidgetStateProperty.resolveWith<Color>(
                                (Set<WidgetState> states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return colors['textColor']!;
                                  }
                                  return colors['textColor']!.withValues(alpha: 0.7);
                                },
                              ),
                              // Add icon color property to ensure icons are white when selected
                              iconColor:
                                  WidgetStateProperty.resolveWith<Color>(
                                (Set<WidgetState> states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return colors['textColor']!;
                                  }
                                  return colors['textColor']!.withValues(alpha: 0.7);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Main content area - wrapped in Expanded + SingleChildScrollView
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          // Show either summary or work times list based on selection
                          if (_selectedView == 'Summary')
                            _buildMonthlySummaryContainer(),
                            
                          if (_selectedView == 'Work Times')
                            SizedBox(
                              // Set a reasonable height for the work times list
                              height: MediaQuery.of(context).size.height - 250, // Adjust based on your header size
                              child: _buildWorkTimesList(groupedWorkTimes),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}
