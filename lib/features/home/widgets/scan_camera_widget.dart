import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;

enum LiveCameraSource { phone, piServer }

class ScanCameraWidget extends StatelessWidget {
  const ScanCameraWidget({
    super.key,
    required this.cameraController,
    required this.isCameraLoading,
    required this.cameraError,
    required this.onRetryCamera,
    required this.source,
    required this.onSourceChanged,
    required this.piCameraBaseUrl,
    required this.piCameraIndex,
    required this.onPiCameraChanged,
    required this.isDownloading,
    required this.onDownloadClip,
  });

  final CameraController? cameraController;
  final bool isCameraLoading;
  final String? cameraError;
  final VoidCallback onRetryCamera;
  final LiveCameraSource source;
  final ValueChanged<LiveCameraSource> onSourceChanged;
  final String? piCameraBaseUrl;
  final int piCameraIndex;
  final ValueChanged<int> onPiCameraChanged;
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
        _CameraSourceSelector(source: source, onSourceChanged: onSourceChanged),
        if (source == LiveCameraSource.piServer) ...[
          const SizedBox(height: 10),
          _PiCameraSelector(
            selectedIndex: piCameraIndex,
            onSelected: onPiCameraChanged,
          ),
        ],
        const SizedBox(height: 12),
        _CameraPreview(
          controller: cameraController,
          isLoading: isCameraLoading,
          error: cameraError,
          onRetry: onRetryCamera,
          source: source,
          piCameraBaseUrl: piCameraBaseUrl,
          piCameraIndex: piCameraIndex,
        ),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.only(left: 3),
          child: Text(
            source == LiveCameraSource.phone
                ? 'Front Camera (180°)'
                : 'BANTAI Pi Camera $piCameraIndex',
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
    required this.controller,
    required this.isLoading,
    required this.error,
    required this.onRetry,
    required this.source,
    required this.piCameraBaseUrl,
    required this.piCameraIndex,
  });

  final CameraController? controller;
  final bool isLoading;
  final String? error;
  final VoidCallback onRetry;
  final LiveCameraSource source;
  final String? piCameraBaseUrl;
  final int piCameraIndex;

  @override
  Widget build(BuildContext context) {
    final activeController = controller;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          color: const Color(0xFF101010),
          child: Stack(
            children: [
              if (source == LiveCameraSource.piServer)
                Positioned.fill(
                  child: _MjpegPreview(
                    baseUrl: piCameraBaseUrl,
                    cameraIndex: piCameraIndex,
                  ),
                )
              else if (activeController?.value.isInitialized == true)
                Positioned.fill(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: activeController!.value.previewSize!.height,
                      height: activeController.value.previewSize!.width,
                      child: CameraPreview(activeController),
                    ),
                  ),
                )
              else
                _CameraPlaceholder(
                  isLoading: isLoading,
                  error: error,
                  onRetry: onRetry,
                ),
              if (source == LiveCameraSource.phone &&
                  activeController?.value.isInitialized == true)
                const Positioned(
                  left: 14,
                  bottom: 14,
                  child: _PreviewPill(
                    label: 'LIVE',
                    color: Color(0xFF20D46D),
                    background: Color(0xB3186B3E),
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

class _CameraSourceSelector extends StatelessWidget {
  const _CameraSourceSelector({
    required this.source,
    required this.onSourceChanged,
  });

  final LiveCameraSource source;
  final ValueChanged<LiveCameraSource> onSourceChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E5EA),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          _CameraSourceButton(
            label: 'Phone',
            selected: source == LiveCameraSource.phone,
            onTap: () => onSourceChanged(LiveCameraSource.phone),
          ),
          _CameraSourceButton(
            label: 'BANTAI Pi',
            selected: source == LiveCameraSource.piServer,
            onTap: () => onSourceChanged(LiveCameraSource.piServer),
          ),
        ],
      ),
    );
  }
}

class _CameraSourceButton extends StatelessWidget {
  const _CameraSourceButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: selected
                ? const [BoxShadow(color: Color(0x18000000), blurRadius: 2)]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.black : const Color(0xFF7E7F86),
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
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
  const _MjpegPreview({required this.baseUrl, required this.cameraIndex});

  final String? baseUrl;
  final int cameraIndex;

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
    return uri
        .replace(
          path: '$prefix/stream/mjpeg/${widget.cameraIndex}',
          query: '',
          fragment: '',
        )
        .toString();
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
            firstFrameTimeout?.cancel();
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
                onPressed: _connect,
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

class _CameraPlaceholder extends StatelessWidget {
  const _CameraPlaceholder({
    required this.isLoading,
    required this.error,
    required this.onRetry,
  });

  final bool isLoading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              const CircularProgressIndicator(color: Color(0xFF20D46D))
            else ...[
              const Icon(
                Icons.videocam_off_outlined,
                color: Color(0xFF98999D),
                size: 36,
              ),
              const SizedBox(height: 10),
              Text(
                error ?? 'Camera is not ready.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFD5D5D8), fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onRetry,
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
