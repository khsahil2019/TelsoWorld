import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// ---------------------------------------------------------------------------
/// 🎵 SelectedAudioTrack (Shared Model for Instagram-Style "Use Audio")
/// ---------------------------------------------------------------------------
class SelectedAudioTrack {
  final int sourceVideoId;
  final String audioId;
  final String audioTitle;
  final String audioArtist;
  final String audioUrl;
  final String coverImage;

  const SelectedAudioTrack({
    required this.sourceVideoId,
    required this.audioId,
    required this.audioTitle,
    required this.audioArtist,
    required this.audioUrl,
    this.coverImage = '',
  });
}

/// ---------------------------------------------------------------------------
/// 🔔 TelsoOutroTunePlayer
/// Plays the signature "Telso World" outro tune when a video completes.
/// ---------------------------------------------------------------------------
class TelsoOutroTunePlayer {
  TelsoOutroTunePlayer._();
  static final TelsoOutroTunePlayer instance = TelsoOutroTunePlayer._();

  VideoPlayerController? _tuneCtrl;
  bool _initializing = false;
  bool _initialized = false;

  Future<void> _ensureReady() async {
    if (_initialized && _tuneCtrl != null) return;
    if (_initializing) return;
    _initializing = true;
    try {
      final ctrl = VideoPlayerController.asset(
        'assets/audio/telso_world_outro.mp4',
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
      await ctrl.setLooping(false);
      await ctrl.setVolume(1.0);
      _tuneCtrl = ctrl;
      _initialized = true;
    } catch (_) {
      // Safe fallback if asset tune fails on emulator/device
    } finally {
      _initializing = false;
    }
  }

  Future<void> playOutro({bool isMuted = false}) async {
    if (isMuted) return;
    try {
      await _ensureReady();
      final ctrl = _tuneCtrl;
      if (ctrl == null || !_initialized) return;
      await ctrl.setVolume(1.0);
      await ctrl.seekTo(Duration.zero);
      await ctrl.play();
    } catch (_) {}
  }

  Future<void> stopOutro() async {
    try {
      final ctrl = _tuneCtrl;
      if (ctrl != null && _initialized && ctrl.value.isPlaying) {
        await ctrl.pause();
      }
    } catch (_) {}
  }
}

/// ---------------------------------------------------------------------------
/// ⏱️ TelsoVideoEndController
/// Watches video playback and triggers the Telso World outro card + tune
/// cleanly at the end of every video before looping back to 0:00.
/// ---------------------------------------------------------------------------
class TelsoVideoEndController {
  VideoPlayerController? _watched;
  VoidCallback? _listener;
  Timer? _outroTimer;
  bool _showingOutro = false;
  bool _endedOnce = false;

  void attach(
    VideoPlayerController controller, {
    required bool Function() isActive,
    required bool Function() isMuted,
    required bool Function() isManuallyPaused,
    required VoidCallback onShowOutro,
    required VoidCallback onHideOutro,
  }) {
    detach();
    _watched = controller;
    controller.setLooping(false);

    _listener = () {
      if (!controller.value.isInitialized) return;
      final duration = controller.value.duration;
      final pos = controller.value.position;

      if (duration.inMilliseconds < 600) return;

      // Reset end guard when user or loop restarts below 50%
      if (_endedOnce && pos < duration * 0.5) {
        _endedOnce = false;
      }

      final reachedEnd = pos >= duration - const Duration(milliseconds: 180) &&
          !controller.value.isPlaying;

      if (reachedEnd && !_endedOnce && !_showingOutro && isActive() && !isManuallyPaused()) {
        _endedOnce = true;
        _showingOutro = true;
        onShowOutro();
        TelsoOutroTunePlayer.instance.playOutro(isMuted: isMuted());

        _outroTimer?.cancel();
        _outroTimer = Timer(const Duration(milliseconds: 2150), () async {
          _showingOutro = false;
          onHideOutro();
          if (_watched == controller && controller.value.isInitialized) {
            await controller.seekTo(Duration.zero);
            if (isActive() && !isManuallyPaused()) {
              await controller.play();
            }
          }
        });
      }
    };

    controller.addListener(_listener!);
  }

