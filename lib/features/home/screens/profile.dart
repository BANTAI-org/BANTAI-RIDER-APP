import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audio_output_picker/audio_output_picker.dart';

import '../../../core/network/api_client.dart';
import '../../auth/screens/login.dart';
import '../../../data/datasources/auth_remote_data_source.dart';
import '../../../data/datasources/profile_remote_data_source.dart';
import '../../../data/repositories/auth_repository_impl.dart';
import '../../../data/repositories/profile_repository_impl.dart';
import '../controllers/profile_controller.dart';
import '../widgets/profile_widgets.dart';
import '../widgets/sos_broadcast_widget.dart';
import '../widgets/rider_details_widget.dart';
import '../widgets/emergency_contacts_widget.dart';
import 'edit_profile.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.controller});

  final ProfileController? controller;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final ProfileController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? _createDefaultController();
    _ownsController = widget.controller == null;
    _controller.addListener(_refresh);
    unawaited(_controller.loadProfileData());
  }

  ProfileController _createDefaultController() {
    final apiClient = ApiClient();
    final dataSource = ProfileRemoteDataSource(apiClient);
    final repository = ProfileRepositoryImpl(dataSource);
    final authDataSource = AuthRemoteDataSource(apiClient);
    final authRepository = AuthRepositoryImpl(authDataSource);
    return ProfileController(
      repository,
      authRepository,
      profileDataSource: dataSource,
    );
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
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  ProfileHeader(onSettings: _openSettings),
                  const SizedBox(height: 8),
                  ProfileIdentityCard(
                    name: _controller.fullName,
                    email: _controller.email,
                    phoneNumber: _controller.phoneNumber,
                    accountId: _controller.accountId,
                    serviceProvider: _controller.serviceProvider,
                    faceIdStatus: _controller.faceIdStatus,
                    avatarUrl: _controller.profileImageUrl,
                    onChangePhoto: _chooseProfilePhoto,
                  ),
                  const SizedBox(height: 14),
                  ProfileSectionCard(
                    children: [
                      ProfileInfoTile(
                        icon: Icons.campaign_outlined,
                        title: 'SOS broadcast',
                        subtitle: 'What responders hear first',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) =>
                                SosBroadcastPage(controller: _controller),
                          ),
                        ),
                      ),
                      ProfileInfoTile(
                        icon: Icons.person_outline,
                        title: 'Rider details',
                        subtitle: _controller.vehicleDetails,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) =>
                                RiderDetailsPage(controller: _controller),
                          ),
                        ),
                      ),
                      ProfileInfoTile(
                        icon: Icons.phone_outlined,
                        title: 'Emergency contacts',
                        subtitle: _controller.emergencyContact,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) =>
                                EmergencyContactsPage(controller: _controller),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const _SectionLabel('Sign-in methods'),
                  const SizedBox(height: 5),
                  ProfileSectionCard(
                    children: [
                      ProfileAccountTile(
                        icon: Icons.g_mobiledata_rounded,
                        title: 'Google',
                        subtitle: 'Not linked',
                        onTap: _controller.connectGoogle,
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    'Linking a second method means you can still reach your\n'
                    'rider record if you lose your password or your phone.',
                    style: TextStyle(color: Color(0xFF8C8D93), fontSize: 9),
                  ),
                  const SizedBox(height: 11),
                  ProfileSectionCard(
                    children: [
                      ProfileActionTile(
                        icon: Icons.edit_outlined,
                        title: 'Edit profile information',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                EditProfilePage(controller: _controller),
                          ),
                        ),
                      ),
                      ProfileActionTile(
                        icon: Icons.face_retouching_natural,
                        title: 'Face sign-in',
                        onTap: () {},
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ProfileSignOutButton(
                    onTap: () async {
                      final shouldSignOut = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Sign out?'),
                          content: const Text(
                            'Are you sure you want to sign out?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(true),
                              child: const Text('Sign out'),
                            ),
                          ],
                        ),
                      );
                      if (shouldSignOut != true || !context.mounted) return;
                      await _controller.signOut();
                      if (!context.mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => LoginPage(
                            authRepository: _controller.authRepository,
                          ),
                        ),
                        (route) => false,
                      );
                    },
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileSettingsPage(controller: _controller),
      ),
    );
  }

  Future<void> _chooseProfilePhoto() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (image == null || !mounted) return;
    final contentType = switch (image.name.split('.').last.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null,
    };
    if (contentType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a JPG, PNG, or WebP image.')),
      );
      return;
    }
    try {
      await _controller.uploadProfileImage(
        bytes: await File(image.path).readAsBytes(),
        contentType: contentType,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo uploaded.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Photo upload failed: $error')));
      }
    }
  }
}

