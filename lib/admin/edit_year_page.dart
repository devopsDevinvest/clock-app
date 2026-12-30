import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/year_service.dart';
// Add imports for theme and header
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../everyone/login_page.dart';
import '../language/language_provider.dart'; // Add this import

class EditYearPage extends StatefulWidget {
  const EditYearPage({super.key});

  @override
  State<EditYearPage> createState() => _EditYearPageState();
}

class _EditYearPageState extends State<EditYearPage> {
  final _formKey = GlobalKey<FormState>();
  final YearService _yearService = YearService();
  bool _isLoading = false;
  bool _isInitializing = true;

  // Year selection and details
  List<Map<String, dynamic>> _availableYears = [];
  int? _selectedYearId;
  int _selectedYearValue = DateTime.now().year;
  int _vacationDaysPerEmployee = 25;

  // Holidays
  final List<Map<String, dynamic>> _publicHolidays = [];
  final List<String> _holidayTypes = ['OB1', 'OB2', 'OB3'];
  String _selectedHolidayType = 'OB1';

  // OB Type configuration
  final Map<String, Map<String, dynamic>> _obTypeConfig = {
    'OB1': {
      'name': 'OB1',
      'description': 'Standard rate with special rate after set time',
      'baseMultiplier': 1.0,
      'timeRanges': [
        {'startTime': '20:00', 'endTime': '23:59', 'multiplier': 1.7, 'description': ''}
      ],
    },
    'OB2': {
      'name': 'OB2',
      'description': 'Standard rate with special rate after set time',
      'baseMultiplier': 1.0,
      'timeRanges': [
        {'startTime': '12:00', 'endTime': '23:59', 'multiplier': 2.0, 'description': ''}
      ],
    },
    'OB3': {
      'name': 'OB3',
      'description': 'Fixed multiplier all day',
      'baseMultiplier': 2.0,
      'timeRanges': [], // No time ranges for OB3
    },
  };

  // Text controllers for OB type settings
  final Map<String, TextEditingController> _baseMultiplierControllers = {};
  final Map<String, List<Map<String, TextEditingController>>> _timeRangeControllers = {};

  @override
  void initState() {
    super.initState();

    // Initialize controllers for the OB type settings
    for (var obType in _holidayTypes) {
      // Convert multiplier to percentage for display (e.g., 1.7 → 70%)
      final baseMultiplierValue = _obTypeConfig[obType]!['baseMultiplier'];
      final basePercentage = ((baseMultiplierValue - 1) * 100).toInt().toString();
      
      _baseMultiplierControllers[obType] = TextEditingController(text: basePercentage);

      // Initialize time range controllers
      _timeRangeControllers[obType] = [];
      
      // Add controllers for each time range
      final timeRanges = List<Map<String, dynamic>>.from(_obTypeConfig[obType]!['timeRanges']);
      for (var timeRange in timeRanges) {
        final rangeMultiplier = timeRange['multiplier'];
        final rangePercentage = ((rangeMultiplier - 1) * 100).toInt().toString();
        
        _timeRangeControllers[obType]!.add({
          'startTime': TextEditingController(text: timeRange['startTime']),
          'endTime': TextEditingController(text: timeRange['endTime']),
          'multiplier': TextEditingController(text: rangePercentage),
        });
      }
    }

    _fetchAvailableYears();
  }

  @override
  void dispose() {
    // Dispose of the base multiplier controllers
    for (var controller in _baseMultiplierControllers.values) {
      controller.dispose();
    }
    
    // Dispose of all time range controllers
    for (var obType in _timeRangeControllers.keys) {
      for (var controllersMap in _timeRangeControllers[obType]!) {
        for (var controller in controllersMap.values) {
          controller.dispose();
        }
      }
    }
    super.dispose();
  }

