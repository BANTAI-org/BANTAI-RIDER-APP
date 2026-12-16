import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/rescue_controller.dart';
import '../controllers/rescue_controller_factory.dart';
import '../controllers/scan_controller.dart';
import 'profile.dart';
import '../widgets/floating_navigation_bar.dart';
import 'comms.dart';
import 'ride.dart';
import 'rescue.dart';
import 'scan.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ScanController _scanController;
  late final RescueController _rescueController;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _scanController = ScanController();
    _rescueController = createRescueController();
  }

  @override
  void dispose() {
    _scanController.dispose();
    _rescueController.dispose();
    super.dispose();
  }

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        systemNavigationBarColor: Color(0xFFF5F5FA),
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5FA),
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            RidePage(
              scanController: _scanController,
              rescueController: _rescueController,
            ),
            RescuePage(controller: _rescueController),
            ScanPage(controller: _scanController),
            const CommsPage(),
            const ProfilePage(),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 8),
          child: FloatingNavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _selectDestination,
          ),
        ),
      ),
    );
  }
}
