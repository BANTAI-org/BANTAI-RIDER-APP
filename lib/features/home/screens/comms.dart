import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/auth_token_storage.dart';
import '../../../data/datasources/comms_remote_data_source.dart';
import '../../../data/datasources/profile_remote_data_source.dart';
import '../../../data/datasources/rider_remote_data_source.dart';
import '../../../data/repositories/sos_repository_impl.dart';
import '../controllers/comms_controller.dart';
import '../widgets/comms_chat_panel.dart';
import '../widgets/comms_header.dart';
import '../widgets/comms_map_panel.dart';
import '../widgets/comms_mode_switcher.dart';
import '../widgets/social_chat_panel.dart';

class CommsPage extends StatefulWidget {
  const CommsPage({super.key, this.controller});

  final CommsController? controller;

  @override
  State<CommsPage> createState() => _CommsPageState();
}

class _CommsPageState extends State<CommsPage> with WidgetsBindingObserver {
  late final CommsController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      final tokenStorage = AuthTokenStorage();
      final api = ApiClient(tokenStorage: tokenStorage);
      final riderDataSource = RiderRemoteDataSource(api);
      _controller = CommsController(
        tokenStorage: tokenStorage,
        locationRepository: SosRepositoryImpl(riderDataSource),
        commsRemoteDataSource: CommsRemoteDataSource(api),
        profileRemoteDataSource: ProfileRemoteDataSource(api),
      );
    }
    _ownsController = widget.controller == null;
    _controller.addListener(_refresh);
    _controller.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_refresh);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.onAppResumed());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5FA),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CommsHeader(),
              const SizedBox(height: 18),
              CommsModeSwitcher(
                mode: _controller.mode,
                onModeSelected: _controller.selectMode,
              ),
              const SizedBox(height: 10),
              if (_controller.mode == CommsMode.radioChat &&
                  _controller.isIncidentRoomChatOpen) ...[
                const SizedBox(height: 10),
                if (_controller.isIncidentVoiceJoined)
                  _IncidentVoiceJoinedBanner(controller: _controller)
                else if (_controller.canJoinIncidentVoice)
                  _IncidentVoiceJoinButton(controller: _controller),
              ],
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: switch (_controller.mode) {
                    CommsMode.nearbyMap => CommsMapPanel(
                      key: const ValueKey(CommsMode.nearbyMap),
                      controller: _controller,
                    ),
                    CommsMode.radioChat => SingleChildScrollView(
                      key: ValueKey(CommsMode.radioChat),
                      child: CommsChatPanel(controller: _controller),
                    ),
                    CommsMode.socialChat => SocialChatPanel(
                      key: const ValueKey(CommsMode.socialChat),
                      controller: _controller,
                    ),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncidentVoiceJoinButton extends StatelessWidget {
  const _IncidentVoiceJoinButton({required this.controller});

  final CommsController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD8D6)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFECEB),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.mic_none_rounded,
                  color: Color(0xFFE6001A),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Incident voice',
                      style: TextStyle(
                        color: Color(0xFF20252B),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Join the live call for this room',
                      style: TextStyle(color: Color(0xFF68727D), fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE6001A),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed:
                    controller.isVoiceActionInProgress ||
                        !controller.canJoinIncidentVoice
                    ? null
                    : () => controller.joinIncidentVoice(),
                icon: const Icon(Icons.call_rounded, size: 16),
                label: const Text('Join'),
              ),
            ],
          ),
          if (controller.voiceError != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0EF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                controller.voiceError!,
                style: const TextStyle(
                  color: Color(0xFFB3261E),
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IncidentVoiceJoinedBanner extends StatelessWidget {
  const _IncidentVoiceJoinedBanner({required this.controller});

  final CommsController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF5ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBE7D1)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.graphic_eq_rounded,
            color: Color(0xFF318A4A),
            size: 22,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Incident voice connected',
                  style: TextStyle(
                    color: Color(0xFF234A2C),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (controller.voiceError != null)
                  Text(
                    controller.voiceError!,
                    style: const TextStyle(
                      color: Color(0xFFB3261E),
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: controller.isVoiceActionInProgress
                ? null
                : () => controller.leaveVoiceCall(),
            icon: const Icon(Icons.call_end_rounded, size: 17),
            label: const Text('Leave'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFB3261E),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            ),
          ),
        ],
      ),
    );
  }
}