  Future<void> _fetchAvailableYears() async {
    setState(() {
      _isInitializing = true;
    });
    try {
      final years = await _yearService.getYears();
      if (mounted) {
        setState(() {
          _availableYears = years.map((year) {
            return {
              'id': year['id'],
              'year': year['year'],
              'vacation_days': year['vacation_days_per_employee'] ?? 25,
            };
          }).toList();
          _isInitializing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final langProvider = Provider.of<LanguageProvider>(context, listen: false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${langProvider.getText('error_fetching_years')}: $e')),
        );
        setState(() {
          _isInitializing = false;
        });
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

  Future<void> _fetchYearDetails(int yearId) async {
    setState(() {
      _isLoading = true;
      _publicHolidays.clear(); // Clear previous holidays
    });

    try {
      final yearData = await _yearService.getYearDetails(yearId);

      if (mounted) {
        setState(() {
          _selectedYearValue = yearData['year'];
          _vacationDaysPerEmployee =
              yearData['vacation_days_per_employee'] ?? 25;

          // Process OB type configurations if available
          if (yearData.containsKey('ob_type_configs')) {
            final obConfigs = yearData['ob_type_configs'] as List<dynamic>;

            for (var config in obConfigs) {
              final code = config['code'] as String;
              if (_obTypeConfig.containsKey(code)) {
                // Update the configuration with values from API
                _obTypeConfig[code]!['baseMultiplier'] =
                    config['baseMultiplier'] ??
                        _obTypeConfig[code]!['baseMultiplier'];
                
                // Update base multiplier controller with percentage
                final baseMultiplierValue = _obTypeConfig[code]!['baseMultiplier'];
                final basePercentage = ((baseMultiplierValue - 1) * 100).toInt().toString();
                _baseMultiplierControllers[code]!.text = basePercentage;
                
                // Handle time ranges
                if (config.containsKey('timeRanges')) {
                  // Clear existing controllers
                  for (var controllerMap in _timeRangeControllers[code]!) {
                    for (var controller in controllerMap.values) {
                      controller.dispose();
                    }
                  }
                  _timeRangeControllers[code]!.clear();
                  
                  // Set new time ranges from API
                  final apiTimeRanges = List<Map<String, dynamic>>.from(config['timeRanges']);
                  _obTypeConfig[code]!['timeRanges'] = apiTimeRanges;
                  
                  // Create controllers for the new time ranges with percentages
                  for (var timeRange in apiTimeRanges) {
                    final rangeMultiplier = timeRange['multiplier'];
                    final rangePercentage = ((rangeMultiplier - 1) * 100).toInt().toString();
                    
                    _timeRangeControllers[code]!.add({
                      'startTime': TextEditingController(text: timeRange['startTime']),
                      'endTime': TextEditingController(text: timeRange['endTime']),
                      'multiplier': TextEditingController(text: rangePercentage),
                    });
                  }
                }
              }
            }
          }

          // Process holidays
          final List<dynamic> holidaysData = yearData['holidays'] ?? [];
          _publicHolidays.clear();

          for (var holiday in holidaysData) {
            try {
              final dateStr = holiday['date'];
              final date = DateTime.parse(dateStr);
              final typeCode = holiday['type_code'];
              final weekday = date.weekday;

              // Include weekends only if they have non-default types
              // (Saturday with type other than OB2 or Sunday with type other than OB3)
              if (weekday == 6 && typeCode != 'OB2') {
                // Saturday not set to OB2
                _publicHolidays.add({
                  'date': date,
                  'type': typeCode,
                });
              } else if (weekday == 7 && typeCode != 'OB3') {
                // Sunday not set to OB3
                _publicHolidays.add({
                  'date': date,
                  'type': typeCode,
                });
              } else if (weekday < 6) {
                // Regular weekday
                _publicHolidays.add({
                  'date': date,
                  'type': typeCode,
                });
              }
            } catch (e) {
              // Removed for production
            }
          }

          // Sort holidays by date
          _publicHolidays.sort((a, b) =>
              (a['date'] as DateTime).compareTo(b['date'] as DateTime));

          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${Provider.of<LanguageProvider>(context, listen: false).getText('error_fetching_year_details')}: $e')),
        );
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updateYear() async {
    if (_formKey.currentState!.validate() && _selectedYearId != null) {
      // First, update the OB type configurations from the text controllers
      for (var obType in _holidayTypes) {
        // Convert percentage back to multiplier (e.g., 70% → 1.7)
        final percentValue = int.tryParse(_baseMultiplierControllers[obType]!.text) ?? 0;
        final multiplierValue = (percentValue / 100) + 1;
        
        // Update base multiplier
        _obTypeConfig[obType]!['baseMultiplier'] = multiplierValue;

        // Update time ranges from controllers (except OB3 which doesn't use them)
        if (obType != 'OB3' && _timeRangeControllers[obType] != null) {
          final timeRanges = <Map<String, dynamic>>[];
          
          for (int i = 0; i < _timeRangeControllers[obType]!.length; i++) {
            final controllerMap = _timeRangeControllers[obType]![i];
            // Convert percentage back to multiplier for time ranges
            final rangePercentValue = int.tryParse(controllerMap['multiplier']!.text) ?? 0;
            final rangeMultiplierValue = (rangePercentValue / 100) + 1;
            
            timeRanges.add({
              'startTime': controllerMap['startTime']!.text,
              'endTime': controllerMap['endTime']!.text,
              'multiplier': rangeMultiplierValue,
              'description': ''
            });
          }
          
          _obTypeConfig[obType]!['timeRanges'] = timeRanges;
        }
      }

      // Show confirmation dialog
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      final bool confirm = await showDialog(
            context: context,
            builder: (BuildContext context) {
              final langProvider = Provider.of<LanguageProvider>(context);
              return AlertDialog(
                title: Text('${langProvider.getText('update_year')} $_selectedYearValue?'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(langProvider.getText('update_year_with')),
                    const SizedBox(height: 8),
                    Text('• $_vacationDaysPerEmployee ${langProvider.getText('vacation_days_per_employee')}'),
                    Text('• ${_publicHolidays.length} ${langProvider.getText('custom_holidays')}'),
                    Text('• ${langProvider.getText('auto_ob2_ob3')}'),
                    Text('• ${langProvider.getText('custom_ob_configs')}'),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(langProvider.getText('cancel')),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: ElevatedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.amber,
                    ),
                    child: Text(langProvider.getText('update_year')),
                  ),
                ],
              );
            },
          ) ??
          false;

      if (!confirm) return;

      setState(() {
        _isLoading = true;
      });

      try {
        // Format holidays for API - include all custom holidays
        final formattedHolidays = _publicHolidays
            .map((holiday) => {
                  'date': DateFormat('yyyy-MM-dd').format(holiday['date']),
                  'type': holiday['type'],
                  'name': 'Custom Holiday', // Add a name property
                })
            .toList();

        // Format OB type configurations for API
        final obTypeConfigs = _holidayTypes.map((obType) {
          final config = _obTypeConfig[obType]!;
          return {
            'code': obType,
            'description': config['description'],
            'baseMultiplier': config['baseMultiplier'],
            'timeRanges': config['timeRanges'],
          };
        }).toList();

        // Create the request payload with camelCase keys
        final payload = {
          'vacationDaysPerEmployee': _vacationDaysPerEmployee, 
          'publicHolidays': formattedHolidays,
          'obTypeConfigs': obTypeConfigs,
        };

        // Use service to update year
        await _yearService.updateYear(_selectedYearId!, payload);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green,
            content: Text(Provider.of<LanguageProvider>(context, listen: false).getText('year_updated_successfully')),
          ),
        );
        Navigator.pop(context); // Return to previous screen
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text(Provider.of<LanguageProvider>(context, listen: false).getText('error_updating_year')),
          ),
        );
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }

  Future<void> _selectHoliday() async {
    // Get theme provider
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    
    // Create a custom theme for the date picker
    final customTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors['accent']!,
        brightness: themeProvider.isDarkMode ? Brightness.dark : Brightness.light,
        primary: colors['accent']!,
        secondary: colors['accent']!,
        surface: colors['cardBackground']!,
        error: colors['workSickLeave'] ?? Colors.red,
        onPrimary: colors['textColor']!,
        onSecondary: colors['textColor']!,
        onSurface: colors['textColor']!,
        onError: Colors.white,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors['accent'],
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors['cardBackground'],
      ),
    );

    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime(_selectedYearValue, 1, 1),
      firstDate: DateTime(_selectedYearValue, 1, 1),
      lastDate: DateTime(_selectedYearValue, 12, 31),
      helpText: langProvider.getText('select_holiday_date'),
      builder: (context, child) {
        return Theme(
          data: customTheme,
          child: child!,
        );
      },
    );

    if (pickedDate != null) {
      // Check if this date already exists in the holidays list
      bool dateExists = _publicHolidays.any((holiday) =>
          (holiday['date'] as DateTime).year == pickedDate.year &&
          (holiday['date'] as DateTime).month == pickedDate.month &&
          (holiday['date'] as DateTime).day == pickedDate.day);

      if (dateExists) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(langProvider.getText('this_date_already')),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // Check if it's a weekend - provide special notice but allow selection
      final weekday = pickedDate.weekday;
      if (weekday == 6) {
        // Saturday
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(langProvider.getText('override_saturday')),
              backgroundColor: Colors.blue,
              duration: Duration(seconds: 3),
            ),
          );
        }
        // Default to OB3 for Saturdays that need to be overridden
        _selectedHolidayType = 'OB3';
      } else if (weekday == 7) {
        // Sunday
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(langProvider.getText('override_sunday')),
              backgroundColor: Colors.blue,
              duration: Duration(seconds: 3),
            ),
          );
        }
      }

      // Show holiday type selector dialog
      _showHolidayTypeDialog(pickedDate);
    }
  }

  void _showHolidayTypeDialog(DateTime selectedDate) {
    // Set default holiday type based on day of week
    String tempSelectedType = _selectedHolidayType;
    Provider.of<LanguageProvider>(context, listen: false);

    // For Saturdays that need to be special, default to OB3
    if (selectedDate.weekday == 6) {
      tempSelectedType = 'OB3';
    }

    showDialog(
      context: context,
      builder: (context) {
        final langProvider = Provider.of<LanguageProvider>(context);
        return AlertDialog(
          title: Text(langProvider.getText('select_holiday_type')),
          content: StatefulBuilder(builder: (context, setDialogState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(DateFormat('EEEE, MMMM d, yyyy').format(selectedDate)),
                if (selectedDate.weekday == 6)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      langProvider.getText('saturday_override_info'),
                      style: const TextStyle(color: Colors.blue, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  decoration: InputDecoration(
                    labelText: langProvider.getText('holiday_type'),
                    border: const OutlineInputBorder(),
                  ),
                  value: tempSelectedType,
                  items: _holidayTypes.map((String type) {
                    return DropdownMenuItem<String>(
                      value: type,
                      child: Text(type),
                    );
                  }).toList(),
                  onChanged: (String? newValue) {
                    if (newValue != null) {
                      setDialogState(() {
                        tempSelectedType = newValue;
                      });
                    }
                  },
                ),
              ],
            );
          }),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(langProvider.getText('cancel')),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _selectedHolidayType = tempSelectedType;
                  _publicHolidays.add({
                    'date': selectedDate,
                    'type': tempSelectedType,
                  });
                  // Sort holidays by date
                  _publicHolidays.sort((a, b) =>
                      (a['date'] as DateTime).compareTo(b['date'] as DateTime));
                });
                Navigator.pop(context);
              },
              child: Text(langProvider.getText('add')),
            ),
          ],
        );
      },
    );
  }

  // Helper method to select special rate start time

  // Time picker method for time ranges
  Future<void> _selectTimeForTimeRange(String obType, int rangeIndex, String timeType) async {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;

    final customTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors['accent']!,
        brightness: themeProvider.isDarkMode ? Brightness.dark : Brightness.light,
        primary: colors['accent']!,
        secondary: colors['accent']!,
        surface: colors['cardBackground']!,
        error: colors['workSickLeave'] ?? Colors.red,
        onPrimary: colors['textColor']!,
        onSecondary: colors['textColor']!,
        onSurface: colors['textColor']!,
        onError: Colors.white,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors['accent'],
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: colors['cardBackground'],
        hourMinuteTextColor: colors['textColor'],
        dialHandColor: colors['accent'],
        dialBackgroundColor: colors['accent'],
        dialTextColor: colors['textColor'],
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors['cardBackground'],
      ),
    );

    final currentTimeText = _timeRangeControllers[obType]![rangeIndex][timeType]!.text;
    final initialTime = _parseTimeOfDay(currentTimeText.isNotEmpty ? currentTimeText : '00:00');

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (BuildContext context, Widget? child) {
        return Theme(
          data: customTheme,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
      },
    );

    if (picked != null) {
      setState(() {
        final timeString =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
        _timeRangeControllers[obType]![rangeIndex][timeType]!.text = timeString;

        // Update the data model too
        final timeRanges = List<Map<String, dynamic>>.from(_obTypeConfig[obType]!['timeRanges']);
        timeRanges[rangeIndex][timeType == 'startTime' ? 'startTime' : 'endTime'] = timeString;
        _obTypeConfig[obType]!['timeRanges'] = timeRanges;
      });
    }
  }

  // Method to add a new time range to an OB type
  void _addTimeRange(String obType) {
    setState(() {
      // Calculate default percentage (base + 50%)
      final baseMultiplier = _obTypeConfig[obType]!['baseMultiplier'];
      final defaultRangeMultiplier = baseMultiplier + 0.5;
      final defaultPercentage = _multiplierToPercent(defaultRangeMultiplier);
      
      // Add to data model (still using decimal multiplier)
      final timeRanges = List<Map<String, dynamic>>.from(_obTypeConfig[obType]!['timeRanges']);
      timeRanges.add({
        'startTime': '18:00',
        'endTime': '23:59',
        'multiplier': defaultRangeMultiplier,
        'description': ''
      });
      _obTypeConfig[obType]!['timeRanges'] = timeRanges;
      
      // Add controllers for the new time range (using percentage display)
      _timeRangeControllers[obType]!.add({
        'startTime': TextEditingController(text: '18:00'),
        'endTime': TextEditingController(text: '23:59'),
        'multiplier': TextEditingController(text: defaultPercentage),
      });
    });
  }

  // Method to remove a time range
  void _removeTimeRange(String obType, int rangeIndex) {
    setState(() {
      // Remove from data model
      final timeRanges = List<Map<String, dynamic>>.from(_obTypeConfig[obType]!['timeRanges']);
      timeRanges.removeAt(rangeIndex);
      _obTypeConfig[obType]!['timeRanges'] = timeRanges;
      
      // Remove and dispose controllers
      final controllerMap = _timeRangeControllers[obType]![rangeIndex];
      for (var controller in controllerMap.values) {
        controller.dispose();
      }
      _timeRangeControllers[obType]!.removeAt(rangeIndex);
    });
  }

  // Helper method to parse TimeOfDay from string
  TimeOfDay _parseTimeOfDay(String timeString) {
    final parts = timeString.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 20,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }

  // Custom date picker with themed colors

  // Helper method to get OB type color using ThemeProvider
  Color _getObTypeColor(String obType, Map<String, Color> colors) {
    switch (obType) {
      case 'OB1':
        return colors['workOB1']!;
      case 'OB2':
        return colors['workOB2']!;
      case 'OB3':
        return colors['workOB3']!;
      default:
        return colors['textColor']!;
    }
  }

  // Updated method to build the OB type configuration section with theme colors
  Widget _buildObTypeConfigSection(Map<String, Color> colors) {
    final langProvider = Provider.of<LanguageProvider>(context);
    
    return Card(
      elevation: 2,
      color: colors['cardBackground'],
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              langProvider.getText('ob_type_configs'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colors['textColor'],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              langProvider.getText('set_pay_multipliers'),
              style: TextStyle(
                fontSize: 11, 
                color: colors['textColor']?.withValues(alpha: 0.7)
              ),
            ),
            const SizedBox(height: 12),

            // OB Type Configuration Cards
            _buildObTypeConfigCard('OB1', colors),
            const SizedBox(height: 12),
            _buildObTypeConfigCard('OB2', colors),
            const SizedBox(height: 12),
            _buildObTypeConfigCard('OB3', colors),
          ],
        ),
      ),
    );
  }

  // Updated helper method to build an OB type config card with theme colors
  Widget _buildObTypeConfigCard(String obType, Map<String, Color> colors) {
    final config = _obTypeConfig[obType]!;
    final bool isOb3 = obType == 'OB3';
    final obTypeColor = _getObTypeColor(obType, colors);
    final langProvider = Provider.of<LanguageProvider>(context);
    final timeRanges = List<Map<String, dynamic>>.from(config['timeRanges']);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        border: Border.all(color: colors['accent']?.withValues(alpha: 0.3) ?? Colors.transparent),
        borderRadius: BorderRadius.circular(8),
        color: colors['cardBackground'],
        boxShadow: [
          BoxShadow(
            color: obTypeColor.withValues(alpha: 0.1),
            blurRadius: 5,
            offset: const Offset(0, 2),
          )
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: obTypeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: obTypeColor.withValues(alpha: 0.5), width: 1),
                ),
                child: Text(
                  obType,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: obTypeColor,
                    fontSize: 14,
                  ),
                ),
              ),
              // Removed OB type descriptive text
            ],
          ),
          const SizedBox(height: 16),

          // Base Multiplier with percentage
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors['background']?.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  langProvider.getText('base_multiplier'),
                  style: TextStyle(
                    fontSize: 13, 
                    fontWeight: FontWeight.bold,
                    color: colors['textColor'],
                  ),
                ),
                Container(
                  // Reduced width for cleaner UI
                  width: 80,
                  height: 42,
                  decoration: BoxDecoration(
                    border: Border.all(color: colors['accent']?.withValues(alpha: 0.5) ?? Colors.transparent),
                    borderRadius: BorderRadius.circular(6),
                    color: colors['background'],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _baseMultiplierControllers[obType],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15, 
                            fontWeight: FontWeight.bold,
                            color: colors['accent'],
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                            border: InputBorder.none,
                            hintStyle: TextStyle(color: colors['textColor']?.withValues(alpha: 0.5)),
                          ),
                          keyboardType: TextInputType.number,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return langProvider.getText('required');
                            }
                            final number = int.tryParse(value);
                            if (number == null || number < 0) {
                              return langProvider.getText('invalid');
                            }
                            return null;
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          // Use accent color for consistency
                          color: colors['accent']?.withValues(alpha: 0.1),
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(5),
                            bottomRight: Radius.circular(5),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.percent,
                          size: 16,
                          color: colors['accent'],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Time Ranges Section - only for OB1 and OB2
          if (!isOb3) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.schedule, size: 18, color: colors['accent']),
                    const SizedBox(width: 8),
                    Text(
                      langProvider.getText('time_ranges'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: colors['textColor'],
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(
                    langProvider.getText('add_range'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => _addTimeRange(obType),
                  style: ElevatedButton.styleFrom(
                    foregroundColor: colors['textColor'],
                    backgroundColor: colors['accent'],
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    elevation: 2,
                  ),
                ),
              ],
            ),
            
            // If no time ranges, show a better "empty state"
            if (timeRanges.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors['background'],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors['accent']?.withValues(alpha: 0.2) ?? Colors.transparent,
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.timer_outlined, 
                          size: 28, 
                          color: colors['textColor']?.withValues(alpha: 0.5)
                        ),
                        const SizedBox(height: 8),
                        Text(
                          langProvider.getText('no_special_rates'),
                          style: TextStyle(
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w500,
                            color: colors['textColor'],
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          langProvider.getText('add_time_range_prompt'),
                          style: TextStyle(
                            color: colors['textColor']?.withValues(alpha: 0.6),
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            
            // List all time ranges with improved UI
            ...List.generate(timeRanges.length, (index) {
              final startTimeController = _timeRangeControllers[obType]![index]['startTime']!;
              final endTimeController = _timeRangeControllers[obType]![index]['endTime']!;
              final multiplierController = _timeRangeControllers[obType]![index]['multiplier']!;
              
              return Container(
                margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(
                  color: colors['background'],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors['accent']?.withValues(alpha: 0.3) ?? Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Container(
                      decoration: BoxDecoration(
                        color: colors['background'],
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(7),
                          topRight: Radius.circular(7),
                        ),
                        border: Border(
                          bottom: BorderSide(
                            color: colors['accent']?.withValues(alpha: 0.2) ?? Colors.transparent,
                            width: 1,
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${langProvider.getText('range')} ${index + 1}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: colors['textColor'],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              color: colors['workSickLeave'],
                              size: 20,
                            ),
                            onPressed: () => _removeTimeRange(obType, index),
                            tooltip: langProvider.getText('remove_time_range'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(maxHeight: 24, maxWidth: 24),
                          ),
                        ],
                      ),
                    ),
                    
                    // Time configuration fields
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          // Start Time
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  langProvider.getText('start_time'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors['textColor'],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                InkWell(
                                  onTap: () => _selectTimeForTimeRange(obType, index, 'startTime'),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      border: Border.all(color: colors['accent']?.withValues(alpha: 0.3) ?? Colors.transparent),
                                      borderRadius: BorderRadius.circular(4),
                                      color: colors['background'],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.access_time, 
                                          size: 16,
                                          color: colors['accent'],
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          startTimeController.text,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w500,
                                            fontSize: 14,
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
                          
                          const SizedBox(width: 12),
                          
                          // End Time
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  langProvider.getText('end_time'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors['textColor'],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                InkWell(
                                  onTap: () => _selectTimeForTimeRange(obType, index, 'endTime'),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      border: Border.all(color: colors['accent']?.withValues(alpha: 0.3) ?? Colors.transparent),
                                      borderRadius: BorderRadius.circular(4),
                                      color: colors['background'],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.access_time, 
                                          size: 16,
                                          color: colors['accent'],
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          endTimeController.text,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w500,
                                            fontSize: 14,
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
                        ],
                      ),
                    ),

                    // Multiplier with percentage
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            langProvider.getText('special_rate_multiplier'),
                            style: TextStyle(
                              fontSize: 12,
                              color: colors['textColor'],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            // Reduced width
                            width: MediaQuery.of(context).size.width * 0.5,
                            decoration: BoxDecoration(
                              border: Border.all(color: colors['accent']?.withValues(alpha: 0.3) ?? Colors.transparent),
                              borderRadius: BorderRadius.circular(4),
                              color: colors['background'],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: multiplierController,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: colors['textColor'],
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                      border: InputBorder.none,
                                    ),
                                    keyboardType: TextInputType.number,
                                    validator: (value) {
                                      if (value == null || value.isEmpty) {
                                        return langProvider.getText('required');
                                      }
                                      final number = int.tryParse(value);
                                      if (number == null || number < 0) {
                                        return langProvider.getText('invalid');
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                SizedBox(
                                  width: 36,
                                  height: 48, // Match TextFormField height
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: colors['accent']?.withValues(alpha: 0.1),
                                      borderRadius: const BorderRadius.only(
                                        topRight: Radius.circular(3),
                                        bottomRight: Radius.circular(3),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.percent,
                                      size: 16,
                                      color: colors['accent'],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // Add helper methods for percentage conversion
  String _multiplierToPercent(double multiplier) {
    return ((multiplier - 1) * 100).toInt().toString();
  }
  

  @override
  Widget build(BuildContext context) {
    // Get theme provider
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);

    // Responsive: constrain width for wide screens
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 800;

    return Scaffold(
      backgroundColor: colors['background'],
      appBar: AppHeader(
        companyName: langProvider.getText('admin_panel'),
        userName: langProvider.getText('edit_year'),
        onLogout: _logout,
        actions: [
          // Schedule button has been moved to the floating action button column
        ],
      ),
      body: _isInitializing
          ? Center(child: CircularProgressIndicator(color: colors['accent']))
          : _isLoading
              ? Center(child: CircularProgressIndicator(color: colors['accent']))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Center(
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: isWideScreen ? 700 : double.infinity,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Year selection
                            Card(
                              elevation: 2,
                              color: colors['cardBackground'],
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      langProvider.getText('year_information'),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                    const SizedBox(height: 16),

                                    // Dropdown to select an existing year
                                    Theme(
                                      data: Theme.of(context).copyWith(
                                        inputDecorationTheme: InputDecorationTheme(
                                          labelStyle: TextStyle(color: colors['textColor']),
                                          hintStyle: TextStyle(color: colors['textColor']!.withValues(alpha: 0.6)),
                                        ),
                                      ),
                                      child: DropdownButtonFormField<int>(
                                        decoration: InputDecoration(
                                          labelText: langProvider.getText('select_year_to_edit'),
                                          border: const OutlineInputBorder(),
                                          labelStyle: TextStyle(color: colors['textColor']),
                                          fillColor: colors['background'],
                                          filled: true,
                                        ),
                                        style: TextStyle(color: colors['textColor']),
                                        dropdownColor: colors['cardBackground'],
                                        value: _selectedYearId,
                                        items: _availableYears.isEmpty
                                            ? [
                                                DropdownMenuItem<int>(
                                                  value: null,
                                                  child: Text(
                                                    langProvider.getText('no_years_available'),
                                                    style: TextStyle(color: colors['textColor']),
                                                  ),
                                                )
                                              ]
                                            : _availableYears
                                                .map<DropdownMenuItem<int>>((year) {
                                                return DropdownMenuItem<int>(
                                                  value: year['id'],
                                                  child: Text(
                                                    '${year['year']} - ${year['vacation_days']} ${langProvider.getText('vacation_days')}',
                                                    style: TextStyle(color: colors['textColor']),
                                                  ),
                                                );
                                              }).toList(),
                                        onChanged: _availableYears.isEmpty
                                            ? null
                                            : (int? value) {
                                                if (value != null &&
                                                    value != _selectedYearId) {
                                                  setState(() {
                                                    _selectedYearId = value;
                                                  });
                                                  _fetchYearDetails(value);
                                                }
                                              },
                                        validator: (value) => value == null
                                            ? langProvider.getText('please_select_year')
                                            : null,
                                      ),
                                    ),

                                    if (_selectedYearId != null) ...[
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        decoration: InputDecoration(
                                          labelText: langProvider.getText('vacation_days_per_employee'),
                                          border: const OutlineInputBorder(),
                                          labelStyle: TextStyle(color: colors['textColor']),
                                          fillColor: colors['background'],
                                          filled: true,
                                        ),
                                        style: TextStyle(color: colors['textColor']),
                                        initialValue: _vacationDaysPerEmployee.toString(),
                                        keyboardType: TextInputType.number,
                                        onChanged: (String value) {
                                          setState(() {
                                            _vacationDaysPerEmployee =
                                                int.tryParse(value) ?? 25;
                                          });
                                        },
                                        // ...existing validator...
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),

                            if (_selectedYearId != null) ...[
                              const SizedBox(height: 16),

                              // Add OB Type configuration section
                              _buildObTypeConfigSection(colors),

                              const SizedBox(height: 16),

                              // Public holidays section
                              Card(
                                elevation: 2,
                                color: colors['cardBackground'],
                                child: Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            langProvider.getText('public_holidays'),
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                              color: colors['textColor'],
                                            ),
                                          ),
                                          Text(
                                            '(${_publicHolidays.length})',
                                            style: TextStyle(
                                              color: colors['textColor']!.withValues(alpha: 0.6),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        langProvider.getText('custom_holidays_note'),
                                        style: TextStyle(
                                          fontSize: 12, 
                                          color: colors['textColor']!.withValues(alpha: 0.6)
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      ElevatedButton.icon(
                                        icon: const Icon(Icons.add),
                                        label: Text(langProvider.getText('add_holiday')),
                                        onPressed: () => _selectHoliday(),
                                        style: ElevatedButton.styleFrom(
                                          foregroundColor: colors['textColor'],
                                          backgroundColor: colors['accent'],
                                        ),
                                      ),
                                      
                                      // Empty state
                                      if (_publicHolidays.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 16.0),
                                          child: Center(
                                            child: Text(
                                              langProvider.getText('no_custom_holidays'),
                                              style: TextStyle(
                                                fontStyle: FontStyle.italic,
                                                color: colors['textColor'],
                                              ),
                                            ),
                                          ),
                                        ),
                                        
                                      // Holiday list
                                      if (_publicHolidays.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 16.0),
                                          child: ListView.separated(
                                            shrinkWrap: true,
                                            physics: const NeverScrollableScrollPhysics(),
                                            itemCount: _publicHolidays.length,
                                            separatorBuilder: (context, index) =>
                                                Divider(height: 1, color: colors['accent']!.withValues(alpha: 0.2)),
                                            itemBuilder: (context, index) {
                                              final holiday = _publicHolidays[index];
                                              final holidayDate = holiday['date'] as DateTime;
                                              final holidayType = holiday['type'] as String;
                                              final holidayColor = _getObTypeColor(holidayType, colors);

                                              return ListTile(
                                                contentPadding: const EdgeInsets.symmetric(
                                                    horizontal: 8.0, vertical: 4.0),
                                                leading: CircleAvatar(
                                                  backgroundColor: holidayColor.withValues(alpha: 0.2),
                                                  child: Text(
                                                    holidayType.replaceAll('OB', ''),
                                                    style: TextStyle(
                                                      color: holidayColor,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                                title: Text(
                                                  DateFormat('EEE, MMM d, yyyy').format(holidayDate),
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: colors['textColor'],
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  '${langProvider.getText('type_label')} $holidayType',
                                                  style: TextStyle(color: colors['textColor']!.withValues(alpha: 0.7)),
                                                ),
                                                trailing: IconButton(
                                                  icon: Icon(Icons.delete, color: colors['workSickLeave']),
                                                  onPressed: () {
                                                    setState(() {
                                                      _publicHolidays.removeAt(index);
                                                    });
                                                  },
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Update button with improved styling
                              Center(
                                child: SizedBox(
                                  width: 180,
                                  height: 50,
                                  child: ElevatedButton.icon(
                                    onPressed: _updateYear,
                                    icon: Icon(Icons.save, color: colors['textColor']),
                                    label: Text(
                                      langProvider.getText('update_year'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      foregroundColor: colors['textColor'],
                                      backgroundColor: colors['accent'],
                                      side: BorderSide(
                                        color: colors['textColor']!.withValues(alpha: 0.3),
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
                              ),
                            ],

                            if (_availableYears.isEmpty) ...[
                              const SizedBox(height: 32),
                              Center(
                                child: Column(
                                  children: [
                                    Icon(Icons.info_outline, size: 48, color: colors['textColor']!.withValues(alpha: 0.5)),
                                    const SizedBox(height: 16),
                                    Text(
                                      langProvider.getText('no_years_available_edit'),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: colors['textColor'],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      langProvider.getText('create_year_first'),
                                      style: TextStyle(color: colors['textColor']!.withValues(alpha: 0.7)),
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton(
                                      onPressed: () {
                                        Navigator.pop(context);
                                      },
                                      style: ElevatedButton.styleFrom(
                                        foregroundColor: colors['textColor'],
                                        backgroundColor: colors['accent'],
                                      ),
                                      child: Text(langProvider.getText('go_back')),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }
  
  // ...existing code for other methods...
}
