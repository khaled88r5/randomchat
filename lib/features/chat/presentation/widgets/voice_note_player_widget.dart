import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:randomchat/core/theme.dart';

/// WhatsApp-style Voice Note Player Widget with playback controls, progress slider,
/// waveform bars, playback speed controller (1x, 1.5x, 2x), and duration display.
class VoiceNotePlayerWidget extends StatefulWidget {
  final String audioUrl;
  final bool isMine;
  final int? durationSeconds;

  const VoiceNotePlayerWidget({
    super.key,
    required this.audioUrl,
    required this.isMine,
    this.durationSeconds,
  });

  @override
  State<VoiceNotePlayerWidget> createState() => _VoiceNotePlayerWidgetState();
}

class _VoiceNotePlayerWidgetState extends State<VoiceNotePlayerWidget> {
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _isLoaded = false;
  File? _tempFile;
  double _speed = 1.0;

  // Static normalized waveform heights
  static const List<double> _sampleWaveform = [
    0.3, 0.5, 0.8, 0.4, 0.6, 0.9, 0.7, 0.5, 0.9, 1.0,
    0.6, 0.4, 0.7, 0.85, 0.6, 0.4, 0.8, 0.95, 0.7, 0.5,
    0.75, 0.9, 0.6, 0.4, 0.3
  ];

  @override
  void initState() {
    super.initState();
    if (widget.durationSeconds != null) {
      _duration = Duration(seconds: widget.durationSeconds!);
    }

    _player.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state == PlayerState.playing;
        });
      }
    });

    _player.onDurationChanged.listen((d) {
      if (mounted) {
        setState(() {
          _duration = d;
        });
      }
    });

    _player.onPositionChanged.listen((p) {
      if (mounted) {
        setState(() {
          _position = p;
        });
      }
    });

    _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
    });
  }

  Future<void> _prepareSource() async {
    if (_isLoaded) return;

    try {
      if (widget.audioUrl.contains('base64,')) {
        final base64Str = widget.audioUrl.split('base64,').last;
        final bytes = base64Decode(base64Str);
        final tempDir = Directory.systemTemp;
        _tempFile = File(
            '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a');
        await _tempFile!.writeAsBytes(bytes);
        await _player.setSourceDeviceFile(_tempFile!.path);
      } else {
        await _player.setSourceUrl(widget.audioUrl);
      }
      await _player.setPlaybackRate(_speed);
      _isLoaded = true;
    } catch (_) {}
  }

  Future<void> _togglePlay() async {
    if (!_isLoaded) {
      await _prepareSource();
    }

    if (_isPlaying) {
      await _player.pause();
    } else {
      await _player.resume();
    }
  }

  void _cycleSpeed() async {
    double nextSpeed = 1.0;
    if (_speed == 1.0) {
      nextSpeed = 1.5;
    } else if (_speed == 1.5) {
      nextSpeed = 2.0;
    } else {
      nextSpeed = 1.0;
    }

    setState(() => _speed = nextSpeed);
    try {
      await _player.setPlaybackRate(nextSpeed);
    } catch (_) {}
  }

  @override
  void dispose() {
    _player.stop();
    _player.dispose();
    _tempFile?.delete().ignore();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    final Color iconColor = widget.isMine ? palette.onSurface : palette.primary;
    final Color activeTrackColor =
        widget.isMine ? palette.onSurface : palette.primary;
    final Color inactiveTrackColor = widget.isMine
        ? palette.onSurface.withValues(alpha: 0.3)
        : palette.subtitle.withValues(alpha: 0.3);

    final double progress = _duration.inMilliseconds > 0
        ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      width: 250,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Play / Pause Button
              GestureDetector(
                onTap: _togglePlay,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: widget.isMine
                        ? palette.onSurface.withValues(alpha: 0.12)
                        : palette.primary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: iconColor,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Waveform bars with seek gesture
              Expanded(
                child: GestureDetector(
                  onTapDown: (details) async {
                    if (_duration.inMilliseconds > 0) {
                      final RenderBox box = context.findRenderObject() as RenderBox;
                      final localOffset = details.localPosition;
                      final targetProgress =
                          (localOffset.dx / (box.size.width - 90)).clamp(0.0, 1.0);
                      final seekPos = Duration(
                          milliseconds:
                              (_duration.inMilliseconds * targetProgress).toInt());
                      setState(() => _position = seekPos);
                      await _player.seek(seekPos);
                    }
                  },
                  child: SizedBox(
                    height: 28,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: List.generate(_sampleWaveform.length, (idx) {
                        final barProgress = idx / _sampleWaveform.length;
                        final bool isPlayed = barProgress <= progress;
                        final double barHeight = 8 + (_sampleWaveform[idx] * 18);

                        return Container(
                          width: 2.5,
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: isPlayed ? activeTrackColor : inactiveTrackColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Playback Speed Pill Button (1x / 1.5x / 2x)
              GestureDetector(
                onTap: _cycleSpeed,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: widget.isMine
                        ? palette.onSurface.withValues(alpha: 0.12)
                        : palette.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${_speed == 1.0 ? '1' : _speed.toString()}x',
                    style: TextStyle(
                      color: iconColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Duration Row
          Padding(
            padding: const EdgeInsets.only(left: 48, right: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatDuration(_position),
                  style: TextStyle(
                    fontSize: 10,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: widget.isMine
                        ? palette.onSurface.withValues(alpha: 0.8)
                        : palette.subtitle,
                  ),
                ),
                Text(
                  _formatDuration(_duration),
                  style: TextStyle(
                    fontSize: 10,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: widget.isMine
                        ? palette.onSurface.withValues(alpha: 0.8)
                        : palette.subtitle,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
