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
import '../widgets/social_voice_panel.dart';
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
                SocialVoicePanel(controller: _controller),
                const SizedBox(height: 10),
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
