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

class _CommsPageState extends State<CommsPage> {
  late final CommsController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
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
    _controller.removeListener(_refresh);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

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
              if (_controller.mode == CommsMode.radioChat) ...[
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
    return SizedBox(
      height: 48,
      child: FilledButton.icon(
        onPressed: controller.isVoiceActionInProgress ||
                !controller.canJoinIncidentVoice
            ? null
            : () => controller.joinIncidentVoice(),
        icon: const Icon(Icons.mic, size: 20),
        label: const Text('Join incident voice'),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.mic, color: Colors.green, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Incident voice joined',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                if (controller.voiceError != null)
                  Text(
                    controller.voiceError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.call_end, color: Colors.red),
            onPressed: controller.isVoiceActionInProgress
                ? null
                : () => controller.leaveVoiceCall(),
            tooltip: 'Leave incident voice',
          ),
        ],
      ),
    );
  }
}
