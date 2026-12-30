import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';  // Add this import for locale support
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../language/language_provider.dart';
import '../widgets/app_header.dart';
import '../everyone/login_page.dart';
import '../api_constants.dart';

class WorkTimesPage extends StatefulWidget {
  final List<Map<String, String>> workTimes;

  const WorkTimesPage({super.key, required this.workTimes});

  @override
  WorkTimesPageState createState() => WorkTimesPageState();
}

class WorkTimesPageState extends State<WorkTimesPage> {
  final Logger _logger = Logger('WorkTimesPageState');
  List<Map<String, String>> workTimes = [];
  String? selectedYear;
  String? selectedMonth;
  int vacationDays = 0;
  List<String> availableYears = [];
  Map<String, dynamic> monthlySummary = {
    'total_time': 0.0,
    'ob1_time': 0.0,
    'ob2_time': 0.0,
    'ob3_time': 0.0,
  };
  String _selectedView = 'Summary';
  String companyName = '';
  String? userId;

  final List<String> _allMonths = [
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

  @override
  void initState() {
    super.initState();
    // Initialize date formatting with locales
    initializeDateFormatting();
    workTimes = widget.workTimes;
    final now = DateTime.now();
    selectedYear = now.year.toString();
    _fetchUserIdAndInit();
  }

  Future<void> _fetchUserIdAndInit() async {
    final prefs = await SharedPreferences.getInstance();
    userId = prefs.getInt('userId')?.toString();
    _fetchCompanyInfo();
    await _fetchAvailableYears();
    await _fetchWorkTimes();
    setState(() {
      selectedMonth = _allMonths[DateTime.now().month - 1];
    });
    _fetchVacationDays();
    _fetchMonthlySummary();
  }

  Future<void> _fetchAvailableYears() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      final response = await http.get(
        Uri.parse(ApiConstants.years),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          availableYears = data.map((year) => year['year'].toString()).toList();
          availableYears.sort((a, b) => a.compareTo(b));

          if (!availableYears.contains(selectedYear)) {
            selectedYear =
                availableYears.isNotEmpty ? availableYears.first : null;
          }
        });
        _logger.info('Fetched ${availableYears.length} years from API');
      } else {
        throw Exception('Failed to fetch available years: ${response.statusCode}');
      }
    } catch (e) {
      _logger.severe('Error fetching available years: $e');
      // Fall back to current year if API call fails
      setState(() {
        availableYears = [DateTime.now().year.toString()];
      });
    }
  }

  Future<void> _fetchWorkTimes() async {
    if (userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final response = await http.get(
        Uri.parse(ApiConstants.workTimes(userId: userId!, year: selectedYear, month: selectedMonth)),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          workTimes =
              data.map((item) => Map<String, String>.from(item)).toList();
        });
        _logger.info('Fetched work times: $workTimes');
      } else {
        throw Exception('Failed to load work times');
      }
    } catch (e) {
      _logger.severe('Error fetching work times: $e');
    }
  }

  Future<void> _fetchVacationDays() async {
    if (selectedYear == null || selectedMonth == null || userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final url = Uri.parse(
          ApiConstants.monthlyVacationDays(userId!, selectedYear!, selectedMonth!));

      _logger.info('Fetching vacation days from: $url');

      final response = await http.get(
        url,
        headers: {'Authorization': 'Bearer $token'},
      );

      _logger.info('Vacation days response status: ${response.statusCode}');
      _logger.info('Vacation days response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          vacationDays = data['vacation_days'] ?? 0;
          _logger.info('Updated vacation days to: $vacationDays');
        });
      } else {
        throw Exception(
            'Failed to fetch vacation days: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      _logger.severe('Error fetching vacation days: $e');
      setState(() {
        vacationDays = 0;
      });
    }
  }

  Future<void> _editWorkTime(
      String workTimeId, String newClockInTime, String newClockOutTime) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final updatedWorkTime = {
      'clockIn': newClockInTime,
      'clockOut': newClockOutTime,
    };
    try {
      final response = await http.put(
        Uri.parse(ApiConstants.workTimeById(workTimeId)),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode(updatedWorkTime),
      );
      if (response.statusCode == 200) {
        setState(() {
          final index =
              workTimes.indexWhere((workTime) => workTime['id'] == workTimeId);
          if (index != -1) {
            final originalDate = DateFormat('yyyy-MM-dd').format(
                DateFormat('yyyy-MM-dd HH:mm')
                    .parse(workTimes[index]['clockIn']!));
            workTimes[index]['clockIn'] =
                '$originalDate ${newClockInTime.split(' ')[1]}';
            workTimes[index]['clockOut'] =
                '$originalDate ${newClockOutTime.split(' ')[1]}';
          }
        });
        _logger.info('Updated work time with id: $workTimeId');
      } else {
        throw Exception('Failed to update work time');
      }
    } catch (e) {
      _logger.severe('Error updating work time: $e');
    }
  }

  Future<void> _deleteWorkTime(String workTimeId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    try {
      final response = await http.delete(
        Uri.parse(ApiConstants.workTimeById(workTimeId)),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        await _fetchWorkTimes();
        _logger.info('Deleted work time with id: $workTimeId');

        final availableMonths = _getAvailableMonths();
        if (selectedMonth != null && !availableMonths.contains(selectedMonth)) {
          setState(() {
            selectedMonth =
                availableMonths.isNotEmpty ? availableMonths.first : null;
          });
          _fetchVacationDays();
          _fetchMonthlySummary();
        }
      } else {
        throw Exception('Failed to delete work time');
      }
    } catch (e) {
      _logger.severe('Error deleting work time: $e');
    }
  }

  Future<void> _fetchMonthlySummary() async {
    if (selectedYear == null || selectedMonth == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final monthNum = DateFormat('MMMM').parse(selectedMonth!).month;

      final response = await http.get(
        Uri.parse(ApiConstants.workTimesSummary(
          year: selectedYear, 
          month: monthNum.toString(),
          userId: userId
        )),
        headers: {'Authorization': 'Bearer $token'},
      );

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

  // Add method to get available years with fallback logic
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

  List<String> _getAvailableMonths() {
    return _allMonths;
  }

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

  Map<String, dynamic> _getWorkTimeTypeStyle(String type) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    
    switch (type) {
      case 'sick_leave':
        return {'color': themeProvider.colors['workSickLeave'], 'label': 'Sick Leave'};
      case 'vacation':
        return {'color': themeProvider.colors['workVacation'], 'label': 'Vacation'};
      case 'vab':
        return {'color': themeProvider.colors['workVAB'], 'label': 'VAB'};
      case 'ob':
        return {'color': themeProvider.colors['workOB2'], 'label': 'OB'};
      case 'regular':
        return {'color': themeProvider.colors['workRegular'], 'label': 'Regular'};
      case 'ob1':
        return {'color': themeProvider.colors['workOB1'], 'label': 'OB1'};
      case 'ob2':
        return {'color': themeProvider.colors['workOB2'], 'label': 'OB2'};
      case 'ob3':
        return {'color': themeProvider.colors['workOB3'], 'label': 'OB3'};
      default:
        return {'color': themeProvider.colors['workRegular'], 'label': 'Unknown'};
    }
  }

  Map<String, Duration> _calculateTotalsByType() {
    Map<String, Duration> totals = {
      'regular': Duration.zero,
      'sick_leave': Duration.zero,
      'vacation': Duration.zero,
      'vab': Duration.zero,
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

        if (totals.containsKey(type)) {
          totals[type] = totals[type]! + duration;
        }
      }
    }

    return totals;
  }

  Map<String, List<Map<String, String>>> _groupWorkTimesByMonth() {
  Map<String, List<Map<String, String>>> groupedWorkTimes = {};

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

  if (selectedYear != null && selectedMonth != null) {
    final monthYearKey = '$selectedMonth $selectedYear';
    groupedWorkTimes[monthYearKey] = filteredWorkTimes;
  } else {
    for (var workTime in workTimes) {
      final date = DateFormat('yyyy-MM-dd HH:mm').parse(workTime['clockIn']!);
      final monthKey = '${_allMonths[date.month - 1]} ${date.year}';
      if (!groupedWorkTimes.containsKey(monthKey)) {
        groupedWorkTimes[monthKey] = [];
      }
      groupedWorkTimes[monthKey]!.add(workTime);
    }
  }

  final sortedKeys = groupedWorkTimes.keys.toList()
    ..sort((a, b) {
      int parseKey(String key) {
        final parts = key.split(' ');
        final monthIndex = _allMonths.indexOf(parts[0]);
        final year = int.tryParse(parts[1]) ?? 0;
        return year * 100 + monthIndex;
      }
      return parseKey(b).compareTo(parseKey(a));
    });

  for (var key in groupedWorkTimes.keys) {
    groupedWorkTimes[key]!.sort((a, b) {
      final dateA = DateFormat('yyyy-MM-dd HH:mm').parse(a['clockIn']!);
      final dateB = DateFormat('yyyy-MM-dd HH:mm').parse(b['clockIn']!);
      return dateB.compareTo(dateA);
    });
  }

  return Map.fromEntries(
    sortedKeys.map((key) => MapEntry(key, groupedWorkTimes[key]!)),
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
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    final groupedWorkTimes = _groupWorkTimesByMonth();

    return Scaffold(
      appBar: AppHeader(
        companyName: companyName.isEmpty 
          ? langProvider.getText('work_times') 
          : '${langProvider.getText('work_times')} - $companyName',
        userName: '',
        onLogout: _logout,
      ),
      body: Container(
        color: colors['background'],
        child: Column(
          children: [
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
                                // Force rebuild of the work times list
                                // This will apply the filter in _groupWorkTimesByMonth
                              });
                              _fetchMonthlySummary();
                              _fetchVacationDays();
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
                                // Force rebuild of the work times list
                                // This will apply the filter in _groupWorkTimesByMonth
                              });
                              _fetchMonthlySummary();
                              _fetchVacationDays();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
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

                          if (_selectedView == 'Summary') {
                            _fetchMonthlySummary();
                            _fetchVacationDays();
                          }
                        });
                      },
                      style: ButtonStyle(
                        backgroundColor:
                            MaterialStateProperty.resolveWith<Color>(
                          (Set<MaterialState> states) {
                            if (states.contains(MaterialState.selected)) {
                              return colors['accent']!;
                            }
                            return colors['cardBackground']!;
                          },
                        ),
                        foregroundColor:
                            MaterialStateProperty.resolveWith<Color>(
                          (Set<MaterialState> states) {
                            return colors['textColor']!;
                          },
                        ),
                        iconColor: MaterialStateProperty.resolveWith<Color>(
                          (Set<MaterialState> states) {
                            return colors['textColor']!;
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_selectedView == 'Summary') 
              Expanded(  // Add Expanded to give the summary container available space
                child: _buildMonthlySummaryContainer(),
              ),
            if (_selectedView == 'Work Times')
              Expanded(
                child: _buildWorkTimesList(groupedWorkTimes),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStyledDropdown({
    required String? value,
    required List<String> items,
    required IconData icon,
    required String label,
    required Function(String?) onChanged,
  }) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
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
          Row(
            children: [
              Icon(icon, size: 16, color: colors['accent']),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: colors['textColor'],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              icon: Icon(
                Icons.arrow_drop_down,
                color: colors['accent'],
              ),
              items: items.map((item) {
                String displayText = item;
                // Only translate the display text for month names, not the value
                if (_allMonths.contains(item)) {
                  displayText = langProvider.getText(item.toLowerCase());
                }
                
                return DropdownMenuItem(
                  value: item, // Keep the original value
                  child: Text(
                    displayText, // Show translated text
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: colors['textColor'],
                    ),
                  ),
                );
              }).toList(),
              onChanged: onChanged,
              dropdownColor: colors['cardBackground'],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlySummaryContainer() {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    final totalsByType = _calculateTotalsByType();
    final bool hasData = _hasDataForSelectedMonth();

    // Get translated month name if month is selected
    String monthDisplay = '';
    if (selectedMonth != null) {
      monthDisplay = langProvider.getText(selectedMonth!.toLowerCase());
    }

    return Card(
      elevation: 4,
      margin: const EdgeInsets.only(bottom: 16.0, left: 16.0, right: 16.0),
      color: colors['cardBackground'],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header container with title - keep this outside the scroll view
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
                Text(
                  "${langProvider.getText('monthly_summary')} ${selectedMonth != null ? monthDisplay : ''}",
                  style: TextStyle(
                    color: colors['textColor'],
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const Spacer(),
                if (!hasData)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
          
          // Make the content area scrollable - wrap in Expanded to fill available space
          Expanded(
            child: !hasData 
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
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
                          "${langProvider.getText('no_work_data_for')} ${monthDisplay.isNotEmpty ? monthDisplay : ''} ${selectedYear ?? ''}",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors['textColor']!.withValues(alpha: 0.6),
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView( // Add scroll view for content
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionHeader(langProvider.getText('regular_time')),
                      _buildSummaryRow(
                        langProvider.getText('total_hours'),
                        monthlySummary['total_time'],
                        Icons.access_time,
                        themeProvider.getWorkTimeTypeColor('regular'),
                      ),
                      Divider(height: 24, color: colors['textColor']!.withValues(alpha: 0.2)),
                      _buildSectionHeader(langProvider.getText('overtime_categories')),
                      // ...existing code for overtime categories...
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
                      _buildSectionHeader(langProvider.getText('leave')),
                      // ...existing code for leave section...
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
                            Expanded(child: Text(
                              langProvider.getText('vacation_days'), 
                              style: TextStyle(color: colors['textColor'])
                            )),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: colors['accent']!.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                "$vacationDays ${langProvider.getText('days')}",
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: colors['accent']),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildSummaryRow(
                        langProvider.getText('sick_leave'),
                        totalsByType['sick_leave']!.inHours.toDouble() +
                            (totalsByType['sick_leave']!.inMinutes.remainder(60) / 60),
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
                      // Add some bottom padding for better scrolling experience
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    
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

  Widget _buildSummaryRow(
      String label, double hours, IconData icon, Color color) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    
    final int wholeHours = hours.floor();
    final int minutes = ((hours - wholeHours) * 60).round();
    final String formattedTime =
        '$wholeHours ${langProvider.getText('hours_and')} ${minutes.toString().padLeft(2, '0')} ${langProvider.getText('minutes')}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(
            icon,
            color: color, // Use the passed color instead of always using accent
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: TextStyle(color: colors['textColor']))),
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

  Widget _buildWorkTimesList(
      Map<String, List<Map<String, String>>> groupedWorkTimes) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final langProvider = Provider.of<LanguageProvider>(context);
    final colors = themeProvider.colors;
    
    // Get the current locale for date formatting
    final String locale = langProvider.currentLanguage == 'sv' ? 'sv_SE' : 'en_US';
    
    bool hasNoEntries = groupedWorkTimes.isEmpty;
    bool hasNoFilteredEntries = selectedYear != null &&
        selectedMonth != null &&
        groupedWorkTimes.isNotEmpty &&
        groupedWorkTimes.values.every((list) => list.isEmpty);

    // Get translated month name if month is selected
    String monthDisplay = '';
    if (selectedMonth != null) {
      monthDisplay = langProvider.getText(selectedMonth!.toLowerCase());
    }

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
                  ? '${langProvider.getText('no_entries_for_period')} $monthDisplay $selectedYear'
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
            
            // Timeline-style work time entries
            Padding(
              padding: const EdgeInsets.only(left: 16.0, right: 16.0),
              child: ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: monthWorkTimes.length,
                itemBuilder: (context, index) {
                  final workTime = monthWorkTimes[index];
                  final clockIn = workTime['clockIn']!;
                  final clockOut = workTime['clockOut']!;
                  final payType = workTime['payType'] ?? 'N/A';
                  final typeOfWorktime = workTime['typeOfWorktime'] ?? 'regular';
                  final workTimeId = workTime['id'];
                  
                  final date = DateFormat('yyyy-MM-dd HH:mm').parse(clockIn);
                  // Use locale-aware date formatting
                  final formattedDate = DateFormat('EEE, MMM dd', locale).format(date);
                  
                  // Calculate the duration for display
                  final clockInTime = DateFormat('yyyy-MM-dd HH:mm').parse(clockIn);
                  final clockOutTime = DateFormat('yyyy-MM-dd HH:mm').parse(clockOut);
                  final duration = clockOutTime.difference(clockInTime);
                  final hours = duration.inHours;
                  final minutes = duration.inMinutes.remainder(60);
                  final durationText = '$hours h ${minutes.toString().padLeft(2, '0')} min';
                  
                  // Get the appropriate style and color for this work time type
                  Map<String, dynamic> typeStyle = _getWorkTimeTypeStyle(typeOfWorktime);
                  
                  // Translate the work type label
                  String workTypeLabel;
                  switch (typeOfWorktime) {
                    case 'sick_leave':
                      workTypeLabel = langProvider.getText('work_type_sick');
                      break;
                    case 'vacation':
                      workTypeLabel = langProvider.getText('work_type_vacation');
                      break;
                    case 'vab':
                      workTypeLabel = langProvider.getText('work_type_vab');
                      break;
                    case 'regular':
                      workTypeLabel = langProvider.getText('work_type_regular');
                      break;
                    default:
                      workTypeLabel = langProvider.getText('work_type_unknown');
                  }
                  
                  typeStyle['label'] = workTypeLabel;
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
                    child: IntrinsicHeight(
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
                              child: Stack(
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(
                                      left: 16.0, 
                                      right: 16.0, 
                                      top: 16.0, 
                                      bottom: typeOfWorktime == 'vacation' ? 16.0 : 48.0  // Add space for buttons
                                    ),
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
                                                    DateFormat('HH:mm').format(DateTime.parse(clockIn)),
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
                                                    DateFormat('HH:mm').format(DateTime.parse(clockOut)),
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
                                  
                                  // Edit/Delete buttons at the bottom right for non-vacation entries
                                  if (typeOfWorktime != 'vacation')
                                    Positioned(
                                      bottom: 0,
                                      right: 0,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: Icon(
                                              Icons.edit,
                                              color: colors['accent'],
                                              size: 20,
                                            ),
                                            onPressed: () async {
                                              final result = await _showEditDialog(
                                                  clockIn, clockOut);
                                              if (result != null) {
                                                _editWorkTime(
                                                    workTimeId!,
                                                    result['clockIn']!,
                                                    result['clockOut']!);
                                              }
                                            },
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete,
                                              color: Colors.red,
                                              size: 20,
                                            ),
                                            onPressed: () async {
                                              final bool confirmed =
                                                  await _showDeleteConfirmationDialog();
                                              if (confirmed) {
                                                _deleteWorkTime(workTimeId!);
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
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

  Future<Map<String, String>?> _showEditDialog(
      String currentClockInTime, String currentClockOutTime) async {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final TimeOfDay initialClockInTime = TimeOfDay.fromDateTime(
        DateFormat('yyyy-MM-dd HH:mm').parse(currentClockInTime));
    final TimeOfDay initialClockOutTime = TimeOfDay.fromDateTime(
        DateFormat('yyyy-MM-dd HH:mm').parse(currentClockOutTime));

    TimeOfDay? selectedClockInTime = initialClockInTime;
    TimeOfDay? selectedClockOutTime = initialClockOutTime;

    return showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        final themeProvider = Provider.of<ThemeProvider>(context);
        final colors = themeProvider.colors;
        
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Text(
                langProvider.getText('edit_work_times'),
                style: TextStyle(color: colors['textColor']),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(
                      langProvider.getText('clock_in'),
                      style: TextStyle(color: colors['textColor']),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: initialClockInTime,
                          builder: (BuildContext context, Widget? child) {
                            return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            );
                          },
                        );
                        if (picked != null && picked != selectedClockInTime) {
                          setState(() {
                            selectedClockInTime = picked;
                          });
                        }
                      },
                      child: Text(DateFormat('HH:mm').format(DateTime(
                        DateTime.now().year,
                        DateTime.now().month,
                        DateTime.now().day,
                        selectedClockInTime!.hour,
                        selectedClockInTime!.minute,
                      ))),
                    ),
                  ),
                  ListTile(
                    title: Text(
                      langProvider.getText('clock_out'),
                      style: TextStyle(color: colors['textColor']),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: initialClockOutTime,
                          builder: (BuildContext context, Widget? child) {
                            return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            );
                          },
                        );
                        if (picked != null && picked != selectedClockOutTime) {
                          setState(() {
                            selectedClockOutTime = picked;
                          });
                        }
                      },
                      child: Text(DateFormat('HH:mm').format(DateTime(
                        DateTime.now().year,
                        DateTime.now().month,
                        DateTime.now().day,
                        selectedClockOutTime!.hour,
                        selectedClockOutTime!.minute,
                      ))),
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
                    langProvider.getText('cancel'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    final newClockInTime =
                        DateFormat('yyyy-MM-dd HH:mm').format(
                      DateTime(
                        DateTime.now().year,
                        DateTime.now().month,
                        DateTime.now().day,
                        selectedClockInTime!.hour,
                        selectedClockInTime!.minute,
                      ),
                    );
                    final newClockOutTime =
                        DateFormat('yyyy-MM-dd HH:mm').format(
                      DateTime(
                        DateTime.now().year,
                        DateTime.now().month,
                        DateTime.now().day,
                        selectedClockOutTime!.hour,
                        selectedClockOutTime!.minute,
                      ),
                    );

                    if (DateTime(
                      DateTime.now().year,
                      DateTime.now().month,
                      DateTime.now().day,
                      selectedClockOutTime!.hour,
                      selectedClockOutTime!.minute,
                    ).isBefore(
                      DateTime(
                        DateTime.now().year,
                        DateTime.now().month,
                        DateTime.now().day,
                        selectedClockInTime!.hour,
                        selectedClockInTime!.minute,
                      ),
                    )) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(langProvider.getText('end_time_must_be_later')),
                        ),
                      );
                    } else {
                      Navigator.of(context).pop({
                        'clockIn': newClockInTime,
                        'clockOut': newClockOutTime,
                      });
                    }
                  },
                  child: Text(
                    langProvider.getText('save'),
                    style: TextStyle(color: colors['accent']),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<bool> _showDeleteConfirmationDialog() async {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            // Get theme provider inside the dialog builder with correct context
            final themeProvider = Provider.of<ThemeProvider>(dialogContext);
            final colors = themeProvider.colors;
            
            return AlertDialog(
              backgroundColor: colors['cardBackground'],
              title: Text(
                langProvider.getText('confirm_delete'), 
                style: TextStyle(color: colors['textColor'])
              ),
              content: Text(
                langProvider.getText('delete_user_confirmation'),
                style: TextStyle(color: colors['textColor']),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(
                    langProvider.getText('cancel'), 
                    style: TextStyle(color: colors['accent'])
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(
                    langProvider.getText('delete'), 
                    style: const TextStyle(color: Colors.red)
                  ),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> _fetchCompanyInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final companyId = prefs.getString('companyId');

      if (companyId == null) {
        return;
      }

      final response = await http.get(
        Uri.parse(ApiConstants.companyById(companyId)),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          companyName = data['name'] ?? '';
        });
        _logger.info('Fetched company name: $companyName');
      } else {
        _logger.warning('Failed to load company: ${response.statusCode}');
      }
    } catch (e) {
      _logger.severe('Error fetching company info: $e');
    }
  }
}
