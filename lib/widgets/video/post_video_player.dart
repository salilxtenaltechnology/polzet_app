// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../api/api_config.dart';
import '../../core/constants/app_radius.dart';
import '../../models/posts/homefeed_posts_model.dart';
import '../image/app_cached_network_image.dart';
import 'fullscreen_video_player_screen.dart';

String _formatVideoDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 86400);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final secondsStr = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final minutesStr = minutes.toString().padLeft(2, '0');
    return '$hours:$minutesStr:$secondsStr';
  }
  return '$minutes:$secondsStr';
}

class PostVideoPlayer extends StatefulWidget {
  final HomeFeedVideo video;
  final String? postId;
  final String? userId;
  final String? username;
  final String? displayName;
  final String? userProfileImage;
  final String? description;
  final String? followingStatus;
  final bool initialIsLiked;
  final int initialLikesCount;
  final int initialCommentsCount;
  final int initialSharesCount;
  final int initialInspiredCount;
  final bool initialIsSaved;
  final bool fitFeedResolution;
  final ValueChanged<String>? onFollowStatusChanged;
  final void Function(bool isLiked, int likesCount)? onLikeChanged;
  final ValueChanged<int>? onCommentsCountChanged;
  final ValueChanged<bool>? onSaveChanged;

  const PostVideoPlayer({
    super.key,
    required this.video,
    this.postId,
    this.userId,
    this.username,
    this.displayName,
    this.userProfileImage,
    this.description,
    this.followingStatus,
    this.initialIsLiked = false,
    this.initialLikesCount = 0,
    this.initialCommentsCount = 0,
    this.initialSharesCount = 0,
    this.initialInspiredCount = 0,
    this.initialIsSaved = false,
    this.fitFeedResolution = false,
    this.onFollowStatusChanged,
    this.onLikeChanged,
    this.onCommentsCountChanged,
    this.onSaveChanged,
  });

  static Future<void> openReelsFullscreen(BuildContext context) async {
    _PostVideoPlayerState._currentlyPlaying?._pauseFromCoordinator();
    await Navigator.of(context).push<FullscreenVideoResult>(
      MaterialPageRoute(
        builder: (_) => const FullscreenVideoPlayerScreen(initialMuted: false),
      ),
    );
  }

  @override
  State<PostVideoPlayer> createState() => _PostVideoPlayerState();
}

class _PostVideoPlayerState extends State<PostVideoPlayer> {
  static _PostVideoPlayerState? _currentlyPlaying;

  VideoPlayerController? _controller;
  Future<bool>? _initializingFuture;
  bool _isInitializing = false;
  bool _hasError = false;
  bool _isMuted = true;
  bool _showControls = true;
  bool _isFullscreenOpen = false;
  bool _hasAutoPlayed = false;
  bool _userPaused = false;
  bool _pausedByVisibility = false;
  double _lastVisibleFraction = 0.0;

  String get _videoUrl => widget.video.resolvedVideoUrl(ApiConfig.baseUrlImage);

  String get _thumbnailUrl =>
      widget.video.resolvedThumbnailUrl(ApiConfig.baseUrlImage);

  Duration get _fallbackDuration =>
      Duration(milliseconds: (widget.video.duration * 1000).round());

