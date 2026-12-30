import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api_constants.dart';
import '../language/language_provider.dart';
import '../theme/theme_provider.dart';

class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  final String companyName;
  final String userName;
  final VoidCallback onLogout;
  final double height;
  final List<Widget>? actions;
  final bool showLogoutButton;
  final String? logoPath; // <-- Add this line

  const AppHeader({
    super.key,
    required this.companyName,
    this.userName = '',
    required this.onLogout,
    this.height = kToolbarHeight,
    this.actions,
    this.showLogoutButton = true,
    this.logoPath, // <-- Add this line
  });

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final colors = themeProvider.colors;
    final langProvider = Provider.of<LanguageProvider>(context);

    final List<Widget> headerActions = [
      IconButton(
        icon: Icon(
          themeProvider.isDarkMode 
            ? Icons.wb_sunny_outlined
            : Icons.nightlight_round,
          color: colors['textColor'],
        ),
        onPressed: () {
          themeProvider.toggleTheme();
        },
        tooltip: 'Toggle Theme',
      ),
      // Only show logout button if showLogoutButton is true
      if (showLogoutButton)
        IconButton(
          icon: Icon(
            Icons.logout,
            color: colors['textColor'],
          ),
          onPressed: onLogout,
          tooltip: 'Logout',
        ),
    ];
    
    if (actions != null && actions!.isNotEmpty) {
      headerActions.insertAll(0, actions!);
    }

    // Compose a Row for the leading widget: back button (if present) + logo (if present)
    Widget? leadingWidget;
    final List<Widget> leadingRowChildren = [];

    // Find a back button in actions, remove it from actions, and put it in leading
    List<Widget> remainingActions = [];
    if (actions != null && actions!.isNotEmpty) {
      for (final w in actions!) {
        if (w is IconButton && (w.icon is Icon && (w.icon as Icon).icon == Icons.arrow_back)) {
          leadingRowChildren.add(w);
        } else {
          remainingActions.add(w);
        }
      }
    }

    if (logoPath != null && logoPath!.isNotEmpty) {
      leadingRowChildren.add(
        Expanded( // <-- Fix overflow by making logo take available space
          child: Container(
            padding: const EdgeInsets.all(6.0),
            child: Image.network(
              logoPath!.startsWith('http')
                ? logoPath!
                : '${ApiConstants.baseUrl}${logoPath!.startsWith('/') ? '' : '/'}${logoPath!}',
              height: 48,
              width: 48,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.image_not_supported,
                color: colors['textColor']!.withValues(alpha :0.4),
                size: 40,
              ),
            ),
          ),
        ),
      );
    }

    if (leadingRowChildren.isNotEmpty) {
      leadingWidget = SizedBox(
        width: 56, // Match AppBar leading width
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: leadingRowChildren,
        ),
      );
    } else {
      leadingWidget = null;
    }

    return AppBar(
      backgroundColor: colors['background'],
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: colors['border']!)),
      titleSpacing: 24,
      leading: leadingWidget,
      title: Text.rich(
        TextSpan(
          text: companyName,
          style: TextStyle(fontWeight: FontWeight.w600, color: colors['textColor']),
          children: [
            if (userName.isNotEmpty)
              TextSpan(
                text: '   $userName',
                style: TextStyle(fontWeight: FontWeight.w400, color: colors['muted']),
              ),
          ],
        ),
        style: const TextStyle(fontSize: 16),
        overflow: TextOverflow.ellipsis,
      ),
      centerTitle: false,
      actions: <Widget>[
        // Language toggle button
        IconButton(
          icon: Text(
            langProvider.currentLanguage.toUpperCase(),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: colors['textColor'],
            ),
          ),
          onPressed: () {
            Provider.of<LanguageProvider>(context, listen: false).toggleLanguage();
          },
          tooltip: 'Switch language',
        ),
        // ...existing actions...
        ...remainingActions,
        ...headerActions,
        const SizedBox(width: 8),
      ],
    );
  }

  @override
  Size get preferredSize => Size.fromHeight(height);
}