  void cancel({VoidCallback? onHideOutro}) {
    _outroTimer?.cancel();
    _outroTimer = null;
    if (_showingOutro) {
      _showingOutro = false;
      onHideOutro?.call();
      TelsoOutroTunePlayer.instance.stopOutro();
    }
  }

  void detach() {
    cancel();
    if (_watched != null && _listener != null) {
      try {
        _watched!.removeListener(_listener!);
      } catch (_) {}
    }
    _watched = null;
    _listener = null;
    _endedOnce = false;
  }
}

/// ---------------------------------------------------------------------------
/// ⏱️ TelsoVideoTimerBar
/// Live running clock (`0:04 / 0:24`) + smooth scrubbable bottom progress bar.
/// ---------------------------------------------------------------------------
class TelsoVideoTimerBar extends StatelessWidget {
  final VideoPlayerController controller;
  final double bottomOffset;
  final bool showTimeBadge;

  const TelsoVideoTimerBar({
    super.key,
    required this.controller,
    this.bottomOffset = 0,
    this.showTimeBadge = true,
  });

  static String formatDuration(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final mins = totalSeconds ~/ 60;
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (!value.isInitialized) return const SizedBox.shrink();
        final duration = value.duration;
        final pos = value.position > duration ? duration : value.position;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showTimeBadge && duration.inMilliseconds > 0)
              Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24, width: 0.7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined, color: Color(0xFFFF2A6D), size: 12),
                      const SizedBox(width: 4),
                      Text(
                        '${formatDuration(pos)} / ${formatDuration(duration)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            SizedBox(
              height: 4,
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                padding: EdgeInsets.zero,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFFD70F64),
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white12,
                ),
              ),
            ),
            if (bottomOffset > 0) SizedBox(height: bottomOffset),
          ],
        );
      },
    );
  }
}

/// ---------------------------------------------------------------------------
/// ✨ TelsoVideoOutroOverlay
/// Displays animated Telso World logo + sonic branding at end of each video.
/// ---------------------------------------------------------------------------
class TelsoVideoOutroOverlay extends StatefulWidget {
  final String creatorHandle;
  const TelsoVideoOutroOverlay({super.key, this.creatorHandle = ''});

  @override
  State<TelsoVideoOutroOverlay> createState() => _TelsoVideoOutroOverlayState();
}

class _TelsoVideoOutroOverlayState extends State<TelsoVideoOutroOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..forward();
    _scaleAnim = Tween<double>(begin: 0.68, end: 1.0).animate(
      CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutBack),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cleanHandle = widget.creatorHandle.replaceAll('@', '').trim();
    return IgnorePointer(
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Container(
          color: Colors.black.withValues(alpha: 0.84),
          alignment: Alignment.center,
          child: ScaleTransition(
            scale: _scaleAnim,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Glowing Instagram-gradient ring around Telso World Logo
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFD70F64),
                        Color(0xFF833AB4),
                        Color(0xFFFD1D1D),
                        Color(0xFFFCAF45),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD70F64).withValues(alpha: 0.55),
                        blurRadius: 28,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Container(
                      width: 82,
                      height: 82,
                      color: const Color(0xFF0E0E14),
                      child: Image.asset(
                        'assets/icons/app_icon.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [Color(0xFFFF4081), Color(0xFFFFFFFF), Color(0xFF00E5FF)],
                  ).createShader(bounds),
                  child: const Text(
                    'TELSO WORLD',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3.2,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.graphic_eq_rounded, color: Color(0xFFFF2A6D), size: 16),
                    const SizedBox(width: 6),
                    Text(
                      cleanHandle.isNotEmpty ? '@$cleanHandle' : 'telso.world',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
