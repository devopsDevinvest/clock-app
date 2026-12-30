import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/year_service.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import '../everyone/login_page.dart';
import '../language/language_provider.dart'; // Add this import
import '../api_constants.dart';

class AdminSchemePage extends StatefulWidget {
  const AdminSchemePage({super.key});

  @override
  State<AdminSchemePage> createState() => _AdminSchemePageState();
}

class _AdminSchemePageState extends State<AdminSchemePage> {
  final YearService _yearService = YearService();
  String? selectedYear;
  String? selectedUserId;
  String? selectedMonth;
  List<Map<String, dynamic>> users = [];
  Map<String, Map<String, String>> schedules = {};
  // New map to store all workers' schedules by date
  Map<String, List<Map<String, dynamic>>> allWorkersSchedules = {};
  Set<String> selectedDates = {};
  bool isSelectionMode = false;
  int remainingVacationDays = 25;
  bool _isInitialized = false;
  // Store years list to maintain consistency
  List<String> _years = [];
  // Add a map to store year objects with their IDs
  Map<String, int> _yearIdMap = {};
  // Replace the hardcoded _months list with an empty list that will be filled with translations
  List<String> _months = [];

  // Add properties for header
  String companyName = '';
  String userName = '';

  // Add a map to store holidays by date with their type
  Map<String, String> _holidays = {};
  bool _isLoadingHolidays = false;

  String userSearchQuery = '';
  List<Map<String, dynamic>> filteredUsers = [];

  @override
  void initState() {
    super.initState();
    try {
      _initializeMonths(); // Add this line to initialize months with translations
      _initializeData();
      _fetchUsers();
      // Add this line to fetch years from the backend
      _fetchYears();
      _loadCompanyAndUserInfo(); // Add this line
      filteredUsers = users; // Initialize filteredUsers
    } catch (e) {
      // We'll handle this in the build method
    }
  }

  // New method to initialize months with translations
  void _initializeMonths() {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    _months = [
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

  // Add method to load company name and user name for the header
  Future<void> _loadCompanyAndUserInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final companyId = prefs.getString('companyId');
      final token = prefs.getString('token');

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading company/user info: $e')),
        );
      }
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

  void _initializeData() {
    // Set default year and month
    final now = DateTime.now();
    selectedYear = now.year.toString();
    
    // Only set the selectedMonth if _months has been populated
    if (_months.isNotEmpty) {
      selectedMonth = _months[now.month - 1];
    } else {
      // Fallback in case _months hasn't been populated yet
      selectedMonth = 'January';
    }
  }

