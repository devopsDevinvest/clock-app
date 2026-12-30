import '../widgets/content_width.dart';
import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart'; // Add this import
import 'package:shared_preferences/shared_preferences.dart';
import '../services/year_service.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../language/language_provider.dart'; // Import LanguageProvider
import '../widgets/app_header.dart';
import '../everyone/login_page.dart'; // Import the login page
import '../api_constants.dart';

class WorkerSchedulePage extends StatefulWidget {
  const WorkerSchedulePage({super.key});

  @override
  State<WorkerSchedulePage> createState() => _WorkerSchedulePageState();
}

class _WorkerSchedulePageState extends State<WorkerSchedulePage> {
  final YearService _yearService = YearService();
  String? selectedYear;
  String? selectedMonth;
  String? selectedUserId; // Keep this as String
  String? currentUserId; // Add this to track the logged-in user
  Map<String, Map<String, String>> schedules = {};
  List<Map<String, dynamic>> users = [];
  bool isLoading = true;

  // Add a map to store year objects with their IDs
  Map<String, int> _yearIdMap = {};

  // Add a map to store holidays by date with their type
  Map<String, String> _holidays = {};

  // Add properties for header
  String companyName = '';
  String userName = '';

  // Add state for selected dates and submission status
  Set<String> selectedDates = {};
  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();
    // Initialize date formatting with locales
    initializeDateFormatting();
    
