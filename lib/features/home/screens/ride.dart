import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/auth_token_storage.dart';
import '../../../data/datasources/auth_remote_data_source.dart';
import '../../../data/datasources/rider_remote_data_source.dart';
import '../../../data/repositories/auth_repository_impl.dart';
import '../../../data/repositories/sos_repository_impl.dart';
import '../../../data/services/pi_recording_service.dart';
import '../controllers/ride_controller.dart';
import '../controllers/scan_controller.dart';
import '../widgets/live_sos_widget.dart';
import '../widgets/live_telemetry_widget.dart';
import '../widgets/nearby_drivers_widget.dart';
import '../widgets/ride_session_widget.dart';

class RidePage extends StatefulWidget {
  const RidePage({super.key, this._controller, this.scanController});

  final RideController? _controller;
  final ScanController? scanController;

  @override
  State<RidePage> createState() => _RidePageState();
}

class _RidePageState extends State<RidePage> {
  late final RideController _controller;
  late final bool _ownsController;
  late final ScanController _scanController;
  late final bool _ownsScanController;

  @override
  void initState() {
    super.initState();
    _scanController = widget.scanController ?? ScanController();
    _ownsScanController = widget.scanController == null;
    if (widget._controller != null) {
      _controller = widget._controller!;
    } else {
      final tokenStorage = AuthTokenStorage();
      final authRepository = AuthRepositoryImpl(
        AuthRemoteDataSource(ApiClient(tokenStorage: tokenStorage)),
        tokenStorage: tokenStorage,
      );
      _controller = RideController(
        SosRepositoryImpl(
          RiderRemoteDataSource(ApiClient(tokenStorage: tokenStorage)),
        ),
        piRecordingService: PiRecordingService(
          tokenStorage: tokenStorage,
          authRepository: authRepository,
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
    _scanController.addListener(_refresh);
    _scanController.startPiHealthChecks();
    unawaited(_controller.loadRideDashboard());
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    _scanController.removeListener(_refresh);
    if (_ownsController) {
      _controller.dispose();
    }
    if (_ownsScanController) _scanController.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  Widget _buildTelemetry() {
    if (!_controller.isSessionLive) {
      return const _EmptyStateCard(
        message: 'Start a session to see live duration and distance.',
      );
    }

    final hasSessionStats =
        _controller.sessionDuration.isNotEmpty ||
        _controller.distanceTravelled.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiveTelemetryWidget(
          duration: _controller.sessionDuration.isEmpty
              ? '—'
              : _controller.sessionDuration,
          distance: _controller.distanceTravelled.isEmpty
              ? '—'
              : _controller.distanceTravelled,
          clips: '—',
        ),
        const SizedBox(height: 8),
        _AvailabilityNote(
          message: _controller.telemetryError ??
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
      return const _EmptyStateCard(
        message: 'Nearby rider activity isn’t available yet.',
      );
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
                    LiveSosWidget(
                      isSosActive: _controller.isSosActive,
                      isSosSending: _controller.isSosSending,
                      sosError: _controller.sosError,
                      isPiChecking: _scanController.isPiChecking,
                      piHealth: _scanController.piHealth,
                      isPiOnline: _scanController.isPiOnline,
                      onManualSos: _controller.isSosActive
                          ? _controller.clearManualSos
                          : _controller.triggerManualSos,
                    ),
                    const SizedBox(height: 14),
                    RideSessionWidget(
                      controller: _controller,
                      onTap: _controller.endSession,
                    ),
                    const SizedBox(height: 21),
                    _buildTelemetry(),
                    const SizedBox(height: 20),
                    _buildNearbyHelp(),
                    const SizedBox(height: 20),
                    const _TodayLabel(),
                    const SizedBox(height: 9),
                    const _EmptyStateCard(
                      message: 'Ride history isn’t available yet.',
                    ),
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
  const _AvailabilityNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFF85858B), fontSize: 12),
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

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 1,
      shadowColor: const Color(0x14000000),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: Color(0xFF95969C), size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Color(0xFF85858B),
                  fontSize: 13,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RideTitle extends StatelessWidget {
  const _RideTitle();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Ride',
      style: TextStyle(
        color: Colors.black,
        fontSize: 37,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _TodayLabel extends StatelessWidget {
  const _TodayLabel();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 12),
      child: Text(
        'Today',
        style: TextStyle(
          color: Color(0xFF95969C),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}
