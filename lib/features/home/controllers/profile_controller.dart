import 'package:flutter/foundation.dart';

import '../../../data/datasources/profile_remote_data_source.dart';
import '../../../data/models/rider_profile_model.dart';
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
    this.profileDataSource,
  }) : _googleAuthService = googleAuthService ?? GoogleAuthService();

  final ProfileRepository _profileRepository;
  final AuthRepository _authRepository;
  final GoogleAuthService _googleAuthService;
  final ProfileRemoteDataSource? profileDataSource;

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
  String? get avatarUrl => _riderProfile?.avatarUrl;
  String? _avatarDownloadUrl;
  String? get profileImageUrl => _avatarDownloadUrl;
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
      _avatarDownloadUrl = null;
      final profileDataSource = this.profileDataSource;
      if (riderProfile?.avatarUrl case final key?
          when profileDataSource != null) {
        try {
          _avatarDownloadUrl = await profileDataSource
              .getProfileImageDownloadUrl(key);
        } catch (error) {
          debugPrint('Profile image URL request failed: $error');
        }
      }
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
    await _saveEmergencyContacts([..._emergencyContacts, contact]);
  }

  Future<void> updateEmergencyContact(
    int index,
    EmergencyContact contact,
  ) async {
    if (index < 0 || index >= _emergencyContacts.length) return;

    final contacts = [..._emergencyContacts];
    contacts[index] = contact;
    await _saveEmergencyContacts(contacts);
  }

  Future<void> removeEmergencyContact(int index) async {
    if (index < 0 || index >= _emergencyContacts.length) return;

    final contacts = [..._emergencyContacts]..removeAt(index);
    await _saveEmergencyContacts(contacts);
  }

  Future<void> _saveEmergencyContacts(List<EmergencyContact> contacts) async {
    final current = _riderProfile;
    if (current == null) throw StateError('Profile has not loaded.');
    if (contacts.isEmpty || contacts.length > 3) {
      throw ArgumentError(
        'The server requires one to three emergency contacts.',
      );
    }
    _setLoading(true);
    try {
      await _profileRepository.updateEmergencyContacts(contacts);
      _riderProfile = _copyProfile(current, emergencyContacts: contacts);
      _emergencyContacts = List.of(contacts);
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> uploadProfileImage({
    required List<int> bytes,
    required String contentType,
  }) async {
    final source = profileDataSource;
    final current = _riderProfile;
    if (source == null || current == null) {
      throw StateError('Profile image upload is unavailable.');
    }
    if (bytes.length < 1024 || bytes.length > 20 * 1024 * 1024) {
      throw ArgumentError('Image must be between 1 KB and 20 MB.');
    }
    _setLoading(true);
    try {
      final result = await source.requestProfileImageUploadUrl(
        contentType: contentType,
        fileSize: bytes.length,
      );
      await source.uploadBytesToPresignedUrl(
        uploadUrl: result['uploadUrl'] as String,
        bytes: bytes,
        contentType: contentType,
      );
      final updated = _copyProfile(
        current,
        avatarUrl: result['objectKey'] as String,
      );
      await _profileRepository.updateRiderProfile(updated);
      _riderProfile = updated;
      try {
        _avatarDownloadUrl = await source.getProfileImageDownloadUrl(
          result['objectKey'] as String,
        );
      } catch (error) {
        _avatarDownloadUrl = null;
        debugPrint('Uploaded profile image URL request failed: $error');
      }
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  RiderProfileModel _copyProfile(
    RiderProfile profile, {
    String? avatarUrl,
    List<EmergencyContact>? emergencyContacts,
  }) => RiderProfileModel(
    id: profile.id,
    firstName: profile.firstName,
    middleName: profile.middleName,
    lastName: profile.lastName,
    birthday: profile.birthday,
    gender: profile.gender,
    emailAddress: profile.emailAddress,
    avatarUrl: avatarUrl ?? profile.avatarUrl,
    phoneNumber: profile.phoneNumber,
    address: profile.address,
    licenseNumber: profile.licenseNumber,
    licenseExpiry: profile.licenseExpiry,
    operatorCode: profile.operatorCode,
    operatorStatus: profile.operatorStatus,
    serviceProvider: profile.serviceProvider,
    serviceId: profile.serviceId,
    fleetOperatorId: profile.fleetOperatorId,
    experienceYears: profile.experienceYears,
    motorcycleMake: profile.motorcycleMake,
    motorcycleModel: profile.motorcycleModel,
    motorcyclePlateNumber: profile.motorcyclePlateNumber,
    motorcycleYear: profile.motorcycleYear,
    motorcycleColor: profile.motorcycleColor,
    bloodType: profile.bloodType,
    medicalConditions: profile.medicalConditions,
    emergencyContacts: emergencyContacts ?? profile.emergencyContacts,
  );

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

      await _authRepository.linkGoogleAccount(
        idToken: credential.idToken,
        email: credential.email,
      );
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