  // Add a new method to fetch holidays for the selected year
  Future<void> _fetchHolidays() async {
    if (selectedYear == null || !_yearIdMap.containsKey(selectedYear)) {
      setState(() {
        _holidays.clear();
      });
      return;
    }

    setState(() {
      _isLoadingHolidays = true;
    });

    final yearId = _yearIdMap[selectedYear];

    try {
      final yearDetails = await _yearService.getYearDetails(yearId!);
      final List<dynamic> holidaysData = yearDetails['holidays'] ?? [];

      if (mounted) {
        setState(() {
          _holidays = _yearService.transformHolidaysToMap(holidaysData);
          _isLoadingHolidays = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingHolidays = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading holidays: $e')),
        );
      }
    }
  }

  // Add a new method to fetch years from the backend
  Future<void> _fetchYears() async {
    try {
      final years = await _yearService.getYears();

      // Convert to a list of year strings and a map of year to ID
      final List<String> yearsList = [];
      final Map<String, int> yearIdMap = {};

      for (var year in years) {
        final yearStr = year['year'].toString();
        yearsList.add(yearStr);
        yearIdMap[yearStr] = year['id'];
      }

      if (mounted) {
        setState(() {
          // If we got years from the backend, use them
          if (yearsList.isNotEmpty) {
            _years = yearsList;
            _yearIdMap = yearIdMap;

            // Default to current year if it exists in the list, otherwise use the latest year
            final currentYear = DateTime.now().year.toString();
            if (_years.contains(currentYear)) {
              selectedYear = currentYear;
            } else if (_years.isNotEmpty) {
              // Sort years in descending order to get the latest
              final sortedYears = [..._years];
              sortedYears.sort((a, b) => int.parse(b).compareTo(int.parse(a)));
              selectedYear = sortedYears.first;
            }
          } else {
            // No years from backend, use current year
            _years = [DateTime.now().year.toString()];
            selectedYear = _years.first;
          }
        });

        // Fetch holidays after updating the years
        _fetchHolidays();
      }

      // After updating years, fetch schedules if a user is selected
      if (selectedUserId != null) {
        _fetchSchedules();
      } else {
        _fetchAllWorkersSchedules();
      }
    } catch (e) {
      // Set default years as fallback
      final currentYear = DateTime.now().year;
      setState(() {
        _years = [currentYear.toString()];
        selectedYear = currentYear.toString();
      });
    }
  }

  Future<void> _fetchUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final response = await http.get(
        Uri.parse(ApiConstants.users),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            users = List<Map<String, dynamic>>.from(json.decode(response.body));
            filteredUsers = users; // Update filteredUsers after fetch
            _isInitialized = true;
          });
        }

        // After fetching users, fetch all workers' schedules if no specific user is selected
        if (selectedUserId == null) {
          _fetchAllWorkersSchedules();
        }
      }
    } catch (e) {
      if (mounted) {
        final langProvider = Provider.of<LanguageProvider>(context, listen: false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${langProvider.getText("error_loading_users")}: $e')),
        );
      }
    }
  }

  // New method to fetch schedules for all workers
  Future<void> _fetchAllWorkersSchedules() async {
    if (!_isInitialized || users.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    try {
      allWorkersSchedules.clear();
      final yearValue =
          selectedYear != null ? int.parse(selectedYear!) : DateTime.now().year;
      for (var user in users) {
        final userId = user['id'].toString();
        final response = await http.get(
          Uri.parse(ApiConstants.workSchedules(userId: userId, year: yearValue)),
          headers: {'Authorization': 'Bearer $token'},
        );

        if (response.statusCode == 200) {
          final List<dynamic> data = json.decode(response.body);

          // Process each schedule and add to the allWorkersSchedules map
          for (var schedule in data) {
            final date = schedule['date'];
            final workerData = {
              'userId': userId,
              'firstName': user['first_name'],
              'lastName': user['last_name'],
              'startTime': schedule['startTime'],
              'endTime': schedule['endTime'],
              'type': schedule['type'] ?? 'regular',
            };

            if (allWorkersSchedules.containsKey(date)) {
              // Check if this worker already has an entry for this date
              bool workerAlreadyAdded = allWorkersSchedules[date]!
                  .any((existingWorker) => existingWorker['userId'] == userId);

              // Only add if worker doesn't already have an entry for this date
              if (!workerAlreadyAdded) {
                allWorkersSchedules[date]!.add(workerData);
              }
            } else {
              allWorkersSchedules[date] = [workerData];
            }
          }
        }
      }
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading all schedules: $e')),
        );
      }
    }
  }

  // Helper method to get initials from name
  String _getInitials(String firstName, String lastName) =>
      [firstName, lastName].where((n) => n.isNotEmpty).map((n) => n[0].toUpperCase()).join();

  // Large calendar cell: date on top, who works (or the shift) below
  Widget _buildWideDayContent(
    DateTime date,
    Map<String, Color> colors,
    LanguageProvider langProvider, {
    required bool isToday,
    required String holidayType,
    required bool isSelected,
  }) {
    final dateString = DateFormat('yyyy-MM-dd').format(date);
    final schedule = selectedUserId == null ? null : schedules[dateString];
    final workers = selectedUserId == null
        ? (allWorkersSchedules[dateString] ?? [])
        : const <Map<String, dynamic>>[];
    const maxChips = 3;

    Widget chip(String label, Color color) => Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(label,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        );

    final isVacation = schedule?['type'] == 'vacation';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                  color: isToday ? colors['accent'] : colors['textColor'],
                ),
              ),
              const Spacer(),
              if (isSelected)
                Icon(Icons.check_circle, size: 14, color: colors['accent'])
              else if (holidayType == 'OB2' || holidayType == 'OB3')
                Text(
                  holidayType,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors['work$holidayType'],
                  ),
                ),
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                if (schedule != null)
                  chip(isVacation ? langProvider.getText('vacation') : schedule['time']!,
                      isVacation ? colors['workVacation']! : colors['accent']!),
                for (final worker in workers.take(maxChips))
                  chip(
                    _getInitials('${worker['firstName'] ?? ''}', '${worker['lastName'] ?? ''}'),
                    worker['type'] == 'vacation' ? colors['workVacation']! : colors['accent']!,
                  ),
                if (workers.length > maxChips)
                  chip('+${workers.length - maxChips}', colors['muted']!),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Add a new method to show workers for a specific date
  void _showWorkersForDate(String dateString) {
    final workersForDay = allWorkersSchedules[dateString] ?? [];
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    
    
    if (workersForDay.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('no_workers_scheduled'))),
      );
      return;
    }

    final date = DateTime.parse(dateString);

    showDialog(
      context: context,
      builder: (context) {
        final langProvider = Provider.of<LanguageProvider>(context);
        final themeProvider = Provider.of<ThemeProvider>(context);
        final colors = themeProvider.colors;
        final screenWidth = MediaQuery.of(context).size.width;
        final isWideScreen = screenWidth > 800;
        // Use AlertDialog with constraints to limit width, but keep classic look
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isWideScreen ? 380 : double.infinity,
            ),
            child: AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Column(
                children: [
                  Text(
                    DateFormat('EEEE').format(date),
                    style: TextStyle(fontSize: 14, color: Color.alphaBlend(colors['textColor']!.withAlpha(178), colors['background']!)),
                  ),
                  Text(
                    DateFormat('MMMM d, yyyy').format(date),
                    style: TextStyle(fontSize: 18, color: colors['textColor']),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: workersForDay.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    color: Color.alphaBlend(colors['accent']!.withAlpha(76), colors['background']!),
                  ),
                  itemBuilder: (context, index) {
                    final worker = workersForDay[index];
                    final name = "${worker['firstName']} ${worker['lastName']}";
                    final isVacation = worker['type'] == 'vacation';

                    return ListTile(
                      tileColor: colors['background'],
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 0),
                      leading: CircleAvatar(
                        backgroundColor: isVacation
                            ? Color.alphaBlend(colors['workVacation']!.withAlpha(51), colors['background']!)
                            : Color.alphaBlend(colors['accent']!.withAlpha(51), colors['background']!),
                        child: Icon(
                          isVacation ? Icons.beach_access : Icons.person,
                          color: isVacation ? colors['workVacation'] : colors['accent'],
                          size: 20,
                        ),
                      ),
                      title: Text(
                        name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colors['textColor'],
                        ),
                      ),
                      subtitle: Text(
                        isVacation
                            ? langProvider.getText('on_vacation')
                            : '${worker['startTime']} - ${worker['endTime']}',
                        style: TextStyle(
                          color: isVacation ? colors['workVacation'] : Color.alphaBlend(colors['textColor']!.withAlpha(204), colors['background']!),
                        ),
                      ),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: colors['accent'],
                  ),
                  child: Text(
                    langProvider.getText('close'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDayBox(DateTime date, {double? dynamicBoxSize, double? dynamicMargin}) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);

    final isToday = DateTime.now().day == date.day &&
        DateTime.now().month == date.month &&
        DateTime.now().year == date.year;
    final String dateString = DateFormat('yyyy-MM-dd').format(date);
    final bool canEdit = selectedUserId != null;
    final bool isSelected = selectedDates.contains(dateString);
    final bool isVacation = schedules[dateString]?['type'] == 'vacation';

    final workersForThisDate = allWorkersSchedules[dateString] ?? [];
    final bool hasWorkersScheduled = workersForThisDate.isNotEmpty;

    final String holidayType = _holidays[dateString] ?? '';

    Color? dayColor;
    if (isVacation) {
      dayColor = Color.alphaBlend(colors['workVacation']!.withAlpha(28), colors['cardBackground']!);
    } else if (holidayType == 'OB2') {
      dayColor = Color.alphaBlend(colors['workOB2']!.withAlpha(28), colors['cardBackground']!);
    } else if (holidayType == 'OB3') {
      dayColor = Color.alphaBlend(colors['workOB3']!.withAlpha(28), colors['cardBackground']!);
    } else if (isToday) {
      dayColor = Color.alphaBlend(colors['accent']!.withAlpha(25), colors['cardBackground']!);
    } else if (isSelected) {
      dayColor = Color.alphaBlend(colors['accent']!.withAlpha(76), colors['cardBackground']!);
    } else {
      dayColor = colors['cardBackground'];
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;

    // --- DYNAMIC SIZING ---
    double boxSize;
    double marginSize;
    if (isWideScreen && dynamicBoxSize != null && dynamicMargin != null) {
      // Make boxes much larger for wide screens
      boxSize = dynamicBoxSize * 1.3;
      marginSize = dynamicMargin;
    } else if (isWideScreen) {
      boxSize = 180;
      marginSize = 12;
    } else {
      boxSize = 38;
      marginSize = 2;
    }

    // Make text a lot smaller for wide screens
    double dayFontSize = isWideScreen ? (boxSize * 0.11) : 10;
    double timeFontSize = isWideScreen ? (boxSize * 0.08) : 10;
    double vacationFontSize = isWideScreen ? (boxSize * 0.07) : 10;
    double initialsFontSize = isWideScreen ? (boxSize * 0.06) : 8;

    return GestureDetector(
      onTap: () {
        if (selectedUserId == null) {
          // ADMIN VIEW - Show workers for this date
          if (hasWorkersScheduled) {
            _showWorkersForDate(dateString);
          }
        } else {
          // WORKER VIEW - Handle selection mode
          if (isSelectionMode) {
            setState(() {
              if (isSelected) {
                selectedDates.remove(dateString);
                if (selectedDates.isEmpty) {
                  isSelectionMode = false;
                }
              } else {
                selectedDates.add(dateString);
              }
            });
          } else {
            setState(() {
              isSelectionMode = true;
              selectedDates = {dateString};
            });
          }
        }
      },
      onLongPress: canEdit
          ? () {
              if (!isSelectionMode) {
                setState(() {
                  isSelectionMode = true;
                  selectedDates = {dateString};
                });
              }
            }
          : null,
      child: Container(
        margin: EdgeInsets.all(marginSize),
        width: boxSize,
        height: boxSize,
        decoration: BoxDecoration(
          color: dayColor,
          border: Border.all(
            color: isSelected
                ? colors['accent']!
                : isToday 
                    ? colors['accent']!
                    : colors['border']!,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: isWideScreen
            ? _buildWideDayContent(date, colors, langProvider, isToday: isToday, holidayType: holidayType, isSelected: isSelected)
            : Stack(
          children: [
            Positioned.fill(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    date.day.toString(),
                    style: TextStyle(
                      fontSize: dayFontSize,
                      fontWeight: isToday ? FontWeight.w600 : FontWeight.normal,
                      color: isToday ? colors['accent'] : colors['textColor'],
                    ),
                  ),
                  if (selectedUserId != null && schedules[dateString] != null) ...[
                    const SizedBox(height: 2),
                    if (isVacation) ...[
                      Text(
                        langProvider.getText('vacation'),
                        style: TextStyle(
                          fontSize: vacationFontSize,
                          fontWeight: FontWeight.w600,
                          color: colors['workVacation'],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      Text(
                        schedules[dateString]!['time']!.split('-')[0],
                        style: TextStyle(
                          fontSize: timeFontSize,
                          fontWeight: FontWeight.w600,
                          color: colors['textColor'],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        schedules[dateString]!['time']!.split('-')[1],
                        style: TextStyle(
                          fontSize: timeFontSize,
                          fontWeight: FontWeight.w600,
                          color: colors['textColor'],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                  
                  // ...existing code...
                  // Show worker indicators for admin view
                  // Show worker indicators for admin view
                  if (selectedUserId == null && hasWorkersScheduled) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ...workersForThisDate
                              .where((worker) => worker['type'] != 'vacation') // Only show non-vacation workers
                              .take(6)
                              .map((worker) {
                            final Color boxColor = colors['accent']!;
                            return Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: boxColor,
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(
                                  color: colors['cardBackground']!,
                                  width: 1,
                                ),
                              ),
                            );
                          }),
                          if (workersForThisDate.where((worker) => worker['type'] != 'vacation').length > 6)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Text(
                                '...',
                                style: TextStyle(
                                  fontSize: initialsFontSize + 2,
                                  color: colors['textColor'],
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  
                ],
              ),
            ),
            
            // Holiday indicator
            if (holidayType.isNotEmpty && holidayType != 'OB1')
              Positioned(
                top: 2,
                right: 2,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: holidayType == 'OB2' ? colors['workOB2'] : colors['workOB3'],
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              
            // Selection indicator
            if (isSelected)
              Positioned(
                bottom: 2,
                right: 2,
                child: Icon(
                  Icons.check_circle,
                  color: colors['accent'],
                  size: 12,
                ),
              ),
          ],
        ),
      ),
    );
  }

// Enhance the calendar grid for better display on all screens
  Widget _buildCalendarGrid(DateTime month) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final firstDay = DateTime(month.year, month.month, 1);
    final firstWeekday = firstDay.weekday;
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;
    final langProvider = Provider.of<LanguageProvider>(context);
    
    // --- DYNAMIC SIZING FOR WIDE SCREENS ---
    double dynamicBoxSize = 75;
    double dynamicMargin = 2;
    double aspectRatio = 1; // Square boxes
    double mainAxisSpacing = 1;
    double crossAxisSpacing = 1;

    if (isWideScreen) {
      // Use a fixed gap between boxes for wide screens
      crossAxisSpacing = mainAxisSpacing = 8;
      // Calculate available width for calendar grid (maxWidth from parent container or screen)
      double availableWidth = screenWidth > 900 ? 880 : screenWidth;
      // 7 columns, 6 gaps between them
      dynamicBoxSize = ((availableWidth - (crossAxisSpacing * 6)) / 7).clamp(120, 180);
      dynamicMargin = 0; // Let the grid handle spacing
      aspectRatio = 1.5;
    }

    // Get translated weekday abbreviations
    final weekdays = [
      langProvider.getText('mon_abbr'),
      langProvider.getText('tue_abbr'),
      langProvider.getText('wed_abbr'),
      langProvider.getText('thu_abbr'),
      langProvider.getText('fri_abbr'),
      langProvider.getText('sat_abbr'),
      langProvider.getText('sun_abbr'),
    ];

    // Wide screens have a separate weekday row, small ones keep it in the grid
    final headerCells = isWideScreen ? 0 : 7;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Improved month header with styling
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12.0),
          child: Text(
            DateFormat('MMMM yyyy').format(month),
            style: TextStyle(
              fontSize: isWideScreen ? 26 : 20,
              letterSpacing: -0.5,
              fontWeight: FontWeight.w600,
              color: colors['textColor'],
            ),
          ),
        ),
        const SizedBox(height: 8), // Reduced space
        if (isWideScreen)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Row(
              children: [
                for (final weekday in weekdays)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(weekday,
                          style: TextStyle(
                              color: colors['muted'], fontSize: 13, fontWeight: FontWeight.w500)),
                    ),
                  ),
              ],
            ),
          ),
        // Calendar grid with more consistent aspect ratio
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: aspectRatio, // Use the calculated aspect ratio
            mainAxisSpacing: mainAxisSpacing, // Less spacing on mobile
            crossAxisSpacing: crossAxisSpacing, // Less spacing on mobile
          ),
          itemCount: headerCells + daysInMonth + (firstWeekday - 1),
          itemBuilder: (context, index) {
            if (index < headerCells) {
              // Weekday headers with NO background/opacity, just plain text
              return Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                margin: const EdgeInsets.only(bottom: 2.0),
                // No decoration/background here!
                child: Text(
                  weekdays[index],
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: colors['muted'],
                    fontSize: 10,
                  ),
                ),
              );
            }

            final dayIndex = index - headerCells - (firstWeekday - 1);
            if (dayIndex < 0 || dayIndex >= daysInMonth) {
              return Container(); // Empty cell
            }

            final date = DateTime(month.year, month.month, dayIndex + 1);
            // Remove margin for wide screens, let grid handle spacing
            return _buildDayBox(
              date,
              dynamicBoxSize: dynamicBoxSize,
              dynamicMargin: isWideScreen ? 0 : dynamicMargin,
            );
          },
        ),
      ],
    );
  }
  
  Future<void> _fetchSchedules() async {
    if (selectedUserId == null) {
      // If no user selected, fetch all workers' schedules for admin view
      await _fetchAllWorkersSchedules();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final yearValue =
        selectedYear != null ? int.parse(selectedYear!) : DateTime.now().year;
    try {
      final response = await http.get(
        Uri.parse(ApiConstants.workSchedules(userId: selectedUserId, year: yearValue)),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          schedules = Map.fromEntries(
            data.map((schedule) => MapEntry(
                  schedule['date'],
                  {
                    'time': '${schedule['startTime']}-${schedule['endTime']}',
                    'type': schedule['type'] ?? 'regular',
                  },
                )),
          );
        });
        _fetchRemainingVacationDays();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading schedules: $e')),
        );
      }
    }
  }

  Future<void> _fetchRemainingVacationDays() async {
    if (selectedUserId == null || selectedYear == null) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    try {
      final response = await http.get(
        Uri.parse(ApiConstants.remainingVacationDays(selectedUserId!, selectedYear!)),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          remainingVacationDays = data['remaining_vacation_days'];
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading remaining vacation days: $e')),
        );
      }
    }
  }

  Future<void> _saveSchedule(String dateString, String timeString) async {
    if (selectedUserId == null) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final times = timeString.split('-');
    try {
      final response = await http.put(
        Uri.parse(ApiConstants.workScheduleByDate(selectedUserId!, dateString)),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'startTime': times[0],
          'endTime': times[1],
        }),
      );

      if (response.statusCode == 200) {
        setState(() {
          schedules[dateString] = {'time': timeString};
        });
      } else {
        throw Exception('Failed to save schedule');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving schedule: $e')),
        );
      }
    }
  }

  Future<void> _setTimesForSelectedDates() async {
    if (selectedDates.isEmpty) return;
    
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    final TimeOfDay? startTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );

    if (startTime == null) return;

    final TimeOfDay? endTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 17, minute: 0),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );

    if (endTime == null) return;

    // Validate times
    final startMinutes = startTime.hour * 60 + startTime.minute;
    final endMinutes = endTime.hour * 60 + endTime.minute;

    if (endMinutes <= startMinutes) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(langProvider.getText('end_time_must_be_later')),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    // Format time string
    final timeString =
        '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}-'
        '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}';

    // Save schedules for all selected dates
    for (final dateString in selectedDates) {
      await _saveSchedule(dateString, timeString);
    }

    // Clear selection mode
    setState(() {
      selectedDates.clear();
      isSelectionMode = false;
    });
  }

  Future<void> _resetSelectedSchedules() async {
    if (selectedDates.isEmpty) return;
    
    Provider.of<LanguageProvider>(context, listen: false);

    // Show confirmation dialog
    final bool confirm = await showDialog(
          context: context,
          builder: (BuildContext context) {
            final langProvider = Provider.of<LanguageProvider>(context);
            return AlertDialog(
              title: Text(langProvider.getText('confirm_reset')),
              content: Text(
                  '${langProvider.getText('confirm_reset_message')} ${selectedDates.length} ${langProvider.getText('selected_dates')}?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(langProvider.getText('cancel')),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(langProvider.getText('reset'), style: const TextStyle(color: AppColors.danger)),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirm) return;

    // Delete schedules for all selected dates
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    for (final dateString in selectedDates) {
      try {
        final response = await http.delete(
          Uri.parse(ApiConstants.workScheduleByDate(selectedUserId!, dateString)),
          headers: {'Authorization': 'Bearer $token'},
        );

        if (response.statusCode == 200) {
          setState(() {
            schedules.remove(dateString);
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error resetting schedule: $e')),
          );
        }
      }
    }

    // Update remaining vacation days after resetting schedules
    await _fetchRemainingVacationDays();

    // Clear selection mode
    setState(() {
      selectedDates.clear();
      isSelectionMode = false;
    });
  }

  Future<void> _setVacationDays() async {
    if (selectedDates.isEmpty) return;
    
    Provider.of<LanguageProvider>(context, listen: false);

    // Show confirmation dialog
    final bool confirm = await showDialog(
          context: context,
          builder: (BuildContext context) {
            final langProvider = Provider.of<LanguageProvider>(context);
            return AlertDialog(
              title: Text(langProvider.getText('confirm_vacation_days')),
              content: Text(
                  '${langProvider.getText('confirm_vacation_message')} ${selectedDates.length} ${langProvider.getText('days_as_vacation')}?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(langProvider.getText('cancel')),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(
                    langProvider.getText('confirm'),
                    style: const TextStyle(color: AppColors.info),
                  ),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirm) return;

    // Save vacation days
    for (final dateString in selectedDates) {
      try {
        final response = await http.put(
          Uri.parse(ApiConstants.workScheduleByDate(selectedUserId!, dateString)),
          headers: {
            'Authorization': 'Bearer ${(await SharedPreferences.getInstance()).getString('token')}',
            'Content-Type': 'application/json',
          },
          body: json.encode({'startTime': '00:00', 'endTime': '00:00', 'type': 'vacation'}),
        );

        if (response.statusCode == 200) {
          setState(() {
            schedules[dateString] = {'time': '00:00-00:00', 'type': 'vacation'};
          });
          _fetchRemainingVacationDays(); // Update remaining vacation days
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error setting vacation: $e')),
          );
        }
      }
    }

    // Clear selection mode
    setState(() {
      selectedDates.clear();
      isSelectionMode = false;
    });
  }


  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);
    
    // Get screen width for responsive layout
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;
    
    try {
      if (!_isInitialized) {
        return Scaffold(
          appBar: AppHeader(
            companyName: langProvider.getText('loading'),
            userName: '',
            onLogout: _logout,
          ),
          body: Center(
            child: CircularProgressIndicator(color: colors['accent']),
          ),
        );
      }

      final now = DateTime.now();

      // Make sure we have valid selections with additional safety checks
      if (selectedYear == null ||
          !_years.contains(selectedYear) ||
          _years.isEmpty) {
        selectedYear = now.year.toString();
      }

      if (selectedMonth == null ||
          !_months.contains(selectedMonth) ||
          _months.isEmpty) {
        selectedMonth = _months.isNotEmpty ? _months[now.month - 1] : 'January';
      }

      // Convert month name to index (1-based) with safety check
      final monthIndex = _months.contains(selectedMonth!)
          ? _months.indexOf(selectedMonth!) + 1
          : now.month;

      // Create the current month DateTime object
      final currentMonth = DateTime(int.parse(selectedYear!), monthIndex, 1);

      return Scaffold(
        appBar: AppHeader(
          companyName: companyName,
          userName: userName,
          onLogout: _logout,
          actions: [
            if (_isLoadingHolidays)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: colors['textColor'],
                    strokeWidth: 2,
                  ),
                ),
              ),
          ],
        ),
        body: Container(
          color: colors['background'],
          child: Column(
            children: [
              // Filter controls section with responsive layout - with constrained width
              Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: colors['cardBackground'],
                  border: Border(bottom: BorderSide(color: colors['border']!)),
                ),
                child: Center(
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: isWideScreen ? 1000 : double.infinity, // Constrained width for better proportions
                    ),
                    child: isWideScreen 
                      // Wide screen layout with controls in a row
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // User selection - takes up 40% of the width
                            Expanded(
                              flex: 2,
                              child: _buildUserSelectionDropdown(colors, langProvider),
                            ),
                            const SizedBox(width: 16), // Reduced spacing
                            
                            // Year and month selection - takes up 40% of the width
                            Expanded(
                              flex: 2,
                              child: Row(
                                children: [
                                  Expanded(child: _buildYearDropdown(colors, langProvider)),
                                  const SizedBox(width: 12), // Reduced spacing
                                  Expanded(child: _buildMonthDropdown(colors, langProvider)),
                                ],
                              ),
                            ),
                            
                            const SizedBox(width: 16), // Reduced spacing
                            
                            // Legend - takes up 20% of the width
                            Expanded(
                              flex: 1,
                              child: _buildLegend(colors, langProvider),
                            ),
                          ],
                        )
                      // Mobile layout - stacked controls
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildUserSelectionDropdown(colors, langProvider),
                            
                            const SizedBox(height: 16),
                            
                            // Year and Month selection
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                Expanded(
                                  child: _buildYearDropdown(colors, langProvider),
                                ),
                                
                                const SizedBox(width: 8),
                                
                                Expanded(
                                  child: _buildMonthDropdown(colors, langProvider),
                                ),
                              ],
                            ),

                            // Legend section
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: _buildLegend(colors, langProvider),
                            ),
                          ],
                        ),
                  ),
                ),
              ),
              
              // Calendar section with more contained layout
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16.0),
                    child: Container(
                      // More constrained width to keep calendar from stretching too wide
                      constraints: BoxConstraints(
                        maxWidth: isWideScreen ? 880 : double.infinity,
                      ),
                      child: Column(
                        children: [
                          // Single month calendar with better proportions
                          _buildCalendarGrid(currentMonth),
                          
                          // If user is selected, show vacation days info at the bottom - more compact on mobile
                          if (selectedUserId != null)
                            Padding(
                              padding: EdgeInsets.only(
                                top: isWideScreen ? 24 : 16, 
                                bottom: isWideScreen ? 8 : 4
                              ),
                              child: Container(
                                width: isWideScreen ? 400 : double.infinity,
                                padding: EdgeInsets.symmetric(
                                  vertical: isWideScreen ? 16 : 10, 
                                  horizontal: isWideScreen ? 20 : 12
                                ),
                                decoration: BoxDecoration(
                                  color: colors['cardBackground'],
                                  borderRadius: BorderRadius.circular(isWideScreen ? 12 : 8),
                                  border: Border.all(
                                    color: Color.alphaBlend(colors['accent']!.withAlpha(127), colors['background']!),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.beach_access,
                                      color: colors['workVacation'],
                                      size: isWideScreen ? 24 : 20,
                                    ),
                                    SizedBox(width: isWideScreen ? 12 : 8),
                                    Text(
                                      '${langProvider.getText('remaining_vacation_days')}: $remainingVacationDays',
                                      style: TextStyle(
                                        fontSize: isWideScreen ? 18 : 14,
                                        fontWeight: FontWeight.w600,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              
              // Action buttons for selection mode - improved sizing
              if (isSelectionMode && selectedUserId != null)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(
                    color: colors['cardBackground'],
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${selectedDates.length} ${langProvider.getText('dates_selected')}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors['textColor'],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Better button layout for wide screens
                      isWideScreen
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Set times button
                                Expanded(
                                  child: SizedBox(
                                    height: 48,
                                    child: ElevatedButton.icon(
                                      icon: Icon(Icons.access_time, color: colors['onAccent']),
                                      label: Text(langProvider.getText('set_times'), style: TextStyle(color: colors['onAccent'])),
                                      onPressed: _setTimesForSelectedDates,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: colors['accent'],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                
                                // Vacation button
                                Expanded(
                                  child: SizedBox(
                                    height: 48,
                                    child: ElevatedButton.icon(
                                      icon: Icon(Icons.beach_access, color: colors['textColor']),
                                      label: Text(langProvider.getText('vacation'), style: TextStyle(color: colors['textColor'])),
                                      onPressed: _setVacationDays,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Color.alphaBlend(colors['workVacation']!.withAlpha(204), colors['background']!),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                
                                // Reset button
                                SizedBox(
                                  height: 48,
                                  width: 120,
                                  child: ElevatedButton(
                                    onPressed: _resetSelectedSchedules,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.danger,
                                    ),
                                    child: Text(langProvider.getText('reset'), style: TextStyle(color: colors['textColor'])),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                
                                // Close selection mode button
                                IconButton(
                                  iconSize: 24,
                                  icon: Icon(Icons.close, color: colors['textColor']),
                                  onPressed: () {
                                    setState(() {
                                      selectedDates.clear();
                                      isSelectionMode = false;
                                    });
                                  },
                                  style: IconButton.styleFrom(
                                    backgroundColor: colors['cardBackground'],
                                    padding: const EdgeInsets.all(12),
                                  ),
                                ),
                              ],
                            ),
                          )
                        // Keep mobile layout as is
                        : Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      icon: Icon(Icons.access_time, color: colors['onAccent']),
                                      label: Text(langProvider.getText('set_times'), style: TextStyle(color: colors['onAccent'])),
                                      onPressed: _setTimesForSelectedDates,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: colors['accent'],
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      icon: Icon(Icons.beach_access, color: colors['textColor']),
                                      label: Text(langProvider.getText('vacation'), style: TextStyle(color: colors['textColor'])),
                                      onPressed: _setVacationDays,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Color.alphaBlend(colors['workVacation']!.withAlpha(204), colors['background']!),
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: _resetSelectedSchedules,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.danger,
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                      ),
                                      child: Text(langProvider.getText('reset'), style: TextStyle(color: colors['textColor'])),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: Icon(Icons.close, color: colors['textColor']),
                                    onPressed: () {
                                      setState(() {
                                        selectedDates.clear();
                                        isSelectionMode = false;
                                      });
                                    },
                                    style: IconButton.styleFrom(
                                      backgroundColor: colors['cardBackground'],
                                      padding: const EdgeInsets.all(12),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      // Error handling code remains unchanged
      return Scaffold(
        appBar: AppHeader(
          companyName: langProvider.getText('error'),
          userName: '',
          onLogout: _logout,
        ),
        body: Container(
          color: colors['background'],
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 80, color: AppColors.danger),
                  const SizedBox(height: 16),
                  Text(
                    '${langProvider.getText('an_error_occurred')}: $e',
                    style: TextStyle(fontSize: 16, color: colors['textColor']),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors['accent'],
                      foregroundColor: colors['onAccent'],
                    ),
                    child: Text(langProvider.getText('go_back'), style: TextStyle(color: colors['onAccent'])),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
  }

  // Extract user selection dropdown into a separate method
  Widget _buildUserSelectionDropdown(Map<String, Color> colors, LanguageProvider langProvider) {
    String? displayUserId = filteredUsers.any((user) => user['id'].toString() == selectedUserId)
        ? selectedUserId
        : null;
    String displayText;
    if (displayUserId == null) {
      displayText = langProvider.getText('all_workers_admin_view');
    } else {
      final user = users.firstWhere((u) => u['id'].toString() == displayUserId, orElse: () => {});
      displayText = user.isNotEmpty
          ? '${user['first_name']} ${user['last_name']}'
          : langProvider.getText('all_workers_admin_view');
    }

    return GestureDetector(
      onTap: () async {
        await showDialog(
          context: context,
          barrierDismissible: true,
          builder: (context) {
            List<Map<String, dynamic>> localFiltered = users;
            final ScrollController scrollController = ScrollController();
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 400,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: StatefulBuilder(
                    builder: (context, setStateDialog) {
                      void filter(String query) {
                        setStateDialog(() {
                          if (query.isEmpty) {
                            localFiltered = users;
                          } else {
                            final lower = query.toLowerCase();
                            localFiltered = users.where((user) {
                              final first = (user['first_name'] ?? '').toString().toLowerCase();
                              final last = (user['last_name'] ?? '').toString().toLowerCase();
                              return first.contains(lower) || last.contains(lower);
                            }).toList();
                          }
                        });
                      }

                      return AlertDialog(
                        backgroundColor: colors['cardBackground'],
                        contentPadding: const EdgeInsets.all(8),
                        title: Text(langProvider.getText('select_worker'), style: TextStyle(color: colors['textColor'])),
                        content: SizedBox(
                          width: 350,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextField(
                                autofocus: true,
                                decoration: InputDecoration(
                                  hintText: langProvider.getText('search_workers'),
                                  prefixIcon: Icon(Icons.search, color: colors['textColor']),
                                  filled: true,
                                  fillColor: colors['background'],
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                                  hintStyle: TextStyle(color: Color.alphaBlend(colors['textColor']!.withAlpha(127), colors['background']!)),
                                ),
                                style: TextStyle(color: colors['textColor']),
                                onChanged: filter,
                              ),
                              const SizedBox(height: 8),
                              Flexible(
                                child: Scrollbar(
                                  thumbVisibility: true,
                                  controller: scrollController,
                                  child: ListView(
                                    controller: scrollController,
                                    shrinkWrap: true,
                                    children: [
                                      ListTile(
                                        title: Text(
                                          langProvider.getText('all_workers_admin_view'),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: colors['textColor'],
                                          ),
                                        ),
                                        onTap: () {
                                          Navigator.of(context).pop();
                                          setState(() {
                                            selectedUserId = null;
                                            selectedDates.clear();
                                            isSelectionMode = false;
                                            _fetchSchedules();
                                          });
                                        },
                                        selected: selectedUserId == null,
                                      ),
                                      const Divider(),
                                      ...localFiltered
                                          .where((user) => user['role'] != 'admin')
                                          .map((user) => ListTile(
                                                title: Text(
                                                  '${user['first_name']} ${user['last_name']}',
                                                  style: TextStyle(color: colors['textColor']),
                                                ),
                                                onTap: () {
                                                  Navigator.of(context).pop();
                                                  setState(() {
                                                    selectedUserId = user['id'].toString();
                                                    selectedDates.clear();
                                                    isSelectionMode = false;
                                                    _fetchSchedules();
                                                  });
                                                },
                                                selected: selectedUserId == user['id'].toString(),
                                              )),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(langProvider.getText('close'), style: TextStyle(color: colors['accent'])),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: colors['background'],
          border: Border.all(color: colors['border']!),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                displayText,
                style: TextStyle(color: colors['textColor']),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.arrow_drop_down, color: colors['textColor']),
          ],
        ),
      ),
    );
  }

  // Extract year dropdown into a separate method
  Widget _buildYearDropdown(Map<String, Color> colors, LanguageProvider langProvider) {
    return Theme(
      data: Theme.of(context).copyWith(
        canvasColor: colors['cardBackground'],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: colors['background'],
          border: Border.all(color: colors['border']!),
          borderRadius: BorderRadius.circular(10),
        ),
        child: DropdownButton<String>(
        value: selectedYear,
        hint: Text(langProvider.getText('select_year'), style: TextStyle(color: colors['textColor'])),
        isExpanded: true,
        style: TextStyle(color: colors['textColor']),
        items: _years.isNotEmpty
            ? _years.map((year) {
                return DropdownMenuItem<String>(
                  value: year,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(year, style: TextStyle(color: colors['textColor'])),
                      if (_yearIdMap.containsKey(year))
                        Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: Icon(
                            Icons.check_circle,
                            color: colors['accent'],
                            size: 14,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList()
            : [
                DropdownMenuItem<String>(
                  value: DateTime.now().year.toString(),
                  child: Text('Current Year', style: TextStyle(color: colors['textColor'])),
                )
              ],
        onChanged: (String? newValue) {
          if (newValue != null && newValue != selectedYear) {
            setState(() {
              selectedYear = newValue;
              schedules.clear();
              allWorkersSchedules.clear();
            });
            _fetchHolidays();
            if (selectedUserId != null) {
              _fetchRemainingVacationDays();
              _fetchSchedules();
            } else {
              _fetchAllWorkersSchedules();
            }
          }
        },
        icon: Icon(Icons.arrow_drop_down, color: colors['textColor']),
        underline: const SizedBox.shrink(),
      )),
    );
  }

  // Extract month dropdown into a separate method
  Widget _buildMonthDropdown(Map<String, Color> colors, LanguageProvider langProvider) {
    return Theme(
      data: Theme.of(context).copyWith(
        canvasColor: colors['cardBackground'],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: colors['background'],
          border: Border.all(color: colors['border']!),
          borderRadius: BorderRadius.circular(10),
        ),
        child: DropdownButton<String>(
        value: selectedMonth,
        hint: Text(langProvider.getText('select_month'), style: TextStyle(color: colors['textColor'])),
        isExpanded: true,
        style: TextStyle(color: colors['textColor']),
        items: _months.map((month) {
          return DropdownMenuItem<String>(
            value: month,
            child: Text(month, style: TextStyle(color: colors['textColor'])),
          );
        }).toList(),
        onChanged: (String? newValue) {
          if (newValue != null) {
            setState(() {
              selectedMonth = newValue;
            });
          }
        },
        icon: Icon(Icons.arrow_drop_down, color: colors['textColor']),
        underline: const SizedBox.shrink(),
      )),
    );
  }

  // Extract legend into a separate method with improved layout
  Widget _buildLegend(Map<String, Color> colors, LanguageProvider langProvider) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;
    
    return isWideScreen
      // Horizontal layout for wide screens
      ? Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _buildLegendItem(colors, colors['workOB2']!, 'OB2'),
            const SizedBox(width: 12),
            _buildLegendItem(colors, colors['workOB3']!, 'OB3'),
            const SizedBox(width: 12),
            _buildLegendItem(colors, colors['workVacation']!, langProvider.getText('vacation')),
          ],
        )
      // Row layout for mobile screens
      : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${langProvider.getText('holiday_types')}: ',
                style: TextStyle(fontSize: 12, color: colors['textColor'])),
            _buildLegendItem(colors, colors['workOB2']!, 'OB2'),
            const SizedBox(width: 12),
            _buildLegendItem(colors, colors['workOB3']!, 'OB3'),
            const SizedBox(width: 12),
            _buildLegendItem(colors, colors['workVacation']!, langProvider.getText('vacation')),
          ],
        );
  }

  // Helper method for building individual legend items
  Widget _buildLegendItem(Map<String, Color> colors, Color itemColor, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: itemColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 12, color: colors['textColor'])),
      ],
    );
  }

}

