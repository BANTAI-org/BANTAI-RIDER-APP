import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bantai_rider_app/domain/entities/pi_health_data.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;



class ScanCameraWidget extends StatelessWidget {
  const ScanCameraWidget({
    super.key,
    required this.piCameraBaseUrl,
    required this.piCameraIndex,
    required this.onPiCameraChanged,
    required this.isPiOnline,
    required this.isPiChecking,
    required this.piHealth,
    required this.healthCheckIntervalSeconds,
    required this.onRefreshPiStream,
    required this.isDownloading,
    required this.onDownloadClip,
  });

  final String? piCameraBaseUrl;
  final int piCameraIndex;
  final ValueChanged<int> onPiCameraChanged;
  final bool isPiOnline;
  final bool isPiChecking;
  final PiHealthData? piHealth;
  final int healthCheckIntervalSeconds;
  final Future<void> Function() onRefreshPiStream;
  final bool isDownloading;
  final VoidCallback onDownloadClip;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Live Camera View',
          style: TextStyle(
            color: Color(0xFF92939B),
            fontSize: 13,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),
        _PiConnectionStatus(
          isOnline: isPiOnline,
          isChecking: isPiChecking,
          health: piHealth,
          intervalSeconds: healthCheckIntervalSeconds,
        ),
        const SizedBox(height: 12),
        _PiCameraSelector(
          selectedIndex: piCameraIndex,
          onSelected: onPiCameraChanged,
        ),
        const SizedBox(height: 12),
        _CameraPreview(
          piCameraBaseUrl: piCameraBaseUrl,
          piCameraIndex: piCameraIndex,
          isPiOnline: isPiOnline,
          isPiChecking: isPiChecking,
          healthCheckIntervalSeconds: healthCheckIntervalSeconds,
          onRefreshPiStream: onRefreshPiStream,
        ),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.only(left: 3),
          child: Text(
            'BANTAI Pi Camera $piCameraIndex',
            style: const TextStyle(color: Color(0xFF85868E), fontSize: 12),
          ),
        ),
        const SizedBox(height: 22),
        _OfflineFootageCard(
          isDownloading: isDownloading,
          onDownloadClip: onDownloadClip,
        ),
      ],
    );
  }
}

class _CameraPreview extends StatelessWidget {
  const _CameraPreview({
    required this.piCameraBaseUrl,
    required this.piCameraIndex,
    required this.isPiOnline,
    required this.isPiChecking,
    required this.healthCheckIntervalSeconds,
    required this.onRefreshPiStream,
  });

  final String? piCameraBaseUrl;
  final int piCameraIndex;
  final bool isPiOnline;
  final bool isPiChecking;
  final int healthCheckIntervalSeconds;
  final Future<void> Function() onRefreshPiStream;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          color: const Color(0xFF101010),
          child: Stack(
            children: [
              Positioned.fill(
                child: isPiOnline
                    ? _MjpegPreview(
                        baseUrl: piCameraBaseUrl,
                        cameraIndex: piCameraIndex,
                        onRefreshPiStream: onRefreshPiStream,
                      )
                    : _PiOfflinePlaceholder(
                        isChecking: isPiChecking,
                        intervalSeconds: healthCheckIntervalSeconds,
                        onCheckNow: onRefreshPiStream,
                      ),
              ),
              const Positioned(
                right: 14,
                bottom: 14,
                child: _PreviewPill(
                  label: 'CAMERA FEED',
                  color: Colors.white,
                  background: Color(0xB3000000),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PiConnectionStatus extends StatelessWidget {
  const _PiConnectionStatus({
    required this.isOnline,
    required this.isChecking,
    required this.health,
    required this.intervalSeconds,
  });

  final bool isOnline;
  final bool isChecking;
  final PiHealthData? health;
  final int intervalSeconds;

  @override
  Widget build(BuildContext context) {
    final healthData = health;
    final isHealthy = isOnline && healthData?.status == 'healthy';
    final color = isHealthy ? const Color(0xFF138A49) : const Color(0xFFB05A00);
    final status = isOnline
        ? 'BANTAI Pi connected · ${healthData?.status ?? 'unknown'}'
        : isChecking
        ? 'Searching for BANTAI Pi'
        : 'BANTAI Pi unavailable';
    final healthDetails = healthData == null
        ? 'Healthcheck every $intervalSeconds seconds'
        : [
            healthData.dualCameras ? 'Dual cameras' : 'Single camera',
            if (healthData.camerasRunning != null)
              healthData.camerasRunning!
                  ? 'cameras running'
                  : 'cameras stopped',
            '${healthData.pipelines} pipelines',
            '${healthData.recorders} recorders',
            'rolling ${healthData.rolling ? 'on' : 'off'}',
            'check every ${intervalSeconds}s',
          ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isOnline ? const Color(0xFFE9F7EF) : const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            isHealthy ? Icons.check_circle_outline : Icons.wifi_tethering_error,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  healthDetails,
                  style: TextStyle(color: color, fontSize: 11),
                ),
              ],
            ),
          ),
          if (isChecking)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            ),
        ],
      ),
    );
  }
}

