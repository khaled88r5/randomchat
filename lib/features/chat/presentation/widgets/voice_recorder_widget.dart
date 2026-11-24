import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';
import 'package:randomchat/core/services/haptic_service.dart';
import 'package:randomchat/core/theme.dart';

/// Interactive Voice Recorder overlay with live duration counter, cancel & send controls.
class VoiceRecorderWidget extends ConsumerStatefulWidget {
  final Function(String base64Audio, int durationSeconds) onSendVoice;
  final VoidCallback onCancel;

  const VoiceRecorderWidget({
    super.key,
    required this.onSendVoice,
    required this.onCancel,
  });

  @override
  ConsumerState<VoiceRecorderWidget> createState() => _VoiceRecorderWidgetState();
}

class _VoiceRecorderWidgetState extends ConsumerState<VoiceRecorderWidget>
    with SingleTickerProviderStateMixin {
  final AudioRecorder _recorder = AudioRecorder();
  late AnimationController _pulseController;
  Timer? _timer;
  int _seconds = 0;
  String? _filePath;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _startRecording();
  }

  Future<void> _startRecording() async {
    try {
      if (await _recorder.hasPermission()) {
        final tempDir = Directory.systemTemp;
        _filePath = '${tempDir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';

        await _recorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: _filePath!,
        );

        HapticService.light(ref);

        setState(() {
          _seconds = 0;
        });

        _timer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (mounted) {
            setState(() {
              _seconds++;
            });
          }
        });
      } else {
        widget.onCancel();
      }
    } catch (_) {
      widget.onCancel();
    }
  }

  Future<void> _stopAndSend() async {
    _timer?.cancel();
    HapticService.light(ref);

    try {
      final path = await _recorder.stop();
      final targetPath = path ?? _filePath;

      if (targetPath != null && _seconds >= 1) {
        final file = File(targetPath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final String base64Audio = 'data:audio/aac;base64,${base64.encode(bytes)}';
          widget.onSendVoice(base64Audio, _seconds);
          file.delete().ignore();
          return;
        }
      }
    } catch (_) {}

    widget.onCancel();
  }

  Future<void> _cancelRecording() async {
    _timer?.cancel();
    HapticService.light(ref);

    try {
      final path = await _recorder.stop();
      if (path != null) {
        File(path).delete().ignore();
      }
    } catch (_) {}

    widget.onCancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  String _formatSeconds(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppPalette.of(context).surface,
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        top: 8,
        bottom: MediaQuery.of(context).padding.bottom + 8,
      ),
      child: Row(
        children: [
          // Pulsating Record Mic Indicator
          FadeTransition(
            opacity: _pulseController,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: AppPalette.of(context).error,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Duration Counter
          Text(
            _formatSeconds(_seconds),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              fontFeatures: [FontFeature.tabularFigures()],
              color: AppPalette.of(context).error,
            ),
          ),

          const Spacer(),

          // Cancel Button
          TextButton.icon(
            onPressed: _cancelRecording,
            icon: Icon(Icons.delete_outline_rounded, color: AppPalette.of(context).subtitle, size: 18),
            label: Text('Cancel', style: TextStyle(color: AppPalette.of(context).subtitle)),
          ),

          const SizedBox(width: 8),

          // Send Voice Note Button
          Material(
            color: AppPalette.of(context).primary,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _stopAndSend,
              child: Padding(
                padding: EdgeInsets.all(10),
                child: Icon(
                  Icons.send_rounded,
                  color: AppPalette.of(context).onPrimary,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
