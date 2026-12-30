import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/theme_provider.dart';
import '../widgets/app_header.dart';
import 'login_page.dart';

class TechStackPage extends StatelessWidget {
  const TechStackPage({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;

    return Scaffold(
      appBar: AppHeader(
        companyName: 'Tech Stack',
        onLogout: () {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LoginPage()),
          );
        },
        actions: [],
        showLogoutButton: false,
      ),
      body: Container(
        color: colors['background'],
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Page Header
                  Row(
                    children: [
                      Icon(
                        Icons.code,
                        color: colors['accent'],
                        size: 48,
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Technology Stack',
                            style: TextStyle(
                              color: colors['textColor'],
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Built with modern technologies',
                            style: TextStyle(
                              color: colors['textColor']!.withValues(alpha: 0.7),
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),

                  // Frontend Section
                  _buildTechSection(
                    title: 'Frontend',
                    icon: Icons.smartphone,
                    technologies: [
                      {'name': 'Flutter SDK 3.6.2', 'description': 'Google\'s cross-platform UI toolkit for building beautiful, natively compiled applications'},
                      {'name': 'Dart', 'description': 'Fast, productive programming language optimized for client-side development'},
                      {'name': 'Material Design', 'description': 'Modern design system with beautiful components and animations'},
                      {'name': 'Google Fonts', 'description': 'Professional typography with 1,000+ font families'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // State Management & Architecture
                  _buildTechSection(
                    title: 'State Management & Architecture',
                    icon: Icons.settings_suggest,
                    technologies: [
                      {'name': 'Provider', 'description': 'Recommended state management solution - simple, scalable, and testable'},
                      {'name': 'Shared Preferences', 'description': 'Persistent key-value storage for user settings and preferences'},
                      {'name': 'Logging', 'description': 'Structured logging system for debugging and monitoring'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // Backend & Data
                  _buildTechSection(
                    title: 'Backend & Database',
                    icon: Icons.dns,
                    technologies: [
                      {'name': 'Python Flask 3.1.0', 'description': 'Lightweight and powerful web framework with RESTful API'},
                      {'name': 'SQLAlchemy 2.0.38', 'description': 'Professional ORM for database operations and migrations'},
                      {'name': 'MySQL + PyMySQL', 'description': 'Reliable relational database with Python connector'},
                      {'name': 'JWT Authentication', 'description': 'Secure token-based authentication with Flask-Login'},
                      {'name': 'Bcrypt', 'description': 'Industry-standard password hashing for security'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // HTTP & Networking
                  _buildTechSection(
                    title: 'Networking & API',
                    icon: Icons.cloud_sync,
                    technologies: [
                      {'name': 'HTTP 0.13.4', 'description': 'Robust HTTP client for RESTful API communication'},
                      {'name': 'Flask-CORS', 'description': 'Cross-Origin Resource Sharing support for web apps'},
                      {'name': 'ProxyFix Middleware', 'description': 'Nginx reverse proxy support for production deployment'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // Document Generation
                  _buildTechSection(
                    title: 'Document Generation & Storage',
                    icon: Icons.picture_as_pdf,
                    technologies: [
                      {'name': 'PDF 3.8.4', 'description': 'Professional PDF document generation library'},
                      {'name': 'Printing 5.9.3', 'description': 'Print and preview PDF documents across platforms'},
                      {'name': 'Path Provider', 'description': 'File system access for saving and managing documents'},
                      {'name': 'Open File', 'description': 'Launch generated documents with system default apps'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // UI Components
                  _buildTechSection(
                    title: 'UI Components & Tools',
                    icon: Icons.widgets,
                    technologies: [
                      {'name': 'Custom Widgets', 'description': 'Reusable components for consistent design system'},
                      {'name': 'Responsive Layout', 'description': 'Adaptive UI that works on mobile, tablet, and desktop'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // Deployment & Infrastructure
                  _buildTechSection(
                    title: 'Deployment & Infrastructure',
                    icon: Icons.cloud_upload,
                    technologies: [
                      {'name': 'Nginx', 'description': 'High-performance reverse proxy and load balancer'},
                      {'name': 'Waitress WSGI', 'description': 'Production-ready Python WSGI server'},
                      {'name': 'Docker', 'description': 'Containerization for consistent deployment environments'},
                      {'name': 'SSL/TLS', 'description': 'Secure HTTPS encryption for all communications'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 32),

                  // Key Features
                  _buildTechSection(
                    title: 'Key Features',
                    icon: Icons.star,
                    technologies: [
                      {'name': 'Multi-language Support', 'description': 'Swedish and English localization with dynamic language switching'},
                      {'name': 'Role-based Access Control', 'description': 'Worker, Admin, and Superadmin roles with granular permissions'},
                      {'name': 'Real-time Clock In/Out', 'description': 'Live work time tracking with automatic calculations'},
                      {'name': 'Schedule Management', 'description': 'Comprehensive work schedule and shift planning'},
                      {'name': 'Vacation Tracking', 'description': 'Automatic vacation day calculations per Swedish labor law'},
                      {'name': 'PDF Reports', 'description': 'Professional time sheets and summaries for payroll'},
                      {'name': 'Company Management', 'description': 'Multi-tenant system with trial periods and limits'},
                      {'name': 'Rate Limiting', 'description': 'Login attempt tracking and IP-based security'},
                    ],
                    colors: colors,
                  ),

                  const SizedBox(height: 40),

                  // Back Button
                  Center(
                    child: SizedBox(
                      width: 200,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Back'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors['accent'],
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTechSection({
    required String title,
    required IconData icon,
    required List<Map<String, String>> technologies,
    required Map<String, Color?> colors,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors['accent']!.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: colors['accent'], size: 28),
            ),
            const SizedBox(width: 16),
            Text(
              title,
              style: TextStyle(
                color: colors['accent'],
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Technology Cards
        ...technologies.map((tech) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors['cardBackground'],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors['accent']!.withValues(alpha: 0.2),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: colors['accent']!.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: colors['accent'],
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tech['name']!,
                      style: TextStyle(
                        color: colors['textColor'],
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tech['description']!,
                      style: TextStyle(
                        color: colors['textColor']!.withValues(alpha: 0.75),
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )).toList(),
      ],
    );
  }
}
