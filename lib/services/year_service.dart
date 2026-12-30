import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../api_constants.dart';

// A service class that handles all year-related operations
class YearService {
  // Get all years
  Future<List<Map<String, dynamic>>> getYears() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    if (token == null) {
      throw Exception('No authentication token found');
    }

    final response = await http.get(
      Uri.parse(ApiConstants.years),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(json.decode(response.body));
    } else {
      throw Exception('Failed to load years: ${response.statusCode}');
    }
  }

  // Get holidays for a specific year
  Future<Map<String, dynamic>> getYearDetails(int yearId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    if (token == null) {
      throw Exception('No authentication token found');
    }

    final response = await http.get(
      Uri.parse(ApiConstants.yearDetails(yearId)),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body));
    } else {
      throw Exception('Failed to load year details: ${response.statusCode}');
    }
  }

  // Create a new year
  Future<Map<String, dynamic>> createYear(Map<String, dynamic> yearData) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    if (token == null) {
      throw Exception('No authentication token found');
    }

    final response = await http.post(
      Uri.parse(ApiConstants.years),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: json.encode(yearData),
    );

    if (response.statusCode == 201) {
      return Map<String, dynamic>.from(json.decode(response.body));
    } else {
      // Try to parse error message from response
      Map<String, dynamic> responseData = {};
      try {
        responseData = json.decode(response.body);
      } catch (e) {
        // Ignore parsing errors
      }

      final errorMessage = responseData['error'] ??
          'Failed to create year: ${response.statusCode}';
      throw Exception(errorMessage);
    }
  }

  // Update an existing year
  Future<Map<String, dynamic>> updateYear(
      int yearId, Map<String, dynamic> yearData) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    if (token == null) {
      throw Exception('No authentication token found');
    }

    final response = await http.put(
      Uri.parse(ApiConstants.yearDetails(yearId)),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: json.encode(yearData),
    );

    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body));
    } else {
      // Try to parse error message from response
      Map<String, dynamic> responseData = {};
      try {
        responseData = json.decode(response.body);
      } catch (e) {
        // Ignore parsing errors
      }

      final errorMessage = responseData['error'] ??
          'Failed to update year: ${response.statusCode}';
      throw Exception(errorMessage);
    }
  }

  // Helper method to transform holiday data to a more usable format
  // Returns a map of dates to holiday types
  Map<String, String> transformHolidaysToMap(List<dynamic> holidaysData) {
    final Map<String, String> holidays = {};

    for (var holiday in holidaysData) {
      // Get the date in YYYY-MM-DD format
      final dateStr = holiday['date'].toString().split('T')[0];
      holidays[dateStr] = holiday['type_code'];
    }

    return holidays;
  }
}
