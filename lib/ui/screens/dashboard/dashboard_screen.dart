import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/app_config.dart';
import '../../widgets/common.dart';
import '../analytics/analytics_screen.dart';
import '../auth/change_password_screen.dart';
import '../exams/exam_list_screen.dart';
import '../lab/lab_monitor_screen.dart';
import '../settings/server_settings_screen.dart';
import '../students/students_screen.dart';

/// The four things a teacher actually does, as top-level destinations.
///
/// The old home screen mixed two menu cards with a student list and pushed
/// everything else off into nested routes, so the lab monitor and the exam
/// manager were three taps deep.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.api});

  final Api api;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _index = 0;

  static const _destinations = [
    _Destination('Students', Icons.people_outline, Icons.people),
    _Destination('Exams', Icons.description_outlined, Icons.description),
    _Destination('Lab', Icons.developer_board, Icons.developer_board),
    _Destination('Insights', Icons.insights_outlined, Icons.insights),
  ];

  Widget _page(int index) {
    return switch (index) {
      0 => StudentsScreen(api: widget.api),
      1 => ExamListScreen(api: widget.api),
      2 => LabMonitorScreen(api: widget.api),
      _ => AnalyticsScreen(api: widget.api),
    };
  }

  Future<void> _logout() async {
    final confirmed = await confirm(
      context,
      title: 'Sign out?',
      message: 'You will need your username and password to sign back in.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (confirmed) await widget.api.logout();
  }

  @override
  Widget build(BuildContext context) {
    // A nav rail on a tablet or desktop window, a bottom bar on a phone.
    final wide = isWide(context);

    final body = Row(
      children: [
        if (wide)
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: NavigationRailLabelType.all,
            backgroundColor: surfaceColor,
            indicatorColor: accentColor.withValues(alpha: 0.18),
            selectedIconTheme: const IconThemeData(color: accentColor),
            unselectedIconTheme: const IconThemeData(color: whiteColor2),
            selectedLabelTextStyle: const TextStyle(
              color: accentColor,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            unselectedLabelTextStyle:
                const TextStyle(color: whiteColor2, fontSize: 12),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: Insets.md),
              child: Column(
                children: [
                  const Icon(Icons.admin_panel_settings, color: accentColor, size: 28),
                  const SizedBox(height: Insets.sm),
                  IconButton(
                    tooltip: 'Account',
                    icon: const Icon(Icons.more_horiz, color: whiteColor2),
                    onPressed: _showAccountSheet,
                  ),
                ],
              ),
            ),
            destinations: [
              for (final destination in _destinations)
                NavigationRailDestination(
                  icon: Icon(destination.icon),
                  selectedIcon: Icon(destination.selectedIcon),
                  label: Text(destination.label),
                ),
            ],
          ),
        Expanded(child: _page(_index)),
      ],
    );

    return Scaffold(
      body: SafeArea(child: body),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              backgroundColor: surfaceColor,
              indicatorColor: accentColor.withValues(alpha: 0.18),
              destinations: [
                for (final destination in _destinations)
                  NavigationDestination(
                    icon: Icon(destination.icon, color: whiteColor2),
                    selectedIcon: Icon(destination.selectedIcon, color: accentColor),
                    label: destination.label,
                  ),
              ],
            ),
      floatingActionButton: wide ? null : null,
      appBar: wide
          ? null
          : AppBar(
              centerTitle: false,
              titleSpacing: Insets.md,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _destinations[_index].label,
                    style: const TextStyle(
                      color: whiteColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    widget.api.displayName,
                    style: const TextStyle(color: whiteColor2, fontSize: 12),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Account',
                  icon: const Icon(Icons.account_circle_outlined),
                  onPressed: _showAccountSheet,
                ),
              ],
            ),
    );
  }

  void _showAccountSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: surfaceHighColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Corners.lg)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(Insets.md),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: accentColor,
                    child: Icon(Icons.person, color: backgroundColor),
                  ),
                  const SizedBox(width: Insets.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.api.displayName,
                          style: const TextStyle(
                            color: whiteColor,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '@${widget.api.user?['username'] ?? ''}',
                          style: const TextStyle(color: whiteColor2, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('Change password'),
              onTap: () {
                Navigator.pop(sheetContext);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChangePasswordScreen(api: widget.api),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: const Text('Server settings'),
              subtitle: Text(
                AppConfig.serverUrl,
                style: const TextStyle(color: whiteColor2, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ServerSettingsScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: redColor),
              title: const Text('Sign out', style: TextStyle(color: redColor)),
              onTap: () {
                Navigator.pop(sheetContext);
                _logout();
              },
            ),
            const SizedBox(height: Insets.sm),
          ],
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
