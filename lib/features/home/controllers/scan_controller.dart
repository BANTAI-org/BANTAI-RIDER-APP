import 'dart:async';
import 'dart:convert';

import 'package:bantai_rider_app/domain/entities/pi_health_data.dart';
import 'package:http/http.dart' as http;

import 'package:flutter/foundation.dart';

import '../../../data/services/provisioning_service.dart';
import '../../../core/constants/network_settings.dart';

enum ScanMode { camera, pairDevice }

enum ProvisioningStep {
  idle,
  scanningQr,
  awaitingDetails,
  connectingBle,
  authenticating,
  sendingCredentials,
  completed,
  error,
}

class ScanController extends ChangeNotifier {
  static const piHealthCheckInterval = Duration(seconds: 10);

  ScanController({ProvisioningService? provisioningService})
    : _provisioningService = provisioningService ?? ProvisioningService();

  final ProvisioningService _provisioningService;

  ScanMode _mode = ScanMode.camera;
  bool _isDownloading = false;
  bool _isPaired = true;
  bool _isPairing = false;
  bool _isProvisioning = false;
  String? _pairingError;
  String? _lastScannedCode;

  ProvisioningStep _provisioningStep = ProvisioningStep.idle;
  PiIdentity? _scannedPiIdentity;
  String? _setupToken;
  HotspotCredentials? _hotspotCredentials;
  String? _piStreamUrl;
  PiHealthData? _piHealth;
  List<String> _piStreamCandidates = const [];
  Timer? _piHealthCheckTimer;
  Future<void>? _piHealthCheckTask;
  bool _isPiChecking = false;
  bool _isDisposed = false;

  ScanMode get mode => _mode;
  bool get isDownloading => _isDownloading;
  bool get isPaired => _isPaired;
  bool get isPairing => _isPairing;
  String? get pairingError => _pairingError;
  String? get lastScannedCode => _lastScannedCode;

  ProvisioningStep get provisioningStep => _provisioningStep;
  PiIdentity? get scannedPiIdentity => _scannedPiIdentity;
  String? get setupToken => _setupToken;
  HotspotCredentials? get hotspotCredentials => _hotspotCredentials;
  String? get piStreamUrl => _piStreamUrl;
  PiHealthData? get piHealth => _piHealth;
  List<String> get piStreamCandidates => _piStreamCandidates;
  bool get isPiOnline => _piHealth != null;
  bool get isPiChecking => _isPiChecking;

  String get deviceName => _scannedPiIdentity?.deviceId ?? 'Pi 5 Connection';
  String get deviceIdentifier =>
      _scannedPiIdentity?.deviceId ?? 'BANTAI-PI-4471';
  String get firmwareVersion => 'Firmware 2.4.1';

  void startPiHealthChecks() {
    if (_piHealthCheckTimer != null) return;

    unawaited(refreshPiStream());
    _piHealthCheckTimer = Timer.periodic(piHealthCheckInterval, (_) {
      unawaited(refreshPiStream());
    });
  }

  void stopPiHealthChecks() {
    _piHealthCheckTimer?.cancel();
    _piHealthCheckTimer = null;
  }

  Future<void> refreshPiStream() {
    if (_isDisposed) return Future<void>.value();

    final activeCheck = _piHealthCheckTask;
    if (activeCheck != null) return activeCheck;

    final check = _runPiHealthCheck();
    _piHealthCheckTask = check;
    return check.whenComplete(() {
      if (identical(_piHealthCheckTask, check)) {
        _piHealthCheckTask = null;
      }
    });
  }

