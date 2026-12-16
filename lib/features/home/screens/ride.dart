import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/auth_token_storage.dart';
import '../../../data/datasources/rider_remote_data_source.dart';
import '../../../data/repositories/sos_repository_impl.dart';
import '../../../data/services/pi_recording_service.dart';
import '../controllers/rescue_controller.dart';
import '../controllers/rescue_controller_factory.dart';
import '../controllers/ride_controller.dart';
import '../controllers/scan_controller.dart';
import '../widgets/live_sos_widget.dart';
import '../widgets/live_telemetry_widget.dart';
import '../widgets/nearby_drivers_widget.dart';
import '../widgets/ride_session_widget.dart';

class RidePage extends StatefulWidget {
  const RidePage({
    super.key,
    this._controller,
    this.scanController,
    this.rescueController,
  });

  final RideController? _controller;
  final ScanController? scanController;
  final RescueController? rescueController;

  @override
  State<RidePage> createState() => _RidePageState();
}

class _RidePageState extends State<RidePage> {
  late final RideController _controller;
  late final bool _ownsController;
  late final ScanController _scanController;
  late final bool _ownsScanController;
  late final RescueController _rescueController;
  late final bool _ownsRescueController;

  @override
  void initState() {
    super.initState();
    _scanController = widget.scanController ?? ScanController();
    _ownsScanController = widget.scanController == null;
    _rescueController = widget.rescueController ?? createRescueController();
    _ownsRescueController = widget.rescueController == null;
    if (widget._controller != null) {
      _controller = widget._controller!;
    } else {
      final tokenStorage = AuthTokenStorage();
      _controller = RideController(
        SosRepositoryImpl(
          RiderRemoteDataSource(ApiClient(tokenStorage: tokenStorage)),
        ),
        piRecordingService: PiRecordingService(
          tokenStorage: tokenStorage,
          baseUrlCandidatesProvider: () => [
            if (_scanController.piStreamUrl != null)
              _scanController.piStreamUrl!,
            ..._scanController.piStreamCandidates,
          ],
          deviceIdProvider: () => _scanController.scannedPiIdentity?.deviceId,
        ),
      );
    }
    _ownsController = widget._controller == null;
    _controller.addListener(_refresh);
    _rescueController.addListener(_refresh);
    _scanController.addListener(_refresh);
    _scanController.startPiHealthChecks();
    unawaited(_controller.loadRideDashboard());
    if (_ownsRescueController) unawaited(_rescueController.initialize());
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    _rescueController.removeListener(_refresh);
    _scanController.removeListener(_refresh);
    if (_ownsController) {
      _controller.dispose();
    }
    if (_ownsRescueController) _rescueController.dispose();
    if (_ownsScanController) _scanController.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  Widget _buildRideOverview() {
    final isLive = _controller.isSessionLive;
    final hasError = _controller.dashboardError != null;
    final isLoading = _controller.isLoading;
    final color = isLive
        ? const Color(0xFF72D58A)
        : hasError
        ? const Color(0xFFF3B45B)
        : const Color(0xFFFF646B);
    final title = isLoading
        ? 'Checking your ride status'
        : hasError
        ? 'Shift status unavailable'
        : isLive
        ? 'You’re on the road'
        : 'Ready when you are';
    final message = isLoading
        ? 'Syncing your shift and device readiness.'
        : hasError
        ? 'Refresh the dashboard to check your current session.'
        : isLive
        ? 'Session ends in ${_controller.sessionCountdown}. Your live stats are below.'
        : 'Choose a session duration below to start tracking your ride.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF28262B), Color(0xFF17171A)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              isLoading
                  ? Icons.sync_rounded
                  : isLive
                  ? Icons.route_rounded
                  : hasError
                  ? Icons.sync_problem_rounded
                  : Icons.two_wheeler_rounded,
              color: color,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isLive ? 'SESSION ACTIVE' : 'RIDE STATUS',
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: Color(0xFFC5C2C7),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetry() {
    final isSessionLive = _controller.isSessionLive;
    final hasSessionStats =
        _controller.sessionDuration.isNotEmpty ||
        _controller.distanceTravelled.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiveTelemetryWidget(
          duration: !isSessionLive || _controller.sessionDuration.isEmpty
              ? '—'
              : _controller.sessionDuration,
          distance: !isSessionLive || _controller.distanceTravelled.isEmpty
              ? '—'
              : _controller.distanceTravelled,
          clips: '—',
        ),
        const SizedBox(height: 8),
        _AvailabilityNote(
          message: !isSessionLive
              ? 'Start a session to begin live GPS and duration tracking.'
              : _controller.telemetryError ??
                    (hasSessionStats
                        ? 'Session clip totals are not available from the Pi yet.'
                        : 'Waiting for the first GPS update. Session clip totals are not available yet.'),
        ),
      ],
    );
  }