class _PiOfflinePlaceholder extends StatelessWidget {
  const _PiOfflinePlaceholder({
    required this.isChecking,
    required this.intervalSeconds,
    required this.onCheckNow,
  });

  final bool isChecking;
  final int intervalSeconds;
  final Future<void> Function() onCheckNow;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              color: Color(0xFF98999D),
              size: 36,
            ),
            const SizedBox(height: 10),
            Text(
              isChecking
                  ? 'Checking for the BANTAI Pi...'
                  : 'No BANTAI Pi found. Retrying every $intervalSeconds seconds.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFD5D5D8), fontSize: 13),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: isChecking ? null : onCheckNow,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF20D46D),
                side: const BorderSide(color: Color(0xFF20D46D)),
              ),
              child: const Text('Check now'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PiCameraSelector extends StatelessWidget {
  const _PiCameraSelector({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Text(
          'Pi camera',
          style: TextStyle(color: Color(0xFF85868E), fontSize: 12),
        ),
        const SizedBox(width: 8),
        for (var index = 0; index < 2; index++) ...[
          if (index > 0) const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => onSelected(index),
            style: OutlinedButton.styleFrom(
              foregroundColor: selectedIndex == index
                  ? const Color(0xFF138A49)
                  : const Color(0xFF85868E),
              side: BorderSide(
                color: selectedIndex == index
                    ? const Color(0xFF20D46D)
                    : const Color(0xFFE1E1E5),
              ),
              minimumSize: const Size(64, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              visualDensity: VisualDensity.compact,
            ),
            child: Text('Camera $index'),
          ),
        ],
      ],
    );
  }
}

class _MjpegPreview extends StatefulWidget {
  const _MjpegPreview({
    required this.baseUrl,
    required this.cameraIndex,
    required this.onRefreshPiStream,
  });

  final String? baseUrl;
  final int cameraIndex;
  final Future<void> Function() onRefreshPiStream;

  @override
  State<_MjpegPreview> createState() => _MjpegPreviewState();
}