  @override
  void didUpdateWidget(covariant PostVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video.videoUrl != widget.video.videoUrl) {
      _disposeController();
      _hasError = false;
      _isInitializing = false;
      _showControls = true;
      _hasAutoPlayed = false;
      _userPaused = false;
      _pausedByVisibility = false;

      if (_videoUrl.isNotEmpty &&
          _lastVisibleFraction >= 0.6 &&
          !_isFullscreenOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_hasAutoPlayed &&
              !_userPaused &&
              _lastVisibleFraction >= 0.6 &&
              !_isFullscreenOpen) {
            _hasAutoPlayed = true;
            _autoPlayVideo();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    if (_currentlyPlaying == this) {
      _currentlyPlaying = null;
    }
    _initializingFuture = null;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerUpdated);
      controller.dispose();
    }
  }

  void _pauseFromCoordinator() {
    if (!mounted) return;
    if (_currentlyPlaying == this) {
      _currentlyPlaying = null;
    }
    final controller = _controller;
    if (controller != null &&
        controller.value.isInitialized &&
        controller.value.isPlaying) {
      controller.pause();
    }
    _pausedByVisibility = false;
    setState(() {
      _showControls = true;
    });
  }

  void _onControllerUpdated() {
    if (!mounted || _isFullscreenOpen) return;
    final controller = _controller;
    if (controller == null) return;

    final value = controller.value;
    if (value.hasError && !_hasError) {
      _hasError = true;
      _isInitializing = false;
      _showControls = true;
    }

    if (isVideoPlayerEnded(value)) {
      if (_currentlyPlaying == this) {
        _currentlyPlaying = null;
      }
      _pausedByVisibility = false;
      _showControls = true;
    }

    setState(() {});
  }

  VideoPlayerController _createOrGetController() {
    if (_controller != null) return _controller!;
    final controller = VideoPlayerController.networkUrl(Uri.parse(_videoUrl));
    controller.addListener(_onControllerUpdated);
    _controller = controller;
    return controller;
  }

  Future<bool> _ensureInitialized() async {
    if (_videoUrl.isEmpty) return false;
    final controller = _createOrGetController();
    if (controller.value.isInitialized) return true;
    if (_initializingFuture != null) return _initializingFuture!;

    setState(() {
      _isInitializing = true;
      _hasError = false;
    });

    final Future<bool> initFuture = () async {
      try {
        await controller.initialize();
        if (!mounted || _controller != controller) return false;
        await controller.setVolume(_isMuted ? 0.0 : 1.0);
        if (!mounted || _controller != controller) return false;
        setState(() {
          _isInitializing = false;
        });
        return true;
      } catch (e) {
        debugPrint('Error initializing video player: $e');
        if (mounted && _controller == controller) {
          setState(() {
            _isInitializing = false;
            _hasError = true;
            _showControls = true;
          });
        }
        return false;
      } finally {
        if (_controller == controller) {
          _initializingFuture = null;
        }
      }
    }();

    _initializingFuture = initFuture;
    return initFuture;
  }

  Future<void> _autoPlayVideo() async {
    final ok = await _ensureInitialized();
    if (!ok ||
        !mounted ||
        _isFullscreenOpen ||
        _userPaused ||
        _lastVisibleFraction < 0.25) {
      return;
    }
    await _startPlayback();
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    _lastVisibleFraction = info.visibleFraction;
    if (!mounted || _isFullscreenOpen || _videoUrl.isEmpty) return;

    final controller = _controller;
    final bool isPlaying = controller?.value.isPlaying ?? false;
    final bool isEnded = isVideoPlayerEnded(controller?.value);

    if (info.visibleFraction >= 0.6) {
      if (!_hasAutoPlayed &&
          !_userPaused &&
          !isEnded &&
          !isPlaying &&
          !_isInitializing &&
          !_hasError) {
        _hasAutoPlayed = true;
        _autoPlayVideo();
      } else if (_pausedByVisibility &&
          !_userPaused &&
          !isEnded &&
          controller != null &&
          controller.value.isInitialized &&
          !isPlaying) {
        _pausedByVisibility = false;
        _startPlayback();
      }
    } else if (info.visibleFraction < 0.25) {
      if (isPlaying) {
        _pausedByVisibility = true;
        controller!.pause();
        setState(() {
          _showControls = true;
        });
      }
    }
  }

  Future<void> _togglePlayPause() async {
    if (_videoUrl.isEmpty) return;

    if (_hasError) {
      _disposeController();
      _hasError = false;
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      _hasAutoPlayed = true;
      _userPaused = false;
      _pausedByVisibility = false;
      final initialized = await _ensureInitialized();
      if (!initialized || !mounted) return;
      await _startPlayback();
      return;
    }

    if (controller.value.isPlaying) {
      _userPaused = true;
      _pausedByVisibility = false;
      if (_currentlyPlaying == this) {
        _currentlyPlaying = null;
      }
      await controller.pause();
      if (mounted) {
        setState(() {
          _showControls = true;
        });
      }
    } else {
      _userPaused = false;
      _pausedByVisibility = false;
      if (isVideoPlayerEnded(controller.value)) {
        await controller.seekTo(Duration.zero);
      }
      await _startPlayback();
    }
  }

  Future<void> _startPlayback() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (_currentlyPlaying != null && _currentlyPlaying != this) {
      _currentlyPlaying!._pauseFromCoordinator();
    }
    _currentlyPlaying = this;

    await controller.setVolume(_isMuted ? 0.0 : 1.0);
    await controller.play();
    _showControls = false;
    if (mounted) setState(() {});
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
    });
    _controller?.setVolume(_isMuted ? 0.0 : 1.0);
  }

  Future<void> _openFullscreen() async {
    if (_videoUrl.isEmpty) return;

    if (_currentlyPlaying != null && _currentlyPlaying != this) {
      _currentlyPlaying!._pauseFromCoordinator();
    }

    final controller = _createOrGetController();
    _isFullscreenOpen = true;

    final result = await Navigator.of(context).push<FullscreenVideoResult>(
      MaterialPageRoute(
        builder: (_) => FullscreenVideoPlayerScreen(
          controller: controller,
          initialVideoUrl: _videoUrl,
          thumbnailUrl: _thumbnailUrl,
          fallbackDuration: _fallbackDuration,
          fallbackAspectRatio: widget.video.aspectRatio,
          initialMuted: _isMuted,
          initialPostId: widget.postId,
          initialUserId: widget.userId,
          initialUsername: widget.username,
          initialDisplayName: widget.displayName,
          initialUserProfileImage: widget.userProfileImage,
          initialDescription: widget.description,
          initialFollowingStatus: widget.followingStatus,
          initialIsLiked: widget.initialIsLiked,
          initialLikesCount: widget.initialLikesCount,
          initialCommentsCount: widget.initialCommentsCount,
          initialSharesCount: widget.initialSharesCount,
          initialInspiredCount: widget.initialInspiredCount,
          initialIsSaved: widget.initialIsSaved,
          onFollowStatusChanged: widget.onFollowStatusChanged,
          onLikeChanged: widget.onLikeChanged,
          onCommentsCountChanged: widget.onCommentsCountChanged,
          onSaveChanged: widget.onSaveChanged,
        ),
      ),
    );

    _isFullscreenOpen = false;
    if (!mounted) return;

    if (result != null) {
      _isMuted = result.isMuted;
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
    }

    if (controller.value.isPlaying) {
      _currentlyPlaying = this;
      _userPaused = false;
      _showControls = false;
    } else {
      if (_currentlyPlaying == this) {
        _currentlyPlaying = null;
      }
      _showControls = true;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final bool isInitialized = controller?.value.isInitialized ?? false;
    final bool isPlaying = controller?.value.isPlaying ?? false;
    final bool isBuffering = controller?.value.isBuffering ?? false;
    final bool isEnded = isVideoPlayerEnded(controller?.value);

    final Duration totalDuration =
        (isInitialized && controller!.value.duration > Duration.zero)
        ? controller.value.duration
        : _fallbackDuration;

    final Duration currentPosition = isInitialized
        ? controller!.value.position
        : Duration.zero;

    final double maxMs = totalDuration.inMilliseconds > 0
        ? totalDuration.inMilliseconds.toDouble()
        : 1.0;

    final double currentMs = isEnded
        ? maxMs
        : currentPosition.inMilliseconds.toDouble().clamp(0.0, maxMs);

    final double rawAspectRatio =
        (isInitialized && controller!.value.aspectRatio > 0)
        ? controller.value.aspectRatio
        : widget.video.aspectRatio;
    final double displayAspectRatio = widget.fitFeedResolution
        ? (widget.video.hasResolution
              ? widget.video.feedAspectRatio()
              : (rawAspectRatio < 1.0
                    ? rawAspectRatio.clamp(0.8, 1.0)
                    : rawAspectRatio.clamp(1.0, 1.91)))
        : rawAspectRatio.clamp(0.75, 1.9);

    final bool controlsVisible =
        _showControls || !isPlaying || isEnded || _isInitializing || _hasError;

    final bool isProcessing = widget.video.isProcessing;

    final Widget videoSurface = AspectRatio(
      aspectRatio: displayAspectRatio,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isProcessing ? null : _togglePlayPause,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            if (_thumbnailUrl.isNotEmpty)
              AppCachedNetworkImage(
                imageUrl: _thumbnailUrl,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                showSpinnerPlaceholder: true,
              )
            else if (!widget.fitFeedResolution)
              Container(
                color: Colors.black87,
                child: const Center(
                  child: Icon(
                    Icons.videocam_outlined,
                    color: Colors.white54,
                    size: 40,
                  ),
                ),
              )
            else
              Container(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withOpacity(0.08),
                child: Center(
                  child: Icon(
                    Icons.videocam_outlined,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withOpacity(0.45),
                    size: 40,
                  ),
                ),
              ),

            if (isInitialized)
              widget.fitFeedResolution
                  ? ClipRect(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: 1000 * rawAspectRatio,
                          height: 1000,
                          child: VideoPlayer(controller!),
                        ),
                      ),
                    )
                  : Center(
                      child: AspectRatio(
                        aspectRatio: controller!.value.aspectRatio > 0
                            ? controller.value.aspectRatio
                            : displayAspectRatio,
                        child: VideoPlayer(controller),
                      ),
                    ),

            // Bottom gradient for control legibility
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 90,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: controlsVisible ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 220),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withOpacity(0.3),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  if (isProcessing)
                    Center(
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14.w,
                          vertical: 8.h,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.65),
                          borderRadius: BorderRadius.circular(20.r),
                        ),
                        child: Text(
                          widget.video.processingProgress > 0
                              ? 'Processing video (${widget.video.processingProgress}%)...'
                              : 'Processing video...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    // Center Play / Pause / Buffering button
                    Center(
                      child: AnimatedOpacity(
                        opacity: controlsVisible || isBuffering ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: IgnorePointer(
                          ignoring: !controlsVisible && !isBuffering,
                          child: GestureDetector(
                            onTap: _togglePlayPause,
                            child: Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.45),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child:
                                    (_isInitializing ||
                                        (isBuffering && isPlaying))
                                    ? SizedBox(
                                        width: 24.w,
                                        height: 24.w,
                                        child: const CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        _hasError
                                            ? Icons.refresh_rounded
                                            : isEnded
                                            ? Icons.replay_rounded
                                            : (isPlaying
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded),
                                        color: Colors.white,
                                        size: 30,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Bottom controls
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 5,
                      child: AnimatedOpacity(
                        opacity: controlsVisible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 220),
                        child: IgnorePointer(
                          ignoring: !controlsVisible,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${_formatVideoDuration(Duration(milliseconds: currentMs.round()))}/${_formatVideoDuration(totalDuration)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                      shadows: [
                                        Shadow(
                                          color: Colors.black45,
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _toggleMute,
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 4.w,
                                        vertical: 2.h,
                                      ),
                                      child: Icon(
                                        _isMuted
                                            ? Icons.volume_off_outlined
                                            : Icons.volume_up_outlined,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _openFullscreen,
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 2.w,
                                        vertical: 2.h,
                                      ),
                                      child: const Icon(
                                        Icons.fullscreen_rounded,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );

    return VisibilityDetector(
      key: ObjectKey(this),
      onVisibilityChanged: _onVisibilityChanged,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: widget.fitFeedResolution
            ? SizedBox(
                width: double.infinity,
                child: videoSurface,
              )
            : Container(
                width: double.infinity,
                color: Colors.black,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: 360.h),
                  child: videoSurface,
                ),
              ),
      ),
    );
  }
}