class ProfileSettingsPage extends StatefulWidget {
  const ProfileSettingsPage({super.key, required this.controller});

  final ProfileController controller;

  @override
  State<ProfileSettingsPage> createState() => _ProfileSettingsPageState();
}

class _ProfileSettingsPageState extends State<ProfileSettingsPage> {
  static const _ttsEnabledKey = 'settings_tts_enabled';
  static const _audioInputKey = 'settings_audio_input';
  static const _audioOutputKey = 'settings_audio_output';
  static const _appVolumeKey = 'settings_app_volume';

  final FlutterTts _tts = FlutterTts();
  final AudioOutputPicker _audioPicker = AudioOutputPicker();
  bool _ttsEnabled = true;
  String _audioInput = 'Phone microphone';
  String _audioOutput = 'Phone speaker';
  String? _audioOutputId;
  AudioOutputType _audioOutputType = AudioOutputType.speaker;
  double _appVolume = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAudioSettings());
  }

  Future<void> _loadAudioSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _ttsEnabled = prefs.getBool(_ttsEnabledKey) ?? true;
      _audioInput = prefs.getString(_audioInputKey) ?? 'Phone microphone';
      _audioOutput = prefs.getString(_audioOutputKey) ?? 'Phone speaker';
      _audioOutputId = prefs.getString('${_audioOutputKey}_id');
      _appVolume = prefs.getDouble(_appVolumeKey) ?? 1;
    });
    await _tts.setVolume(_appVolume);
    await _syncCurrentAudioOutput();
  }

  Future<void> _syncCurrentAudioOutput() async {
    try {
      final current = await _audioPicker.getCurrentAudioOutput();
      if (current == null || !mounted) return;
      setState(() {
        _audioOutputId = current.id;
        _audioOutput = current.name;
        _audioOutputType = current.type;
      });
    } catch (_) {
      // Keep the saved label if the platform does not expose route details.
    }
  }

  Future<void> _saveAudioSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_ttsEnabledKey, _ttsEnabled);
    await prefs.setString(_audioInputKey, _audioInput);
    await prefs.setString(_audioOutputKey, _audioOutput);
    if (_audioOutputId != null) {
      await prefs.setString('${_audioOutputKey}_id', _audioOutputId!);
    }
    await prefs.setDouble(_appVolumeKey, _appVolume);
  }

  Future<void> _chooseAudioDevice({required bool input}) async {
    if (!input) {
      await _chooseAudioOutput();
      return;
    }

    final options = input
        ? ['Phone microphone', 'Bluetooth headset microphone']
        : ['Phone speaker', 'Bluetooth audio device', 'Wired headphones'];
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(input ? 'Choose audio input' : 'Choose audio output'),
            ),
            ...options.map(
              (option) => ListTile(
                title: Text(option),
                trailing: option == (input ? _audioInput : _audioOutput)
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, option),
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      if (input) {
        _audioInput = choice;
      } else {
        _audioOutput = choice;
      }
    });
    await _saveAudioSettings();
  }

  Future<void> _chooseAudioOutput() async {
    try {
      final outputs = await _audioPicker.getAvailableOutputs();
      if (!mounted) return;
      if (outputs.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No audio outputs are available.')),
        );
        return;
      }
      final selected = await showModalBottomSheet<AudioOutputDevice>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Choose audio output'),
              ),
              ...outputs.map(
                (device) => ListTile(
                  leading: Icon(_iconForOutputType(device.type)),
                  title: Text(device.name),
                  subtitle: Text(device.type.toDisplayString()),
                  trailing: device.isSelected || device.id == _audioOutputId
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(sheetContext, device),
                ),
              ),
            ],
          ),
        ),
      );
      if (selected == null || !mounted) return;

      final routed = await _audioPicker.selectOutput(selected);
      if (!routed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change the audio output.')),
        );
        return;
      }
      setState(() {
        _audioOutputId = selected.id;
        _audioOutput = selected.name;
        _audioOutputType = selected.type;
      });
      await _saveAudioSettings();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Audio output selection failed: $error')),
        );
      }
    }
  }

  IconData _iconForOutputType(AudioOutputType type) => switch (type) {
    AudioOutputType.speaker => Icons.volume_up_outlined,
    AudioOutputType.receiver => Icons.phone_in_talk_outlined,
    AudioOutputType.wiredHeadphones => Icons.headphones_outlined,
    AudioOutputType.bluetooth => Icons.bluetooth_audio,
    AudioOutputType.usb => Icons.usb_outlined,
    AudioOutputType.airPlay => Icons.cast,
    AudioOutputType.hdmi => Icons.tv_outlined,
    AudioOutputType.unknown => Icons.audio_file_outlined,
  };

  Future<void> _previewTts() async {
    if (!_ttsEnabled) return;
    await _tts.setVolume(_appVolume);
    await _tts.speak('Voice alerts are enabled.');
  }

  IconData get _audioOutputIcon => _iconForOutputType(_audioOutputType);

  @override
  void dispose() {
    unawaited(_tts.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, child) => Scaffold(
        backgroundColor: const Color(0xFFF5F5FA),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            children: [
              ProfileSettingsHeader(onBack: Navigator.of(context).pop),
              const _SectionLabel('Phone Audio'),
              const SizedBox(height: 6),
              ProfileSectionCard(
                children: [
                  SwitchListTile.adaptive(
                    secondary: const Icon(Icons.record_voice_over_outlined),
                    title: const Text('Text-to-speech alerts'),
                    subtitle: const Text('Speak app alerts aloud'),
                    value: _ttsEnabled,
                    onChanged: (enabled) async {
                      // Stop current speech before updating state so disabling
                      // also reliably silences an utterance already in progress.
                      if (!enabled) await _tts.stop();
                      if (!mounted) return;
                      setState(() => _ttsEnabled = enabled);
                      await _saveAudioSettings();
                      if (enabled && mounted) {
                        await _previewTts();
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.mic_none_outlined),
                    title: const Text('Audio input'),
                    subtitle: Text(_audioInput),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _chooseAudioDevice(input: true),
                  ),
                  ListTile(
                    leading: Icon(_audioOutputIcon),
                    title: const Text('Audio output'),
                    subtitle: Text(_audioOutput),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _chooseAudioDevice(input: false),
                  ),
                  ListTile(
                    leading: const Icon(Icons.volume_up_outlined),
                    title: const Text('App voice volume'),
                    subtitle: Slider(
                      value: _appVolume,
                      onChanged: (volume) {
                        setState(() => _appVolume = volume);
                        unawaited(_tts.setVolume(volume));
                      },
                      onChangeEnd: (_) => unawaited(_saveAudioSettings()),
                    ),
                    trailing: Text('${(_appVolume * 100).round()}%'),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _ttsEnabled ? _previewTts : null,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Test voice'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const _SectionLabel('Safety & Policy'),
              const SizedBox(height: 6),
              ProfileSectionCard(
                children: [
                  ProfileInfoTile(
                    icon: Icons.description_outlined,
                    title: 'Privacy Policy',
                    subtitle: 'How we handle your helmet data and footage',
                    onTap: () {},
                  ),
                  ProfileInfoTile(
                    icon: Icons.article_outlined,
                    title: 'Terms of Service',
                    subtitle: 'Acceptable use of B.A.N.T.A.I. hardware and app',
                    onTap: () {},
                  ),
                ],
              ),
              const SizedBox(height: 9),
              const Center(
                child: Text(
                  'B.A.N.T.A.I. Driver',
                  style: TextStyle(color: Color(0xFF9B9CA2), fontSize: 9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF97989E),
          fontSize: 9,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