class _MjpegPreviewState extends State<_MjpegPreview> {
  http.Client? _client;
  Uint8List? _frame;
  String? _error;
  int _connectionId = 0;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void didUpdateWidget(covariant _MjpegPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baseUrl != widget.baseUrl ||
        oldWidget.cameraIndex != widget.cameraIndex) {
      _client?.close();
      _frame = null;
      _error = null;
      _connect();
    }
  }

  @override
  void dispose() {
    _connectionId++;
    _client?.close();
    super.dispose();
  }

  String? _streamUrl() {
    final baseUrl = widget.baseUrl?.trim();
    if (baseUrl == null || baseUrl.isEmpty) return null;

    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }

    final prefix = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: '$prefix/stream/mjpeg/${widget.cameraIndex}',
    ).toString();
  }

  void _connect() {
    final connectionId = ++_connectionId;
    final url = _streamUrl();
    if (url == null) {
      setState(() {
        _error = widget.baseUrl == null || widget.baseUrl!.trim().isEmpty
            ? 'Set PI_CAMERA_BASE_URL in the app .env file.'
            : 'PI_CAMERA_BASE_URL must be an http or https URL.';
      });
      return;
    }

    setState(() {
      _error = null;
      _frame = null;
    });
    unawaited(_readStream(url, connectionId));
  }

  Future<void> _refreshAndConnect() async {
    await widget.onRefreshPiStream();
    if (mounted) _connect();
  }

  Future<void> _readStream(String url, int connectionId) async {
    final client = http.Client();
    _client = client;
    var receivedFrame = false;
    var firstFrameTimedOut = false;
    Timer? firstFrameTimeout;
    try {
      final response = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw HttpException('Pi camera returned HTTP ${response.statusCode}.');
      }

      firstFrameTimeout = Timer(const Duration(seconds: 10), () {
        if (mounted && connectionId == _connectionId && !receivedFrame) {
          firstFrameTimedOut = true;
          setState(() => _error = 'No camera frames received from the Pi.');
          client.close();
        }
      });

      var inFrame = false;
      var previousByte = -1;
      final frameBytes = <int>[];
      await for (final chunk in response.stream) {
        for (final byte in chunk) {
          if (!inFrame) {
            if (previousByte == 0xFF && byte == 0xD8) {
              frameBytes
                ..clear()
                ..add(0xFF)
                ..add(0xD8);
              inFrame = true;
            }
            previousByte = byte;
            continue;
          }

          frameBytes.add(byte);
          if (previousByte == 0xFF && byte == 0xD9) {
            final frame = Uint8List.fromList(frameBytes);
            receivedFrame = true;
            firstFrameTimeout.cancel();
            if (mounted && connectionId == _connectionId) {
              setState(() => _frame = frame);
            }
            frameBytes.clear();
            inFrame = false;
            previousByte = -1;
          } else {
            previousByte = byte;
          }
        }
      }
      if (mounted && connectionId == _connectionId) {
        setState(() {
          _frame = null;
          _error = 'The Pi camera stream ended.';
        });
      }
    } catch (error) {
      if (mounted && connectionId == _connectionId) {
        setState(() {
          _frame = null;
          _error = firstFrameTimedOut
              ? 'No camera frames received from the Pi.'
              : 'Unable to load Pi camera: $error';
        });
      }
    } finally {
      firstFrameTimeout?.cancel();
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(
            frame,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => const Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: Color(0xFF98999D),
                size: 36,
              ),
            ),
          ),
          const Positioned(
            left: 14,
            bottom: 14,
            child: _PreviewPill(
              label: 'LIVE',
              color: Color(0xFF20D46D),
              background: Color(0xB3186B3E),
            ),
          ),
        ],
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_error == null)
              const CircularProgressIndicator(color: Color(0xFF20D46D))
            else ...[
              const Icon(
                Icons.videocam_off_outlined,
                color: Color(0xFF98999D),
                size: 36,
              ),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFD5D5D8), fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _refreshAndConnect,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF20D46D),
                  side: const BorderSide(color: Color(0xFF20D46D)),
                ),
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PreviewPill extends StatelessWidget {
  const _PreviewPill({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _OfflineFootageCard extends StatelessWidget {
  const _OfflineFootageCard({
    required this.isDownloading,
    required this.onDownloadClip,
  });

  final bool isDownloading;
  final VoidCallback onDownloadClip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE1E1E5)),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.download_outlined,
                  size: 20,
                  color: Color(0xFF8A8B91),
                ),
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Save Offline Footage',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Available when a connection drop is detected',
                      style: TextStyle(color: Color(0xFF96979D), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: isDownloading ? null : onDownloadClip,
              icon: isDownloading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    )
                  : const Icon(Icons.download_outlined, size: 18),
              label: Text(
                isDownloading ? 'Downloading...' : 'Download Buffered Clip',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE7E7E9),
                foregroundColor: const Color(0xFF85868B),
                disabledBackgroundColor: const Color(0xFFE7E7E9),
                disabledForegroundColor: const Color(0xFF85868B),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