    _initializeYearAndMonth();
    _loadUserIdAndFetchData();
    // Add this line to fetch years to get holiday data
    _fetchYears();
  }

  Future<void> _fetchYears() async {
    try {
      final years = await _yearService.getYears();

      // Convert to a list of year strings and a map of year to ID
      final Map<String, int> yearIdMap = {};

      for (var year in years) {
        final yearStr = year['year'].toString();
        yearIdMap[yearStr] = year['id'];
      }

      if (mounted) {
        setState(() {
          _yearIdMap = yearIdMap;
        });

        // Fetch holidays after updating the years
        _fetchHolidays();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _holidays.clear(); // Clear holidays on error
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading years: $e')),
        );
      }
    }
  }

  Future<void> _fetchHolidays() async {
    if (selectedYear == null || !_yearIdMap.containsKey(selectedYear)) {
      setState(() {
        _holidays.clear();
      });
      return;
    }

    setState(() {
    });

    final yearId = _yearIdMap[selectedYear];

    try {
      // Fetch year details which includes the holidays for this specific year
      final yearDetails = await _yearService.getYearDetails(yearId!);
      final List<dynamic> holidaysData = yearDetails['holidays'] ?? [];

      if (mounted) {
        setState(() {
          // Transform holidays data to a map with date as key and holiday type as value
          // The holiday type is determined by the company's holiday types configuration
          _holidays = _yearService.transformHolidaysToMap(holidaysData);
        });

      }
    } catch (e) {
      if (mounted) {
        setState(() {
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading holidays: $e')),
        );
      }
    }
  }

  Future<void> _loadUserIdAndFetchData() async {
    final prefs = await SharedPreferences.getInstance();
    // Convert the int to string when retrieving userId
    final userId = prefs.getInt('userId')?.toString();
    await _fetchUsers(); // Fetch all users first
    setState(() {
      selectedUserId = userId; // Set current user as default
      currentUserId = userId;  // Store current user id
      isLoading = false;
    });
    _fetchSchedules(); // Fetch schedules for selected user
    // Load company and user info after currentUserId is set
    _loadCompanyNameAndUserInfo();
  }

  Future<void> _fetchUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null) {
        throw Exception('No authentication token found');
      }

      final response = await http.get(
        Uri.parse(ApiConstants.users), // Use the users endpoint
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          // Only include users with role 'worker' in the dropdown
          users = data
              .where((user) => user['role'] == 'worker')
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          isLoading = false;
        });
      } else {
        throw Exception('Failed to load workers: ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading workers: $e')),
        );
      }
    }
  }

  Future<void> _fetchSchedules() async {
    if (selectedUserId == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      setState(() {
        schedules.clear();
        isLoading = true;
      });

      final response = await http.get(
        Uri.parse(ApiConstants.workSchedules(userId: selectedUserId)),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> scheduleData = json.decode(response.body);
        
        // Create a map from the work_schedules endpoint
        Map<String, Map<String, String>> newSchedules = {};
        
        for (var schedule in scheduleData) {
          final date = schedule['date'];
          newSchedules[date] = {
            'time': '${schedule['startTime']}-${schedule['endTime']}',
            'type': schedule['type'] ?? 'regular',
          };
        }
        
        setState(() {
          schedules = newSchedules;
          isLoading = false;
        });
      } else {
        throw Exception('Failed to load schedules: ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading schedules: $e')),
        );
      }
    }
  }

  void _initializeYearAndMonth() {
    final now = DateTime.now();
    selectedYear = now.year.toString();
    selectedMonth = DateFormat('MMMM').format(now);
  }

  List<String> _getYears() {
    final currentYear = DateTime.now().year;
    return [
      (currentYear - 1).toString(), // Previous year
      currentYear.toString(), // Current year
    ];
  }

  List<String> _getMonths() {
    return [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December'
    ];
  }

  Widget _buildDayBox(DateTime date) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    
    final isToday = DateTime.now().day == date.day &&
        DateTime.now().month == date.month &&
        DateTime.now().year == date.year;
    final String dateString = DateFormat('yyyy-MM-dd').format(date);
    final bool isVacation = schedules[dateString]?['type'] == 'vacation';
    final bool isParentalLeave = schedules[dateString]?['type'] == 'parental';
    
    final bool isSelected = selectedDates.contains(dateString);
    final bool isEditable = selectedUserId == currentUserId;

    // Check if this date is a holiday
    final String holidayType = _holidays[dateString] ?? '';

    // Determine day background color
    Color? dayColor;
    if (isSelected) {
      dayColor = colors['accent']!.withValues(alpha: 0.3);
    } else if (isParentalLeave) {
      dayColor = AppColors.leave.withValues(alpha: 0.12);
    } else if (isVacation) {
      dayColor = colors['workVacation']!.withValues(alpha: 0.12);
    } else if (holidayType == 'OB2') {
      dayColor = colors['workOB2']!.withValues(alpha: 0.12);
    } else if (holidayType == 'OB3') {
      dayColor = colors['workOB3']!.withValues(alpha: 0.12);
    } else if (isToday) {
      dayColor = colors['accent']!.withValues(alpha: 0.1);
    } else {
      dayColor = colors['cardBackground'];
    }

    return GestureDetector(
      onTap: isEditable
          ? () {
              // Toggle selection status for this date when tapped
              setState(() {
                if (isSelected) {
                  selectedDates.remove(dateString);
                } else {
                  selectedDates.add(dateString);
                }
              });
            }
          : null, // Disable tap if not editable
      child: Opacity(
        opacity: isEditable ? 1.0 : 0.7, // Slightly fade if not editable
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: dayColor,
            border: Border.all(
              color: isSelected 
                  ? colors['accent']! 
                  : (isToday 
                      ? colors['accent']!
                      : colors['border']!),
              width: isSelected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      date.day.toString(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isToday || isSelected ? FontWeight.w600 : FontWeight.normal,
                        color: isToday || isSelected ? colors['accent'] : colors['textColor'],
                      ),
                    ),
                    if (schedules[dateString] != null) ...[
                      const SizedBox(height: 2),
                      if (isVacation) ...[
                        Text(
                          langProvider.getText('vacation'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colors['workVacation'],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ] else if (isParentalLeave) ...[
                        Text(
                          langProvider.getText('parental'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.leave,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ] else ...[
                        Text(
                          schedules[dateString]!['time']!.split('-')[0],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors['textColor'],
                          ),
                          textAlign: TextAlign.center,
                        ),
                        Text(
                          schedules[dateString]!['time']!.split('-')[1],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors['textColor'],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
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
              // Show selection indicator
              if (isSelected)
                Positioned(
                  top: 2,
                  left: 2,
                  child: Icon(
                    Icons.check_circle,
                    size: 12,
                    color: colors['accent'],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarGrid(DateTime month) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    
    // Get the current locale for date formatting
    final String locale = langProvider.currentLanguage == 'sv' ? 'sv_SE' : 'en_US';

    // Translated weekday abbreviations
    final List<String> weekdayNames = langProvider.currentLanguage == 'sv' 
        ? ['Mån', 'Tis', 'Ons', 'Tor', 'Fre', 'Lör', 'Sön'] // Swedish
        : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']; // English

    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final firstDay = DateTime(month.year, month.month, 1);
    final firstWeekday = firstDay.weekday;

    final isWide = MediaQuery.of(context).size.width > 700;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            DateFormat('MMMM yyyy', locale).format(month),
            style: TextStyle(
              fontSize: 18, 
              fontWeight: FontWeight.w600,
              color: colors['textColor'], // Add explicit text color
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              for (final weekday in weekdayNames)
                Expanded(
                  child: Text(
                    weekday,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: colors['muted'], fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
            ],
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: isWide ? 1.4 : 0.7, // Taller boxes on narrow screens
            mainAxisSpacing: 4, // Add vertical spacing
            crossAxisSpacing: 4, // Add horizontal spacing
          ),
          itemCount: daysInMonth + (firstWeekday - 1),
          itemBuilder: (context, index) {
            final dayIndex = index - (firstWeekday - 1);
            if (dayIndex < 0 || dayIndex >= daysInMonth) {
              return Container(); // Empty cell
            }

            final date = DateTime(month.year, month.month, dayIndex + 1);
            return _buildDayBox(date);
          },
        ),
      ],
    );
  }

  // Add this method to load company name and user name
  Future<void> _loadCompanyNameAndUserInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final companyId = prefs.getString('companyId');
      final token = prefs.getString('token');

      // Add null check for currentUserId
      if (companyId != null && token != null && currentUserId != null) {
        // Fetch company name
        final companyResponse = await http.get(
          Uri.parse(ApiConstants.companyById(companyId)),
          headers: {
            'Authorization': 'Bearer $token'
          },
        );

        // Fetch user info
        final userResponse = await http.get(
          Uri.parse(ApiConstants.userMe),
          headers: {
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

  // Add this method to handle logout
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

  // Update function to submit parental leave
  Future<void> _submitParentalLeave() async {
  if (selectedDates.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(
        Provider.of<LanguageProvider>(context, listen: false)
            .getText('select_dates_first')
      )),
    );
    return;
  }

  setState(() {
    isSubmitting = true;
  });

  try {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final userId = prefs.getInt('userId')?.toString();
    
    if (token == null) {
      throw Exception('No authentication token found');
    }
    
    int successCount = 0;
    int failCount = 0;
    List<String> processedDates = [];

    // Process each selected date
    for (String dateString in selectedDates) {
      try {
        // Create work schedule entry with type "parental" instead of work time entry
        final scheduleResponse = await http.put(
          Uri.parse(ApiConstants.workScheduleByDate(userId!, dateString)),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: json.encode({
            'startTime': '08:00',
            'endTime': '17:00',
            'type': 'parental'
          }),
        );

        if (scheduleResponse.statusCode == 200) {
          successCount++;
          processedDates.add(dateString);
          
          // Update local schedule to show the day as parental leave
          setState(() {
            if (schedules.containsKey(dateString)) {
              schedules[dateString]!['type'] = 'parental';
            } else {
              schedules[dateString] = {
                'time': '08:00-17:00',
                'type': 'parental',
              };
            }
          });
        } else {
          failCount++;
        }
      } catch (e) {
        failCount++;
      }
    }

    // Show appropriate message based on results
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    if (successCount > 0 && failCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            successCount == 1
              ? langProvider.getText('parental_leave_success_single')
              : '${langProvider.getText('parental_leave_success')} ($successCount ${langProvider.getText('days')})'
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (successCount > 0 && failCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${langProvider.getText('parental_leave_partial')} ($successCount ${langProvider.getText('of')} ${selectedDates.length} ${langProvider.getText('days')})'
          ),
          backgroundColor: AppColors.warning,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(langProvider.getText('parental_leave_failed')),
          backgroundColor: AppColors.danger,
        ),
      );
    }

    // Clear only successfully processed dates
    setState(() {
      selectedDates.removeAll(processedDates);
    });

    // Refresh schedules to ensure data is current
    await _fetchSchedules();
    
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Error: $e'),
        backgroundColor: AppColors.danger,
      ),
    );
  } finally {
    setState(() {
      isSubmitting = false;
    });
  }
}

// Add function to reset selected dates with confirmation dialog
Future<void> _resetSelectedSchedules() async {
  if (selectedDates.isEmpty) return;
  
  Provider.of<LanguageProvider>(context, listen: false);
  Provider.of<ThemeProvider>(context, listen: false);

  // Show confirmation dialog
  final bool confirm = await showDialog(
        context: context,
        builder: (BuildContext context) {
          final langProvider = Provider.of<LanguageProvider>(context);
          final themeProvider = Provider.of<ThemeProvider>(context);
          final colors = themeProvider.colors;
          return AlertDialog(
            backgroundColor: colors['cardBackground'],
            title: Text(
              langProvider.getText('confirm_reset'),
              style: TextStyle(color: colors['textColor']),
            ),
            content: Text(
              '${langProvider.getText('confirm_reset_message')} ${selectedDates.length} ${langProvider.getText('selected_dates')}?',
              style: TextStyle(color: colors['textColor']),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(
                  foregroundColor: colors['accent'],
                ),
                child: Text(
                  langProvider.getText('cancel'),
                  style: TextStyle(color: colors['accent']),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                child: Text(
                  langProvider.getText('reset'),
                  style: const TextStyle(color: AppColors.danger),
                ),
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
        Uri.parse(ApiConstants.workScheduleByDate(currentUserId!, dateString)),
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

  // Clear selection
  setState(() {
    selectedDates.clear();
  });
  
  // Refresh schedules to ensure data is current
  await _fetchSchedules();
}

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final currentMonth = DateTime(
      selectedYear != null ? int.parse(selectedYear!) : now.year,
      selectedMonth != null
          ? _getMonths().indexOf(selectedMonth!) + 1
          : now.month,
    );
    
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context); // Add language provider
    final colors = themeProvider.colors;

    final bool isEditable = selectedUserId == currentUserId;

    return Scaffold(
      appBar: AppHeader(
        companyName: companyName,
        userName: userName,
        onLogout: _logout,
        // Remove the custom actions section
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator(color: colors['accent']))
          : RefreshIndicator(
            onRefresh: () async {
              await _fetchSchedules();
              await _fetchHolidays();
            },
            child: Container(
              color: colors['background'],
              child: Stack(
                children: [
                  ContentWidth(
                    maxWidth: 880,
                    child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            // Translate user selection dropdown
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: colors['cardBackground'],
                                border: Border.all(color: colors['border']!),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: DropdownButton<String>(
                              underline: const SizedBox.shrink(),
                              value: selectedUserId,
                              isExpanded: true,
                              hint: Text(langProvider.getText('select_worker'), 
                                        style: TextStyle(color: colors['textColor'])),
                              dropdownColor: colors['cardBackground'],
                              items: users.map((user) {
                                return DropdownMenuItem<String>(
                                  value: user['id'].toString(),
                                  child: Text(
                                    '${user['first_name']} ${user['last_name']}',
                                    style: TextStyle(color: colors['textColor']),
                                  ),
                                );
                              }).toList(),
                              onChanged: (String? newValue) async {
                                // Make async
                                setState(() {
                                  selectedUserId = newValue;
                                  schedules.clear(); // Clear schedules immediately
                                  selectedDates.clear(); // Clear selected dates when changing user
                                });
                                await _fetchSchedules(); // Wait for new schedules
                              },
                            )),
                            const SizedBox(height: 16),
                            // Year and Month selection row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                Expanded(child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: colors['cardBackground'],
                                border: Border.all(color: colors['border']!),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: DropdownButton<String>(
                              underline: const SizedBox.shrink(),
                              isExpanded: true,
                                  value: selectedYear,
                                  hint: Text(langProvider.getText('select_year'), 
                                            style: TextStyle(color: colors['textColor'])),
                                  dropdownColor: colors['cardBackground'],
                                  items: _getYears().map((String year) {
                                    return DropdownMenuItem<String>(
                                      value: year,
                                      child: Text(year, style: TextStyle(color: colors['textColor'])),
                                    );
                                  }).toList(),
                                  onChanged: (String? newValue) {
                                    setState(() {
                                      selectedYear = newValue;
                                    });
                                    _fetchHolidays();
                                  },
                                ))),
                                const SizedBox(width: 12),
                                Expanded(child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: colors['cardBackground'],
                                border: Border.all(color: colors['border']!),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: DropdownButton<String>(
                              underline: const SizedBox.shrink(),
                              isExpanded: true,
                                  value: selectedMonth,
                                  hint: Text(langProvider.getText('select_month'), 
                                            style: TextStyle(color: colors['textColor'])),
                                  dropdownColor: colors['cardBackground'],
                                  items: _getMonths().map((String month) {
                                    // Get the translated month name
                                    String translatedMonth = langProvider.getText(month.toLowerCase());
                                    
                                    // Ensure lowercase for Swedish language
                                    if (langProvider.currentLanguage == 'sv') {
                                      translatedMonth = translatedMonth.toLowerCase();
                                    }
                                    
                                    return DropdownMenuItem<String>(
                                      value: month,
                                      child: Text(
                                        translatedMonth,
                                        style: TextStyle(color: colors['textColor']),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (String? newValue) {
                                    setState(() {
                                      selectedMonth = newValue;
                                    });
                                  },
                                ))),
                              ],
                            ),

                            // Add translated holiday legend
                            Padding(
                              padding: const EdgeInsets.only(top: 16.0, bottom: 16.0),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  _buildLegendItem(
                                    AppColors.leave, 
                                    langProvider.getText('parental')
                                  ),
                                  _buildLegendItem(
                                    colors['workVacation']!, 
                                    langProvider.getText('vacation')
                                  ),
                                  _buildLegendItem(
                                    colors['workOB2']!, 
                                    'OB2'
                                  ),
                                  _buildLegendItem(
                                    colors['workOB3']!, 
                                    'OB3'
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                          child: _buildCalendarGrid(currentMonth),
                        ),
                      ),
                    ],
                  )),
                  
                  // Action buttons at bottom when dates are selected - styled exactly like admin_scheme_page
                  if (selectedDates.isNotEmpty)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        ignoring: !isEditable, // Prevent interaction if not editable
                        child: Opacity(
                          opacity: isEditable ? 1.0 : 0.5, // Visually indicate disabled
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                            decoration: BoxDecoration(
                              color: colors['cardBackground'],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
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
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        icon: const Icon(Icons.family_restroom),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.leave,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                        ),
                                        onPressed: isEditable && !isSubmitting ? _submitParentalLeave : null,
                                        label: isSubmitting 
                                          ? SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Text(
                                              langProvider.getText('parental_leave')
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: Icon(Icons.close, color: colors['textColor']),
                                      onPressed: isEditable
                                          ? () {
                                              setState(() {
                                                selectedDates.clear();
                                              });
                                            }
                                          : null,
                                      style: IconButton.styleFrom(
                                        backgroundColor: colors['cardBackground'],
                                        padding: const EdgeInsets.all(12),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ElevatedButton(
                                  onPressed: isEditable ? _resetSelectedSchedules : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.danger,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    minimumSize: const Size(double.infinity, 0),
                                  ),
                                  child: Text(langProvider.getText('reset')),
                                ),
                                if (!isEditable)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8.0),
                                    child: Text(
                                      langProvider.getText('view_only_warning'),
                                      style: TextStyle(color: AppColors.danger, fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  // Add this helper method to build consistent legend items
  Widget _buildLegendItem(Color color, String label) {
    final colors = Provider.of<ThemeProvider>(context).colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: colors['textColor']),
        ),
      ],
    );
  }
}