  Future<void> _runPiHealthCheck() async {
    _isPiChecking = true;
    notifyListeners();
    try {
      await _preparePiStreamCandidates();
    } finally {
      _isPiChecking = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> _preparePiStreamCandidates() async {
    final identity = _scannedPiIdentity;
    final candidates = <String>[
      if (_provisioningService.streamUrl?.trim().isNotEmpty == true)
        _provisioningService.streamUrl!.trim(),
      if (identity?.streamUrl?.trim().isNotEmpty == true)
        identity!.streamUrl!.trim(),
      if (identity?.streamHost?.trim().isNotEmpty == true)
        'http://${identity!.streamHost!.trim()}:${identity.streamPort ?? 8000}',
      NetworkSettings.piCameraBaseUrl,
      NetworkSettings.raspberryBaseUrl,
      'http://192.168.4.1:8000',
      'http://192.168.43.1:8000',
      'http://192.168.137.1:8000',
    ];

    final uniqueCandidates = <String>[];
    for (final candidate in candidates) {
      final normalized = NetworkSettings.normalizeBaseUrl(candidate);
      if (normalized != null && !uniqueCandidates.contains(normalized)) {
        uniqueCandidates.add(normalized);
      }
    }

    _piStreamCandidates = uniqueCandidates;
    final currentUrl = _piStreamUrl;
    if (currentUrl != null &&
        uniqueCandidates.isNotEmpty &&
        currentUrl == uniqueCandidates.first) {
      final currentHealth = await _checkPiHealth(currentUrl);
      if (currentHealth != null) {
        _piStreamUrl = currentHealth.key;
        _piHealth = currentHealth.value;
        return;
      }
    }

    final fallbackCandidates = uniqueCandidates.where(
      (candidate) => candidate != currentUrl,
    );
    final checks = await Future.wait(fallbackCandidates.map(_checkPiHealth));
    for (final health in checks) {
      if (health == null) continue;
      _piStreamUrl = health.key;
      _piHealth = health.value;
      return;
    }
    _piStreamUrl = null;
    _piHealth = null;
  }

  Future<MapEntry<String, PiHealthData>?> _checkPiHealth(String baseUrl) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl${NetworkSettings.healthPath}'))
          .timeout(const Duration(seconds: 2));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;

      final payload = jsonDecode(response.body);
      if (payload is! Map<String, dynamic>) {
        debugPrint('[BANTAI] Invalid Pi health response from $baseUrl');
        return null;
      }
      return MapEntry(baseUrl, PiHealthData.fromJson(payload));
    } on FormatException catch (error) {
      debugPrint('[BANTAI] Invalid Pi health payload from $baseUrl: $error');
    } catch (_) {
      // Try the next provisioning or mDNS fallback.
    }
    return null;
  }

  void selectMode(ScanMode mode) {
    if (_mode == mode) {
      return;
    }
    _mode = mode;
    notifyListeners();
  }

  Future<void> downloadBufferedClip() async {
    if (_isDownloading) {
      return;
    }
    _isDownloading = true;
    notifyListeners();
    try {
      // TODO(backend): Download the buffered clip from the paired device.
      await Future<void>.delayed(const Duration(milliseconds: 350));
    } finally {
      _isDownloading = false;
      notifyListeners();
    }
  }

  void enterPairingCode() {
    // TODO(backend): Open pairing-code entry and pair the selected device.
  }

  Future<void> pairFromQr(String code) async {
    if (_isPairing || code.trim().isEmpty) {
      return;
    }

    _isPairing = true;
    _pairingError = null;
    _lastScannedCode = code.trim();
    _provisioningStep = ProvisioningStep.scanningQr;
    notifyListeners();

    try {
      // Try to parse as Pi identity QR code
      final identity = await _provisioningService.parseQrCode(code.trim());

      if (identity != null) {
        debugPrint('[BANTAI] Parsed Pi identity: ${identity.deviceId}');
        _scannedPiIdentity = identity;
        _setupToken = identity.setupToken;
        // BLE does not connect yet: we are waiting for the setup token and
        // hotspot details. startProvisioning() does the connecting.
        _provisioningStep = ProvisioningStep.awaitingDetails;
        _isPairing = false;
        notifyListeners();
        // Dialog will be shown by _onProvisioningChange listener
      } else {
        debugPrint('[BANTAI] QR code is not a Pi identity, trying legacy flow');
        // Legacy pairing flow
        await Future<void>.delayed(const Duration(milliseconds: 350));
        _isPaired = true;
        _provisioningStep = ProvisioningStep.idle;
        _isPairing = false;
        notifyListeners();
      }
    } catch (error) {
      debugPrint('[BANTAI] QR parsing error: $error');
      _pairingError = 'Unable to pair this device: $error';
      _provisioningStep = ProvisioningStep.error;
      _isPairing = false;
      notifyListeners();
    }
  }

