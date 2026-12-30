class ApiConstants {
  // Override per build: flutter run --dart-define=API_BASE_URL=https://example.com
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:5002',
  );

  static const String login = '$baseUrl/api/login';
  static const String register = '$baseUrl/api/register';

  // Trial registration endpoints
  static const String trialCompany = '$baseUrl/api/companies/trial';
  static const String registerAdmin = '$baseUrl/api/register-admin';

  // New endpoints for admin_page.dart
  static const String users = '$baseUrl/api/users';
  static const String addUser = '$baseUrl/api/users';
  static String userById(int userId) => '$baseUrl/api/users/$userId';
  static String companyById(String companyId) => '$baseUrl/api/companies/$companyId';
  static const String userMe = '$baseUrl/api/users/me';

  // Added endpoints for work schedules and years
  static String workSchedules({String? userId, int? year}) {
    if (userId != null && year != null) {
      return '$baseUrl/api/work_schedules?user_id=$userId&year=$year';
    } else if (userId != null) {
      return '$baseUrl/api/work_schedules?user_id=$userId';
    } else if (year != null) {
      return '$baseUrl/api/work_schedules?year=$year';
    }
    return '$baseUrl/api/work_schedules';
  }
  static String workScheduleByDate(String userId, String date) => '$baseUrl/api/work_schedules/$userId/$date';
  static String remainingVacationDays(String userId, String year) => '$baseUrl/api/users/$userId/remaining_vacation_days?year=$year';
  static String years = '$baseUrl/api/years';
  static String yearDetails(int yearId) => '$baseUrl/api/years/$yearId';

  // --- Superadmin/company management endpoints ---
  static const String companies = '$baseUrl/api/companies';
  static String deleteCompany(String companyId) => '$baseUrl/api/companies/$companyId';
  static String companyUsers(String companyId) => '$baseUrl/api/users?company_id=$companyId';
  static String companyWorkers(String companyId) => '$baseUrl/api/workers?company_id=$companyId';
  static String companyWorkerLimit(String companyId) => '$baseUrl/api/companies/$companyId/worker_limit';
  static String userRole(int userId) => '$baseUrl/api/users/$userId/role';
  static String updateUser(int userId) => '$baseUrl/api/users/$userId';

  // --- Worker/WorkTimes endpoints ---
  static String workTimes({required String userId, String? year, String? month}) {
    String url = '$baseUrl/api/work_times?user_id=$userId';
    if (year != null) url += '&year=$year';
    if (month != null) url += '&month=$month';
    return url;
  }
  static String workTimeById(String workTimeId) => '$baseUrl/api/work_times/$workTimeId';
  static String workTimesSummary({String? year, String? month, String? userId}) {
    String url = '$baseUrl/api/work_times/summary';
    List<String> params = [];
    if (year != null) params.add('year=$year');
    if (month != null) params.add('month=$month');
    if (userId != null) params.add('user_id=$userId');
    if (params.isNotEmpty) url += '?${params.join('&')}';
    return url;
  }
  static String vacationDays(String userId, String year) => '$baseUrl/api/users/$userId/vacation_days?year=$year';
  static String monthlyVacationDays(String userId, String year, String month) => '$baseUrl/api/work_times/vacation_days?user_id=$userId&year=$year&month=$month';
}