  Widget _buildNearbyHelp() {
    final hasData =
        _controller.nearbyHelpCount.isNotEmpty ||
        _controller.nearbyHelpDistance.isNotEmpty ||
        _controller.nearestRider.isNotEmpty ||
        _controller.nearbyService.isNotEmpty;
    if (!hasData) {
      return const _NearbyActivityPlaceholder();
    }
    return NearbyHelpCard(
      count: _controller.nearbyHelpCount,
      distance: _controller.nearbyHelpDistance,
      nearestRider: _controller.nearestRider,
      service: _controller.nearbyService,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5FA),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _controller.refreshDashboard,
          color: const Color(0xFFE60012),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    const _RideTitle(),
                    const SizedBox(height: 20),
                    if (_controller.isLoading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          color: Color(0xFFE60012),
                          backgroundColor: Color(0x1AE60012),
                        ),
                      ),
                    if (_controller.dashboardError != null) ...[
                      _DashboardErrorCard(
                        message: _controller.dashboardError!,
                        onRetry: _controller.refreshDashboard,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_controller.recordingError != null) ...[
                      _DashboardErrorCard(
                        message: _controller.recordingError!,
                        onRetry: _controller.refreshDashboard,
                      ),
                      const SizedBox(height: 12),
                    ],
                    _buildRideOverview(),
                    const SizedBox(height: 14),
                    RideSessionWidget(controller: _controller),
                    if (_controller.sessionError != null) ...[
                      const SizedBox(height: 8),
                      _AvailabilityNote(
                        message: _controller.sessionError!,
                        isError: true,
                      ),
                    ],
                    const SizedBox(height: 20),
                    LiveSosWidget(
                      isSosActive: _rescueController.isRescueActive,
                      isSosSending: _rescueController.isRequestingRescue,
                      sosError: _rescueController.errorMessage,
                      isPiChecking: _scanController.isPiChecking,
                      piHealth: _scanController.piHealth,
                      isPiOnline: _scanController.isPiOnline,
                      onManualSos: _rescueController.isRescueActive
                          ? _rescueController.clearRescue
                          : _rescueController.triggerManualSos,
                    ),
                    const SizedBox(height: 21),
                    _buildTelemetry(),
                    const SizedBox(height: 20),
                    _buildNearbyHelp(),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvailabilityNote extends StatelessWidget {
  const _AvailabilityNote({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Text(
        message,
        style: TextStyle(
          color: isError
              ? const Color(0xFFE60012)
              : const Color(0xFF85858B),
          fontSize: 12,
        ),
      ),
    );
  }
}

class _DashboardErrorCard extends StatelessWidget {
  const _DashboardErrorCard({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF1F1),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFE60012), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Color(0xFF8F1019),
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ),
            TextButton(onPressed: () => onRetry(), child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _NearbyActivityPlaceholder extends StatelessWidget {
  const _NearbyActivityPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 1,
      shadowColor: const Color(0x14000000),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF0F0),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.near_me_outlined,
                    color: Color(0xFFE60012),
                  ),
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nearby rider activity',
                        style: TextStyle(
                          color: Color(0xFF242429),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Live support overview',
                        style: TextStyle(
                          color: Color(0xFF85858B),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'STANDBY',
                    style: TextStyle(
                      color: Color(0xFF777880),
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Expanded(
                  child: _NearbyMetricPlaceholder(
                    label: 'Riders nearby',
                    icon: Icons.people_outline,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: _NearbyMetricPlaceholder(
                    label: 'Nearest rider',
                    icon: Icons.location_searching,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Nearby rider updates will appear here when available.',
              style: TextStyle(
                color: Color(0xFF85858B),
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NearbyMetricPlaceholder extends StatelessWidget {
  const _NearbyMetricPlaceholder({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F9),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: const Color(0xFF8A8B92)),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '—',
                  style: TextStyle(
                    color: Color(0xFF34343A),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF85858B),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RideTitle extends StatelessWidget {
  const _RideTitle();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ride',
          style: TextStyle(
            color: Colors.black,
            fontSize: 37,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: 3),
        Text(
          'Your shift, safety tools and ride insights.',
          style: TextStyle(color: Color(0xFF85858B), fontSize: 13),
        ),
      ],
    );
  }
}
