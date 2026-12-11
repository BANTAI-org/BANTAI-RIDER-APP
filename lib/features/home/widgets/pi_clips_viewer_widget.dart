import 'dart:async';

import 'package:bantai_rider_app/domain/entities/pi_clip_data.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class PiClipsViewerWidget extends StatefulWidget {
  const PiClipsViewerWidget({
    super.key,
    required this.clips,
    required this.isLoading,
    required this.error,
    required this.isPiOnline,
    required this.isPiChecking,
    required this.onRefresh,
    required this.onCheckPi,
    required this.onDownloadClip,
    required this.onDeleteClip,
    required this.getStreamUrl,
  });

  final List<PiClipData> clips;
  final bool isLoading;
  final String? error;
  final bool isPiOnline;
  final bool isPiChecking;
  final VoidCallback onRefresh;
  final Future<void> Function() onCheckPi;
  final Future<void> Function(PiClipData clip) onDownloadClip;
  final Future<void> Function(PiClipData clip) onDeleteClip;
  final Future<String> Function(String filename) getStreamUrl;

  @override
  State<PiClipsViewerWidget> createState() => _PiClipsViewerWidgetState();
}

class _PiClipsViewerWidgetState extends State<PiClipsViewerWidget> {
  PiClipData? _selectedClip;
  VideoPlayerController? _videoController;
  bool _isInitializingVideo = false;
  String? _videoError;
  final Map<String, bool> _downloadingClips = {};
  final Map<String, double> _downloadProgress = {};

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _selectClip(PiClipData clip) async {
    if (_selectedClip == clip) return;

    await _videoController?.pause();
    _videoController?.dispose();
    _videoController = null;

    setState(() {
      _selectedClip = clip;
      _isInitializingVideo = true;
      _videoError = null;
    });

    try {
      final streamUrl = await widget.getStreamUrl(clip.filename);
      final controller = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
      await controller.initialize();

      if (mounted) {
        setState(() {
          _videoController = controller;
          _isInitializingVideo = false;
        });
        controller.addListener(() {
          if (mounted) setState(() {});
        });
      } else {
        controller.dispose();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializingVideo = false;
          _videoError = 'Failed to load video: $e';
        });
      }
    }
  }

  Future<void> _handleDownload(PiClipData clip) async {
    if (_downloadingClips[clip.filename] == true) return;

    setState(() {
      _downloadingClips[clip.filename] = true;
      _downloadProgress[clip.filename] = 0;
    });

    try {
      await widget.onDownloadClip(clip);
    } finally {
      if (mounted) {
        setState(() {
          _downloadingClips[clip.filename] = false;
          _downloadProgress.remove(clip.filename);
        });
      }
    }
  }

  Future<void> _handleDelete(PiClipData clip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Clip'),
        content: Text('Are you sure you want to delete "${clip.filename}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.onDeleteClip(clip);
      if (_selectedClip == clip) {
        await _videoController?.pause();
        _videoController?.dispose();
        setState(() {
          _selectedClip = null;
          _videoController = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Recorded Clips',
                style: TextStyle(
                  color: Color(0xFF92939B),
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            if (widget.clips.isNotEmpty)
              Text(
                '${widget.clips.length} clips',
                style: const TextStyle(color: Color(0xFF85868E), fontSize: 12),
              ),
            IconButton(
              tooltip: 'Refresh clips',
              onPressed: widget.isLoading ? null : widget.onRefresh,
              icon: widget.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 20),
              color: const Color(0xFF20D46D),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: Color(0xFF20D46D)),
            ),
          )
        else if (!widget.isPiOnline)
          _PiOfflineClipsCard(
            isChecking: widget.isPiChecking,
            onCheckPi: widget.onCheckPi,
          )
        else if (widget.error != null)
          _ErrorCard(message: widget.error!, onRetry: widget.onRefresh)
        else if (widget.clips.isEmpty)
          _EmptyClipsCard(onRefresh: widget.onRefresh)
        else ...[
          _VideoPlayer(
            clip: _selectedClip,
            controller: _videoController,
            isInitializing: _isInitializingVideo,
            error: _videoError,
          ),
          const SizedBox(height: 14),
          _ClipsList(
            clips: widget.clips,
            selectedClip: _selectedClip,
            downloadingClips: _downloadingClips,
            downloadProgress: _downloadProgress,
            onSelect: _selectClip,
            onDownload: _handleDownload,
            onDelete: _handleDelete,
          ),
        ],
      ],
    );
  }
}

class _ClipsList extends StatelessWidget {
  const _ClipsList({
    required this.clips,
    required this.selectedClip,
    required this.downloadingClips,
    required this.downloadProgress,
    required this.onSelect,
    required this.onDownload,
    required this.onDelete,
  });

