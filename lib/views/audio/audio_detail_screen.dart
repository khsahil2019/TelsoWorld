import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:telsoworld/core/constants/api_endpoints.dart';
import 'package:telsoworld/core/constants/app_colors.dart';
import 'package:telsoworld/core/services/session_token_store.dart';
import 'package:telsoworld/core/widgets/telso_video_player_overlays.dart';
import 'package:telsoworld/views/profile/profile_reels_viewer_screen.dart';
import 'package:telsoworld/views/upload/reel_upload_view.dart';
import 'package:video_player/video_player.dart';

/// ---------------------------------------------------------------------------
/// 🎵 AudioDetailScreen (Instagram-Style Sound / "Use Audio" Discovery Page)
/// ---------------------------------------------------------------------------
class AudioDetailScreen extends StatefulWidget {
  final String audioOrVideoId;
  final String initialTitle;
  final String initialArtist;
  final String initialAudioUrl;
  final String initialCoverUrl;

  const AudioDetailScreen({
    super.key,
    required this.audioOrVideoId,
    this.initialTitle = '',
    this.initialArtist = '',
    this.initialAudioUrl = '',
    this.initialCoverUrl = '',
  });

  @override
  State<AudioDetailScreen> createState() => _AudioDetailScreenState();
}

class _AudioDetailScreenState extends State<AudioDetailScreen>
    with SingleTickerProviderStateMixin {
  bool _loading = true;
  String? _error;

  int _sourceVideoId = 0;
  String _audioId = '';
  String _audioTitle = '';
  String _audioArtist = '';
  String _audioUrl = '';
  String _coverUrl = '';
  int _reelsCount = 0;
  List<Map<String, dynamic>> _videos = [];

  VideoPlayerController? _audioController;
  bool _audioReady = false;
  bool _isPlaying = false;
  late final AnimationController _discAnim;

  @override
  void initState() {
    super.initState();
    _audioTitle = widget.initialTitle;
    _audioArtist = widget.initialArtist;
    _audioUrl = widget.initialAudioUrl;
    _coverUrl = widget.initialCoverUrl;
    _discAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _fetchAudioDetails();
  }

  @override
  void dispose() {
    _audioController?.dispose();
    _discAnim.dispose();
    super.dispose();
  }

  Future<void> _fetchAudioDetails() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final token = await SessionTokenStore.getToken();
      final res = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}${ApiEndpoints.audioDetail}/${widget.audioOrVideoId}'),
            headers: {
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        final aud = j['audio'] as Map<String, dynamic>? ?? {};
        final list = (j['videos'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];

        if (mounted) {
          setState(() {
            _sourceVideoId = int.tryParse(aud['source_video_id']?.toString() ?? '') ??
                int.tryParse(widget.audioOrVideoId.replaceAll('audio_', '')) ??
                0;
            _audioId = aud['audio_id']?.toString() ?? widget.audioOrVideoId;
            _audioTitle = aud['audio_title']?.toString().isNotEmpty == true
                ? aud['audio_title'].toString()
                : (_audioTitle.isNotEmpty ? _audioTitle : 'Original Audio');
            _audioArtist = aud['audio_artist']?.toString().isNotEmpty == true
                ? aud['audio_artist'].toString()
                : (aud['creator_username']?.toString() ?? _audioArtist);
            _audioUrl = aud['audio_url']?.toString().isNotEmpty == true
                ? ApiEndpoints.mediaUrl(aud['audio_url'].toString())
                : _audioUrl;
            _coverUrl = aud['cover_image']?.toString().isNotEmpty == true
                ? ApiEndpoints.mediaUrl(aud['cover_image'].toString())
                : _coverUrl;
            _reelsCount = int.tryParse(aud['reels_count']?.toString() ?? '') ?? list.length;
            _videos = list;
            _loading = false;
          });
          _initAudioPreview();
        }
      } else {
        throw Exception('Could not load audio track (${res.statusCode})');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _initAudioPreview() async {
    if (_audioUrl.isEmpty) return;
    final uri = Uri.tryParse(_audioUrl);
    if (uri == null || !uri.hasScheme) return;

    try {
      await _audioController?.dispose();
      final ctrl = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(1.0);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _audioController = ctrl;
      setState(() => _audioReady = true);
    } catch (_) {}
  }

  Future<void> _togglePreviewPlayback() async {
    final ctrl = _audioController;
    if (ctrl == null || !_audioReady) return;
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
      _discAnim.stop();
      setState(() => _isPlaying = false);
    } else {
      await ctrl.play();
      _discAnim.repeat();
      setState(() => _isPlaying = true);
    }
  }

  Future<void> _onUseAudioTap() async {
    if (_audioController != null && _audioController!.value.isPlaying) {
      await _audioController!.pause();
      _discAnim.stop();
      setState(() => _isPlaying = false);
    }

    if (!mounted) return;
    final track = SelectedAudioTrack(
      sourceVideoId: _sourceVideoId,
      audioId: _audioId.isNotEmpty ? _audioId : 'audio_$_sourceVideoId',
      audioTitle: _audioTitle.isNotEmpty ? _audioTitle : 'Original Audio',
      audioArtist: _audioArtist,
      audioUrl: _audioUrl,
      coverImage: _coverUrl,
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReelUploadScreen(
          initialMode: 'reel',
          preselectedAudio: track,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? Colors.black : Colors.white;
    final cardBg = isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA);
    final textColor = isDark ? Colors.white : const Color(0xFF121212);
    final subColor = isDark ? const Color(0xFF8E8E8E) : const Color(0xFF737373);
    final borderColor = isDark ? const Color(0xFF262626) : const Color(0xFFEFEFEF);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textColor, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Audio',
          style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // 🎵 Top Audio Header Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    // Album Cover / Rotating Vinyl
                    RotationTransition(
                      turns: _discAnim,
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            colors: [Color(0xFFD70F64), Color(0xFF833AB4)],
                          ),
                          border: Border.all(color: borderColor, width: 1.5),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: _coverUrl.isNotEmpty
                              ? Image.network(
                                  _coverUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.music_note_rounded,
                                    color: Colors.white,
                                    size: 36,
                                  ),
                                )
                              : const Icon(
                                  Icons.music_note_rounded,
                                  color: Colors.white,
                                  size: 36,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _audioTitle.isNotEmpty ? _audioTitle : 'Original Audio',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _audioArtist.isNotEmpty
                                ? 'Original audio by @${_audioArtist.replaceAll('@', '')}'
                                : 'Telso World Sound',
                            style: TextStyle(color: subColor, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primaryPink.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$_reelsCount ${_reelsCount == 1 ? "Reel" : "Reels"} using this audio',
                              style: const TextStyle(
                                color: AppColors.primaryPink,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Audio Preview Play/Pause Bar
                if (_audioUrl.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: _audioReady ? _togglePreviewPlayback : null,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryPink,
                              shape: BoxShape.circle,
                            ),
                            child: !_audioReady
                                ? const Padding(
                                    padding: EdgeInsets.all(9),
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : Icon(
                                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _audioReady && _audioController != null
                              ? ValueListenableBuilder<VideoPlayerValue>(
                                  valueListenable: _audioController!,
                                  builder: (_, val, __) {
                                    final dur = val.duration.inMilliseconds > 0
                                        ? val.duration
                                        : const Duration(seconds: 1);
                                    final progress = (val.position.inMilliseconds / dur.inMilliseconds)
                                        .clamp(0.0, 1.0);
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        LinearProgressIndicator(
                                          value: progress,
                                          backgroundColor: isDark ? Colors.white12 : Colors.black12,
                                          color: AppColors.primaryPink,
                                          minHeight: 4,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${TelsoVideoTimerBar.formatDuration(val.position)} / ${TelsoVideoTimerBar.formatDuration(val.duration)}',
                                          style: TextStyle(color: subColor, fontSize: 11),
                                        ),
                                      ],
                                    );
                                  },
                                )
                              : Text(
                                  'Loading audio preview...',
                                  style: TextStyle(color: subColor, fontSize: 12),
                                ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 14),

                // 🌟 Primary Instagram-style "Use Audio" CTA Button
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _onUseAudioTap,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3897F0),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.music_note_rounded, color: Colors.white, size: 20),
                    label: const Text(
                      'Use Audio',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 🎬 Grid of Reels using this audio
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPink))
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: TextStyle(color: subColor),
                        ),
                      )
                    : _videos.isEmpty
                        ? Center(
                            child: Text(
                              'Be the first to create a reel with this audio!',
                              style: TextStyle(color: subColor),
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.all(2),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 2,
                              mainAxisSpacing: 2,
                              childAspectRatio: 9 / 16,
                            ),
                            itemCount: _videos.length,
                            itemBuilder: (_, index) {
                              final v = _videos[index];
                              final thumbRaw = (v['thumbnail_url'] ?? v['image'] ?? v['photo_url'] ?? '').toString();
                              final thumb = thumbRaw.isNotEmpty ? ApiEndpoints.mediaUrl(thumbRaw) : '';
                              final views = int.tryParse(v['view_count']?.toString() ?? '0') ?? 0;

                              return GestureDetector(
                                onTap: () {
                                  if (_audioController != null && _audioController!.value.isPlaying) {
                                    _audioController!.pause();
                                    _discAnim.stop();
                                    setState(() => _isPlaying = false);
                                  }
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => ProfileReelsViewerScreen(
                                        videos: _videos,
                                        initialIndex: index,
                                      ),
                                    ),
                                  );
                                },
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Container(
                                      color: isDark ? const Color(0xFF181820) : const Color(0xFFEFEFEF),
                                      child: thumb.isNotEmpty
                                          ? Image.network(
                                              thumb,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => const Icon(
                                                Icons.play_circle_outline_rounded,
                                                color: Colors.white54,
                                                size: 32,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.play_circle_outline_rounded,
                                              color: Colors.white54,
                                              size: 32,
                                            ),
                                    ),
                                    Positioned(
                                      bottom: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.55),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 12),
                                            const SizedBox(width: 2),
                                            Text(
                                              '$views',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