  void setSetupToken(String token) {
    _setupToken = token;
    notifyListeners();
  }

  void setHotspotCredentials(String ssid, String password) {
    _hotspotCredentials = HotspotCredentials(ssid: ssid, password: password);
    notifyListeners();
  }

  Future<bool> startProvisioning() async {
    if (_isProvisioning) {
      debugPrint('[BANTAI] startProvisioning ignored: already running');
      return false;
    }

    if (_scannedPiIdentity == null ||
        _setupToken == null ||
        _hotspotCredentials == null) {
      _pairingError = 'Missing provisioning information';
      _provisioningStep = ProvisioningStep.error;
      notifyListeners();
      return false;
    }

    _isProvisioning = true;
    _pairingError = null;

    try {
      // Step 1: Connect to Pi via BLE
      _provisioningStep = ProvisioningStep.connectingBle;
      notifyListeners();

      debugPrint('[BANTAI] startProvisioning: calling connectToPi');
      await _provisioningService.connectToPi();
      debugPrint('[BANTAI] startProvisioning: connected');

      // Step 2: Perform cryptographic handshake with setup token
      _provisioningStep = ProvisioningStep.authenticating;
      notifyListeners();

      final handshakeSuccess = await _provisioningService.performHandshake(
        _setupToken!,
      );
      debugPrint('[BANTAI] startProvisioning: handshake=$handshakeSuccess');

      if (!handshakeSuccess) {
        _pairingError =
            'Authentication failed. Check your sign-in and setup token.';
        _provisioningStep = ProvisioningStep.error;
        notifyListeners();
        await _provisioningService.disconnect();
        return false;
      }

      // Step 3: Send hotspot credentials
      _provisioningStep = ProvisioningStep.sendingCredentials;
      notifyListeners();

      final success = await _provisioningService.sendHotspotCredentials(
        _hotspotCredentials!,
      );
      debugPrint('[BANTAI] startProvisioning: credentials=$success');

      if (success) {
        await refreshPiStream();
        _provisioningStep = ProvisioningStep.completed;
        _isPaired = true;
        notifyListeners();
        await _provisioningService.disconnect();
        return true;
      } else {
        _pairingError = 'Failed to send hotspot credentials';
        _provisioningStep = ProvisioningStep.error;
        notifyListeners();
        await _provisioningService.disconnect();
        return false;
      }
    } catch (error, stack) {
      debugPrint('[BANTAI] startProvisioning FAILED: $error\n$stack');
      _pairingError = 'Provisioning failed: $error';
      _provisioningStep = ProvisioningStep.error;
      notifyListeners();
      await _provisioningService.disconnect();
      return false;
    } finally {
      _isProvisioning = false;
    }
  }

  void resetProvisioning() {
    unawaited(_provisioningService.disconnect());
    _isProvisioning = false;
    _provisioningStep = ProvisioningStep.idle;
    _scannedPiIdentity = null;
    _setupToken = null;
    _hotspotCredentials = null;
    _piStreamUrl = null;
    _piHealth = null;
    _piStreamCandidates = const [];
    _pairingError = null;
    notifyListeners();
  }

  /// Back to the input form after a failure, keeping the scanned identity.
  void retryProvisioning() {
    unawaited(_provisioningService.disconnect());
    _isProvisioning = false;
    _pairingError = null;
    _provisioningStep = _scannedPiIdentity == null
        ? ProvisioningStep.idle
        : ProvisioningStep.awaitingDetails;
    notifyListeners();
  }

  void unpairDevice() {
    _isPaired = false;
    _piStreamUrl = null;
    _piHealth = null;
    _piStreamCandidates = const [];
    notifyListeners();
    // TODO(backend): Stop recording and clear the paired device keys.
  }

  void reportLostDevice() {
    // TODO(backend): Lock the device and alert the operator.
  }

  @override
  void dispose() {
    _isDisposed = true;
    stopPiHealthChecks();
    unawaited(_provisioningService.disconnect());
    super.dispose();
  }
}
