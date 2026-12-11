import 'package:flutter/foundation.dart';

import '../../../data/services/google_auth_service.dart';
import '../../../domain/entities/emergency_contact.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../../../domain/entities/rider_profile.dart';
import '../../../domain/entities/sos_broadcast.dart';
import '../../../domain/repositories/profile_repository.dart';

class ProfileController extends ChangeNotifier {
  ProfileController(
    this._profileRepository,
    this._authRepository, {
    GoogleAuthService? googleAuthService,
  }) : _googleAuthService = googleAuthService ?? GoogleAuthService();

  final ProfileRepository _profileRepository;
  final AuthRepository _authRepository;
  final GoogleAuthService _googleAuthService;

  AuthRepository get authRepository => _authRepository;

  bool _isConnectingGoogle = false;
  bool _googleConnected = false;
  bool _announceResponderEta = true;
  bool _autoConnectHeadset = false;
  bool _isLoading = false;
  String? _errorMessage;

  SosBroadcast? _sosBroadcast;
  RiderProfile? _riderProfile;
  List<EmergencyContact> _emergencyContacts = [];

  String get fullName {
    if (_riderProfile == null) return '';
    final parts = [
      _riderProfile?.firstName,
      _riderProfile?.middleName,
      _riderProfile?.lastName,
    ].where((e) => e != null && e.isNotEmpty);
    return parts.isNotEmpty ? parts.join(' ') : '';
  }

  String get email => _riderProfile?.emailAddress ?? '';
  String get phoneNumber => _riderProfile?.phoneNumber ?? '';
  String get accountId =>
      _riderProfile?.fleetOperatorId ?? _riderProfile?.serviceId ?? '';
  String get serviceProvider =>
      _formatServiceProvider(_riderProfile?.serviceProvider);
  String get fleetOperatorId => _riderProfile?.fleetOperatorId ?? '';
  String get faceIdStatus => '';

  String get vehicleDetails {
    if (_riderProfile == null) {
      return '';
    }
    final parts = <String>[];
    if (_riderProfile?.motorcycleMake != null ||
        _riderProfile?.motorcycleModel != null) {
      parts.add(
        '${_riderProfile?.motorcycleMake ?? ''} ${_riderProfile?.motorcycleModel ?? ''}'
            .trim(),
      );
    }
    if (_riderProfile?.licenseNumber != null) parts.add('license');
    if (_riderProfile?.bloodType != null) parts.add('medical');
    return parts.join(', ');
  }

  String get emergencyContact =>
      _emergencyContacts.isNotEmpty ? _emergencyContacts.first.name : '';

  SosBroadcast? get sosBroadcast => _sosBroadcast;
  RiderProfile? get riderDetails => _riderProfile;
  List<EmergencyContact> get emergencyContacts =>
      List.unmodifiable(_emergencyContacts);

  bool get announceResponderEta => _announceResponderEta;
  bool get autoConnectHeadset => _autoConnectHeadset;
  bool get isLoading => _isLoading;
  bool get isConnectingGoogle => _isConnectingGoogle;
  bool get isGoogleConnected => _googleConnected;
  String? get errorMessage => _errorMessage;

  Future<void> saveEditedProfile(RiderProfile data) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await _profileRepository.updateRiderProfile(data);
      _riderProfile = data;
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadProfileData() async {
    _setLoading(true);
    try {
      // Fetch all profile data from backend
      RiderProfile? riderProfile;
      SosBroadcast? sosBroadcast;
      try {
        riderProfile = await _profileRepository.getRiderProfile();
      } catch (error) {
        debugPrint('Profile request failed: $error');
      }
      try {
        sosBroadcast = await _profileRepository.getSosBroadcast();
      } catch (_) {}
      // Emergency contacts are included in GET /drivers. The backend does not
      // expose a separate /profile/emergency-contacts endpoint.
      _riderProfile = riderProfile;
      _sosBroadcast = sosBroadcast;
      _emergencyContacts = riderProfile?.emergencyContacts ?? [];
      notifyListeners();
    } catch (e) {
      // Handle error - for now just set empty data
      _riderProfile = null;
      _sosBroadcast = null;
      _emergencyContacts = [];
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addEmergencyContact(EmergencyContact contact) async {
    _setLoading(true);
    try {
      final added = await _profileRepository.addEmergencyContact(contact);
      _emergencyContacts.add(added);
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> updateEmergencyContact(
    int index,
    EmergencyContact contact,
  ) async {
    if (index < 0 || index >= _emergencyContacts.length) return;

    final existingContact = _emergencyContacts[index];
    if (existingContact.id == null) return;

    _setLoading(true);
    try {
      await _profileRepository.updateEmergencyContact(
        existingContact.id!,
        contact,
      );
      _emergencyContacts[index] = contact;
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> removeEmergencyContact(int index) async {
    if (index < 0 || index >= _emergencyContacts.length) return;

    final contact = _emergencyContacts[index];
    if (contact.id == null) return;

    _setLoading(true);
    try {
      await _profileRepository.deleteEmergencyContact(contact.id!);
      _emergencyContacts.removeAt(index);
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> updateSosBroadcast(SosBroadcast data) async {
    _setLoading(true);
    try {
      await _profileRepository.updateSosBroadcast(data);
      _sosBroadcast = data;
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> updateRiderDetails(RiderProfile data) async {
    _setLoading(true);
    try {
      await _profileRepository.updateRiderProfile(data);
      _riderProfile = data;
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> connectGoogle() async {
    if (_isConnectingGoogle) return;

    _isConnectingGoogle = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final credential = await _googleAuthService.signIn();
      if (credential == null) {
        _isConnectingGoogle = false;
        notifyListeners();
        return;
      }

      await _authRepository.linkGoogleAccount(idToken: credential.idToken);
      _googleConnected = true;
      notifyListeners();
    } catch (error) {
      _errorMessage = 'Failed to connect Google account: $error';
      notifyListeners();
      rethrow;
    } finally {
      _isConnectingGoogle = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _setLoading(true);
    try {
      await _authRepository.logout();
    } finally {
      _setLoading(false);
    }
  }

  void setAnnounceResponderEta(bool value) {
    if (_announceResponderEta == value) return;
    _announceResponderEta = value;
    notifyListeners();
  }

  void setAutoConnectHeadset(bool value) {
    if (_autoConnectHeadset == value) return;
    _autoConnectHeadset = value;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  String _formatServiceProvider(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'angkas':
        return 'Angkas';
      case 'move_it':
        return 'Move It';
      case 'joyride':
        return 'JoyRide';
      case 'independent':
        return 'Independent';
      default:
        return value?.trim() ?? '';
    }
  }
}
