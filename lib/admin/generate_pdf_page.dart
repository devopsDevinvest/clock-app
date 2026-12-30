import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Add these imports for PDF generation
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'dart:io';
import 'package:printing/printing.dart';
// Add these imports for theme and header
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import 'package:provider/provider.dart';
import '../everyone/login_page.dart';
import '../language/language_provider.dart'; // Add this import
import '../api_constants.dart';

class GeneratePdfPage extends StatefulWidget {
  const GeneratePdfPage({super.key});

  @override
  State<GeneratePdfPage> createState() => _GeneratePdfPageState();
}

class _GeneratePdfPageState extends State<GeneratePdfPage> {
  final Logger _logger = Logger('GeneratePdfPageState');

  // Selected user
  int? selectedUserId;
  String? selectedUserName;

  // Available users
  List<Map<String, dynamic>> users = [];

  // Date range
  DateTime startDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime endDate = DateTime.now();

  // Loading state
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  // Fetch available users
  Future<void> _fetchUsers() async {
    setState(() {
      isLoading = true;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final response = await http.get(
        Uri.parse(ApiConstants.users),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          // Filter to only include workers (non-admin users)
          users = List<Map<String, dynamic>>.from(
              data.where((user) => user['role'] != 'admin'));
          isLoading = false;
        });
      } else {
        _logger.severe('Failed to load users: ${response.statusCode}');
        final langProvider = Provider.of<LanguageProvider>(context, listen: false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(langProvider.getText('failed_load_users'))),
        );
        setState(() {
          isLoading = false;
        });
      }
    } catch (e) {
      _logger.severe('Error fetching users: $e');
      if (mounted) {
        final langProvider = Provider.of<LanguageProvider>(context, listen: false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${langProvider.getText('error')}: $e')),
        );
        setState(() {
          isLoading = false;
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

  // Generate PDF method
  Future<void> _generatePdf() async {
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    if (selectedUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(langProvider.getText('select_worker'))),
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      // Format dates to YYYY-MM-DD
      final formattedStartDate = DateFormat('yyyy-MM-dd').format(startDate);
      final formattedEndDate = DateFormat('yyyy-MM-dd').format(endDate);

      // Fetch PDF summary from API
      final url = Uri.parse('${ApiConstants.baseUrl}/api/work_times/pdf_summary?user_id=$selectedUserId&start_date=$formattedStartDate&end_date=$formattedEndDate');
      _logger.info('Requesting PDF summary from: $url');
      
      final response = await http.get(
        url,
        headers: {'Authorization': 'Bearer $token'},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final summaryData = json.decode(response.body);
        
        // Generate PDF with the summary data
        await _createAndSavePdf(summaryData);
        
        setState(() {
          isLoading = false;
        });
      } else {
        _logger.severe('Failed to fetch PDF summary: ${response.statusCode}');
        _logger.severe('Response body: ${response.body}');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(langProvider.getText('failed_fetch_summary'))),
        );
        setState(() {
          isLoading = false;
        });
      }
    } catch (e) {
      _logger.severe('Error generating PDF: $e');
      if (mounted) {
        setState(() {
          isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${langProvider.getText('error')}: $e')),
        );
      }
    }
  }

  // Create and save PDF using the summary data
  Future<void> _createAndSavePdf(Map<String, dynamic> summaryData) async {
    // Get the current language from the LanguageProvider
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    // Helper for translation inside PDF
    String t(String key) => langProvider.getText(key);

    // Create a PDF document
    final pdf = pw.Document();

    // Load a font with Unicode support
    final font = await PdfGoogleFonts.nunitoRegular();
    final fontBold = await PdfGoogleFonts.nunitoBold();

    // Get user info
    final user = summaryData['user'] ?? {'name': selectedUserName ?? 'Unknown'};
    final startDate = summaryData['date_range']['start_date'];
    final endDate = summaryData['date_range']['end_date'];

    // Add title page
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(
                t('generate_work_time_pdf'),
                style: pw.TextStyle(
                  font: fontBold,
                  fontSize: 24,
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text('${t('select_worker_label')}: ${user['name']}',
                style: pw.TextStyle(font: font, fontSize: 18)
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                '${t('select_date_range')}: $startDate ${t('to')} $endDate',
                style: pw.TextStyle(font: font, fontSize: 16),
              ),
              pw.SizedBox(height: 40),
              pw.Text(
                '${t('generated')}: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
                style: pw.TextStyle(font: font, fontSize: 14),
              ),
            ],
          );
        },
      ),
    );

    // Add summary page
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                t('summary'),
                style: pw.TextStyle(font: fontBold, fontSize: 18),
              ),
              pw.SizedBox(height: 20),

              // Total hours summary
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey200,
                  borderRadius: pw.BorderRadius.circular(5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '${t('total_hours')}:',
                      style: pw.TextStyle(font: fontBold)
                    ),
                    pw.Text(
                      _formatHours(summaryData['total_time'] ?? 0.0, langProvider),
                      style: pw.TextStyle(font: fontBold)
                    ),
                  ],
                ),
              ),

              // Other work hours (right below total, with indentation)
              ..._buildOtherWorkHoursSection(font, fontBold, summaryData, langProvider),

              pw.SizedBox(height: 20),

              // Regular work time row (before OB section)
              pw.Text(
                t('regular_time'),
                style: pw.TextStyle(font: fontBold, fontSize: 14),
              ),
              pw.SizedBox(height: 10),
              _buildSummaryRow(font, t('regular_time'), summaryData['regular_time'] ?? 0.0, langProvider),

              pw.SizedBox(height: 20),

              // Pay type breakdown
              pw.Text(
                t('overtime_categories'),
                style: pw.TextStyle(font: fontBold, fontSize: 14),
              ),
              pw.SizedBox(height: 10),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('${t('ob1_time')}: ', style: pw.TextStyle(font: font)),
                    pw.Text(_formatHours(summaryData['ob1_time'] ?? 0.0, langProvider), style: pw.TextStyle(font: font)),
                  ],
                ),
              ),
              _buildSummaryRow(font, t('ob2_time'), summaryData['ob2_time'] ?? 0.0, langProvider),
              _buildSummaryRow(font, t('ob3_time'), summaryData['ob3_time'] ?? 0.0, langProvider),
            ],
          );
        },
      ),
    );

    // Process work times for the detailed list
    if (summaryData.containsKey('work_times') && summaryData['work_times'] is List) {
      // Group work times by date
      final Map<String, List<Map<String, dynamic>>> groupedWorkTimes = {};
      
      for (final workTime in summaryData['work_times']) {
        try {
          // Skip if missing required fields
          if (workTime['clock_in'] == null || workTime['clock_out'] == null) continue;
          
          // Parse dates
          final clockIn = DateTime.parse(workTime['clock_in'].toString());
          
          // Format date for grouping
          final dateKey = DateFormat('yyyy-MM-dd').format(clockIn);
          
          if (!groupedWorkTimes.containsKey(dateKey)) {
            groupedWorkTimes[dateKey] = [];
          }
          
          groupedWorkTimes[dateKey]!.add(workTime);
        } catch (e) {
          _logger.severe('Error processing work time: $e, Record: $workTime');
        }
      }
      
      // Get sorted dates
      final sortedDates = groupedWorkTimes.keys.toList()..sort();
      
      // Add detailed work times pages
      for (int i = 0; i < sortedDates.length; i += 5) { // Show 5 dates per page
        final pageStartIndex = i;
        final pageEndIndex = (i + 5 < sortedDates.length) ? i + 5 : sortedDates.length;
        final pageDates = sortedDates.sublist(pageStartIndex, pageEndIndex);
        
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            build: (pw.Context context) {
              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Detailed Work Time Entries',
                    style: pw.TextStyle(font: fontBold, fontSize: 18),
                  ),
                  pw.SizedBox(height: 10),
                  
                  pw.Expanded(
                    child: pw.ListView(
                      children: pageDates.map((dateKey) {
                        final entries = groupedWorkTimes[dateKey]!;
                        
                        return pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Container(
                              width: double.infinity,
                              padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                              decoration: pw.BoxDecoration(
                                color: PdfColors.grey300,
                                borderRadius: pw.BorderRadius.circular(4),
                              ),
                              child: pw.Text(
                                dateKey,
                                style: pw.TextStyle(font: fontBold),
                              ),
                            ),
                            pw.SizedBox(height: 5),
                            
                            ...entries.map((entry) {
                              final clockIn = DateTime.parse(entry['clock_in'].toString());
                              final clockOut = DateTime.parse(entry['clock_out'].toString());
                              
                              // Calculate duration
                              final duration = clockOut.difference(clockIn);
                              final hours = duration.inMinutes / 60;
                              
                              final workType = entry['type_of_worktime'] ?? 'regular';
                              final payType = entry['pay_type'] ?? 'Regular';
                              
                              return pw.Container(
                                margin: const pw.EdgeInsets.only(bottom: 8),
                                padding: const pw.EdgeInsets.all(10),
                                decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: PdfColors.grey300),
                                  borderRadius: pw.BorderRadius.circular(4),
                                ),
                                child: pw.Column(
                                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                                  children: [
                                    pw.Row(
                                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                                      children: [
                                        pw.Text(
                                          '${DateFormat('HH:mm').format(clockIn)} - ${DateFormat('HH:mm').format(clockOut)}',
                                          style: pw.TextStyle(font: font),
                                        ),
                                        pw.Text(
                                          _formatHours(hours, langProvider),
                                          style: pw.TextStyle(font: fontBold),
                                        ),
                                      ],
                                    ),
                                    pw.SizedBox(height: 5),
                                    pw.Row(
                                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                                      children: [
                                        pw.Text(
                                          'Type: ${_formatWorkType(workType.toString(), langProvider)}',
                                          style: pw.TextStyle(font: font, fontSize: 10),
                                        ),
                                        pw.Text(
                                          'Pay Type: $payType',
                                          style: pw.TextStyle(font: font, fontSize: 10),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                            pw.SizedBox(height: 10),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      }
    }
    
    // Save the PDF
    final directory = await getApplicationDocumentsDirectory();
    final path = '${directory.path}/work_time_report.pdf';
    final file = File(path);
    await file.writeAsBytes(await pdf.save());
    
    // Open the PDF
    OpenFile.open(path);
    
    // Notify user
    if (mounted) {
      final langProvider = Provider.of<LanguageProvider>(context, listen: false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(langProvider.getText('pdf_generated')),
          action: SnackBarAction(
            label: langProvider.getText('open'),
            onPressed: () {
              OpenFile.open(path);
            },
          ),
        ),
      );
    }
  }

  // Helper method for summary rows in PDF (add langProvider param)
  pw.Widget _buildSummaryRow(pw.Font font, String label, double hours, LanguageProvider langProvider) {
    if (hours <= 0) return pw.Container();
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '$label: ',
            style: pw.TextStyle(font: font)
          ),
          pw.Text(
            _formatHours(hours, langProvider),
            style: pw.TextStyle(font: font)
          ),
        ],
      ),
    );
  }

  // Helper method to build the indented other work hours section (add langProvider param)
  List<pw.Widget> _buildOtherWorkHoursSection(pw.Font font, pw.Font fontBold, Map<String, dynamic> summaryData, LanguageProvider langProvider) {
    final List<pw.Widget> widgets = [];
    final sickTime = summaryData['sick_time'] ?? 0.0;
    final vacationTime = summaryData['vacation_time'] ?? 0.0;
    final vabTime = summaryData['vab_time'] ?? 0.0;
    final vacationDaysCount = summaryData['vacation_days_count'] ?? 0;

    if (sickTime > 0 || vacationTime > 0 || vabTime > 0 || vacationDaysCount > 0) {
      widgets.add(pw.SizedBox(height: 5));
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(left: 20),
          child: pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey200,
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              children: [
                if (sickTime > 0)
                  _buildIndentedRow(font, langProvider.getText('sick_leave'), sickTime, langProvider),
                if (vacationTime > 0)
                  _buildIndentedRow(font, langProvider.getText('vacation'), vacationTime, langProvider),
                if (vabTime > 0)
                  _buildIndentedRow(font, langProvider.getText('vab_time'), vabTime, langProvider),
                if (vacationDaysCount > 0)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 2),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          '${langProvider.getText('vacation_days_count')}: ',
                          style: pw.TextStyle(font: font),
                        ),
                        pw.Text(
                          '$vacationDaysCount',
                          style: pw.TextStyle(font: font),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  pw.Widget _buildIndentedRow(pw.Font font, String label, double hours, LanguageProvider langProvider) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '$label: ',
            style: pw.TextStyle(font: font)
          ),
          pw.Text(
            _formatHours(hours, langProvider),
            style: pw.TextStyle(font: font)
          ),
        ],
      ),
    );
  }

  // Helper method to format hours (add langProvider param)
  String _formatHours(double hours, LanguageProvider langProvider) {
    final int wholeHours = hours.floor();
    final int minutes = ((hours - wholeHours) * 60).round();
    return '$wholeHours ${langProvider.getText('hours_and')} ${minutes.toString().padLeft(2, '0')} ${langProvider.getText('minutes')}';
  }

  // Helper method to format work type (add langProvider param)
  String _formatWorkType(String type, LanguageProvider langProvider) {
    switch (type) {
      case 'sick_leave':
        return langProvider.getText('work_type_sick');
      case 'vacation':
        return langProvider.getText('work_type_vacation');
      case 'vab':
        return langProvider.getText('work_type_vab');
      case 'regular':
        return langProvider.getText('work_type_regular');
      default:
        return langProvider.getText('work_type_unknown');
    }
  }

  // Custom date picker
  Future<void> _selectDate(BuildContext context, bool isStart) async {
    // Get theme provider
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final colors = themeProvider.colors;
    
    // Create a custom theme for the date picker
    final customTheme = ThemeData(
      colorScheme: ColorScheme(
        primary: colors['accent']!,
        primaryContainer: colors['accent']!.withValues(alpha: 0.7),
        secondary: colors['accent']!,
        secondaryContainer: colors['accent']!.withValues(alpha: 0.7),
        surface: colors['cardBackground']!,
        // Remove deprecated surfaceVariant and just use surface
        // surfaceVariant: colors['cardBackground']!,
        error: Colors.red,
        onPrimary: colors['textColor']!,
        onSecondary: colors['textColor']!,
        onSurface: colors['textColor']!,
        // Remove deprecated onSurfaceVariant too
        // onSurfaceVariant: colors['textColor']!,
        onError: Colors.white,
        brightness: themeProvider.isDarkMode ? Brightness.dark : Brightness.light,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors['cardBackground'],
        surfaceTintColor: colors['cardBackground'],
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors['accent'],
        ),
      ),
      textTheme: TextTheme(
        bodyMedium: TextStyle(color: colors['textColor']),
        titleMedium: TextStyle(color: colors['textColor']),
        titleSmall: TextStyle(color: colors['textColor']),
      ),
    );

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStart ? startDate : endDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
      builder: (context, child) {
        return Theme(
          data: customTheme,
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          startDate = picked;
          // Ensure endDate is not before startDate
          if (endDate.isBefore(startDate)) {
            endDate = startDate;
          }
        } else {
          endDate = picked;
        }
      });
    }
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
      backgroundColor: colors['background'],  // Add explicit background color for Scaffold
      appBar: AppHeader(
        companyName: langProvider.getText('admin_panel'),
        userName: langProvider.getText('generate_pdf'),
        onLogout: _logout,
        actions: [
          // Schedule button has been moved to the floating action button column
        ],
      ),
      body: isLoading
          ? Center(child: CircularProgressIndicator(color: colors['accent']))  // Set loader color
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Center(
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: isWideScreen ? 700 : double.infinity,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Instructions
                      Container(
                        padding: const EdgeInsets.all(16.0),
                        decoration: BoxDecoration(
                          color: colors['accent']!.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: colors['accent'],
                                  size: 24,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  langProvider.getText('generate_report'),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: colors['textColor'],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              langProvider.getText('pdf_instructions'),
                              style: TextStyle(
                                fontSize: 14,
                                color: colors['textColor'],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Worker selection
                      Text(
                        langProvider.getText('select_worker_label'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colors['textColor'],
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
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
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                                                    fillColor: colors['cardBackground'], // Replace background with cardBackground
                                                    contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                                                    border: OutlineInputBorder(
                                                      borderRadius: BorderRadius.circular(8),
                                                      borderSide: BorderSide(color: colors['accent']!, width: 1),
                                                    ),
                                                    hintStyle: TextStyle(color: colors['textColor']!.withValues(alpha: 0.5)),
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
                                                        ...localFiltered.map((user) => ListTile(
                                                          title: Text(
                                                            '${user['first_name']} ${user['last_name']}',
                                                            style: TextStyle(color: colors['textColor']),
                                                          ),
                                                          onTap: () {
                                                            Navigator.of(context).pop();
                                                            setState(() {
                                                              selectedUserId = user['id'] as int;
                                                              selectedUserName = '${user['first_name']} ${user['last_name']}';
                                                            });
                                                          },
                                                          selected: selectedUserId == user['id'],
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
                            color: colors['cardBackground'],
                            border: Border.all(
                              color: colors['accent']!.withValues(alpha: 0.5),
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  selectedUserName ?? langProvider.getText('select_worker_hint'),
                                  style: TextStyle(
                                    color: selectedUserName != null
                                        ? colors['textColor']
                                        : colors['textColor']!.withValues(alpha: 0.7),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(Icons.arrow_drop_down, color: colors['textColor']),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Date range selection
                      Text(
                        langProvider.getText('select_date_range'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colors['textColor'],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Start date picker
                      InkWell(
                        onTap: () => _selectDate(context, true),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colors['accent']!.withValues(alpha: 0.5),
                            ),
                            color: colors['cardBackground'],
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.calendar_today,
                                color: colors['accent'],
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    langProvider.getText('start_date'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: colors['textColor']!.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  Text(
                                    DateFormat('yyyy-MM-dd').format(startDate),
                                    style: TextStyle(
                                      fontSize: 16,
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

                      const SizedBox(height: 16),

                      // End date picker
                      InkWell(
                        onTap: () => _selectDate(context, false),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colors['accent']!.withValues(alpha: 0.5),
                            ),
                            color: colors['cardBackground'],
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.calendar_today,
                                color: colors['accent'],
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    langProvider.getText('end_date'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: colors['textColor']!.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  Text(
                                    DateFormat('yyyy-MM-dd').format(endDate),
                                    style: TextStyle(
                                      fontSize: 16,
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

                      const SizedBox(height: 32),

                      // Generate button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _generatePdf,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: colors['accent'],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.picture_as_pdf,
                                color: colors['textColor'],  // Explicitly set icon color
                              ),
                              const SizedBox(width: 8),
                              Text(
                                langProvider.getText('generate_pdf_button'),
                                style: TextStyle(
                                  fontSize: 16, 
                                  fontWeight: FontWeight.bold,
                                  color: colors['textColor'],  // Explicitly set text color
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
    );
  }

}