  final List<PiClipData> clips;
  final PiClipData? selectedClip;
  final Map<String, bool> downloadingClips;
  final Map<String, double> downloadProgress;
  final ValueChanged<PiClipData> onSelect;
  final Future<void> Function(PiClipData) onDownload;
  final Future<void> Function(PiClipData) onDelete;

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatDate(double timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      (timestamp * 1000).toInt(),
    );
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 340),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE1E1E5)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.all(8),
        itemCount: clips.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final clip = clips[index];
          final isSelected = selectedClip == clip;
          final isDownloading = downloadingClips[clip.filename] == true;
          final progress = downloadProgress[clip.filename];

          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => onSelect(clip),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFE8F5E9) : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.videocam,
                      size: 20,
                      color: isSelected
                          ? const Color(0xFF20D46D)
                          : const Color(0xFF85868E),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            clip.filename,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_formatSize(clip.size)} · ${_formatDate(clip.createdAt)}',
                            style: const TextStyle(
                              color: Color(0xFF85868E),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isDownloading && progress != null)
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 2,
                          color: const Color(0xFF20D46D),
                        ),
                      )
                    else
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, size: 18),
                        onSelected: (value) {
                          if (value == 'download') onDownload(clip);
                          if (value == 'delete') onDelete(clip);
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'download',
                            child: Row(
                              children: [
                                Icon(Icons.download, size: 18),
                                SizedBox(width: 8),
                                Text('Download'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete, size: 18, color: Colors.red),
                                SizedBox(width: 8),
                                Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _VideoPlayer extends StatelessWidget {
  const _VideoPlayer({
    required this.clip,
    required this.controller,
    required this.isInitializing,
    required this.error,
  });

  final PiClipData? clip;
  final VideoPlayerController? controller;
  final bool isInitializing;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (clip == null) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: const Color(0xFF101010),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.video_library, color: Color(0xFF85868E), size: 36),
              SizedBox(height: 12),
              Text(
                'Select a clip to preview',
                style: TextStyle(color: Color(0xFF85868E), fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (isInitializing) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: const Color(0xFF101010),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFF20D46D)),
        ),
      );
    }

    if (error != null) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: const Color(0xFF101010),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Color(0xFFFF5252),
                  size: 36,
                ),
                const SizedBox(height: 12),
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF85868E),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final controller = this.controller;
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: const Color(0xFF101010),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: Text(
            'Loading video...',
            style: TextStyle(color: Color(0xFF85868E), fontSize: 13),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF101010),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () {
                    controller.value.isPlaying
                        ? controller.pause()
                        : controller.play();
                  },
                  icon: Icon(
                    controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                  ),
                ),
                Expanded(
                  child: VideoProgressIndicator(
                    controller,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                      playedColor: Color(0xFF20D46D),
                      bufferedColor: Color(0xFF3A3A3A),
                      backgroundColor: Color(0xFF2A2A2A),
                    ),
                  ),
                ),
                Text(
                  _formatDuration(controller.value.position),
                  style: const TextStyle(
                    color: Color(0xFF85868E),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

class _PiOfflineClipsCard extends StatelessWidget {
  const _PiOfflineClipsCard({
    required this.isChecking,
    required this.onCheckPi,
  });

  final bool isChecking;
  final Future<void> Function() onCheckPi;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        border: Border.all(color: const Color(0xFFFFD9A8)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(Icons.wifi_off, color: Color(0xFFB05A00), size: 36),
          const SizedBox(height: 12),
          Text(
            isChecking ? 'Searching for BANTAI Pi' : 'BANTAI Pi not connected',
            style: const TextStyle(
              color: Color(0xFF8A4800),
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Connect your phone to the BANTAI Pi local hotspot. Then return here and check again.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF7A6A58), fontSize: 13),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: isChecking ? null : onCheckPi,
            icon: isChecking
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 16),
            label: Text(isChecking ? 'Checking...' : 'Check connection'),
          ),
        ],
      ),
    );
  }
}

class _EmptyClipsCard extends StatelessWidget {
  const _EmptyClipsCard({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE1E1E5)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.videocam_off_outlined,
            color: Color(0xFF85868E),
            size: 36,
          ),
          const SizedBox(height: 12),
          const Text(
            'No recorded clips',
            style: TextStyle(color: Color(0xFF85868E), fontSize: 14),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Refresh'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF20D46D),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        border: Border.all(color: const Color(0xFFFFCDD2)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFE53935), size: 36),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFE53935), fontSize: 13),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFE53935),
            ),
          ),
        ],
      ),
    );
  }
}
