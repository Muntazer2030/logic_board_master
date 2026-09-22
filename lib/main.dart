import 'dart:async';

import 'package:flutter/material.dart';

import 'const/colors.dart';
import 'services/api.dart';
import 'services/api_service.dart';
import 'services/app_config.dart';
import 'services/lab_discovery.dart';
import 'ui/screens/auth/login_screen.dart';
import 'ui/screens/dashboard/dashboard_screen.dart';
import 'ui/widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load();
  // Not awaited: finding the lab host must never hold up the first frame.
  unawaited(LabDiscovery.autoConfigure());
  runApp(const BoardMasterApp());
}

class BoardMasterApp extends StatefulWidget {
  const BoardMasterApp({super.key});

  @override
  State<BoardMasterApp> createState() => _BoardMasterAppState();
}

class _BoardMasterAppState extends State<BoardMasterApp> {
  final Api api = Api();

  @override
  void initState() {
    super.initState();
    ApiService.onUnauthorized = () {
      if (api.isLoggedIn) api.logout();
    };
  }

  @override
  void dispose() {
    ApiService.onUnauthorized = null;
    api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BoardMaster',
      theme: buildDarkTheme(),
      debugShowCheckedModeBanner: false,
      home: RootGate(api: api),
    );
  }
}

class RootGate extends StatefulWidget {
  const RootGate({super.key, required this.api});

  final Api api;

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    widget.api.addListener(_onSessionChanged);
    _restore();
  }

  @override
  void dispose() {
    widget.api.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _restore() async {
    await widget.api.tryAutoLogin();
    if (mounted) setState(() => _restoring = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(body: LoadingState(message: 'Restoring your session...'));
    }
    if (!widget.api.isLoggedIn) {
      return LoginScreen(api: widget.api);
    }
    return DashboardScreen(api: widget.api);
  }
}
