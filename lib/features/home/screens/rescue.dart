import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/rescue_controller.dart';
import '../controllers/rescue_controller_factory.dart';
import '../widgets/active_rescue_widget.dart';
import '../widgets/rescue_safe_widget.dart';

class RescuePage extends StatefulWidget {
  const RescuePage({super.key, this.controller, this.onNavigateToComms});

  final RescueController? controller;
  final VoidCallback? onNavigateToComms;

  @override
  State<RescuePage> createState() => _RescuePageState();
}

class _RescuePageState extends State<RescuePage> with WidgetsBindingObserver {
  late final RescueController _controller;
  late final bool _ownsController;
  bool _hasNavigatedToComms = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = widget.controller ?? _createRescueController();
    _ownsController = widget.controller == null;
    _controller.addListener(_refresh);
    _controller.addListener(_handleRescueActiveChanged);
    unawaited(_controller.initialize());
  }

  RescueController _createRescueController() {
    return createRescueController();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_refresh);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.onAppResumed());
    }
  }

  void _handleRescueActiveChanged() {
    if (_controller.isRescueActive && !_hasNavigatedToComms) {
      _hasNavigatedToComms = true;

      if (mounted) {
        widget.onNavigateToComms?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorMessage = _controller.errorMessage;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5FA),
      body: SafeArea(
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  const _RescueTitle(),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      errorMessage,
                      style: const TextStyle(
                        color: Color(0xFFB3261E),
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _controller.isRescueActive
                      ? ActiveRescueWidget(controller: _controller)
                      : RescueSafeWidget(
                          isSendingSos: _controller.isRequestingRescue,
                          onManualSos: () =>
                              unawaited(_controller.triggerManualSos()),
                        ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RescueTitle extends StatelessWidget {
  const _RescueTitle();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Rescue',
      style: TextStyle(
        color: Colors.black,
        fontSize: 32,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
