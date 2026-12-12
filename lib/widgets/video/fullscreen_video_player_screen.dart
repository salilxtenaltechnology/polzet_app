// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../api/api_config.dart';
import '../../api/api_service.dart';
import '../../api/services/like/like_service.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icons.dart';
import '../../core/utils/bottomsheet_util.dart';
import '../../gen/assets.gen.dart';
import '../../models/posts/homefeed_posts_model.dart';
import '../../models/posts/single_post_model.dart';
import '../../models/posts/user_post_model.dart';
import '../../provider/user_provider.dart';
import '../../screens/home/profile/profile_screen.dart';
import '../../screens/home/profile/public/public_profile_screen.dart';
import '../../screens/home/search/posts/single_post_details.dart';
import '../button/back_button.dart';
import '../button/chase/fullscreen_toggle_chase_button.dart';
import '../expandable_description_with_hashtags.dart';
import '../image/app_cached_network_image.dart';
import '../show_toast.dart';

bool isVideoPlayerEnded(VideoPlayerValue? value) {
  if (value == null || !value.isInitialized) return false;
  if (value.isCompleted) return true;
  return value.duration > Duration.zero &&
      !value.isPlaying &&
      value.position >= value.duration;
}

SliderThemeData _videoSliderTheme({
  double overlayRadius = 12.0,
}) {
  return SliderThemeData(
    trackHeight: 2,
    activeTrackColor: AppColors.primaryColor,
    inactiveTrackColor: Colors.white.withOpacity(0.85),
    thumbColor: Colors.transparent,
    overlayColor: AppColors.primaryColor.withOpacity(0.22),
    thumbShape: SliderComponentShape.noThumb,
    overlayShape: RoundSliderOverlayShape(overlayRadius: overlayRadius),
    trackShape: const _FullWidthRoundedSliderTrackShape(),
  );
}

class _FullWidthRoundedSliderTrackShape extends RoundedRectSliderTrackShape {
  const _FullWidthRoundedSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final double trackHeight = sliderTheme.trackHeight ?? 2.0;
    final double trackLeft = offset.dx;
    final double trackTop =
        offset.dy + (parentBox.size.height - trackHeight) / 2;
    final double trackWidth = parentBox.size.width.clamp(
      0.0,
      double.infinity,
    );
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }
}

class FullscreenVideoResult {
  final bool isMuted;
  const FullscreenVideoResult({required this.isMuted});
}

class _FullscreenReelItem {
  final String? postId;
  final String? userId;
  final String username;
  final String displayName;
  final String? userProfileImage;
  final String description;
  String followingStatus;
  bool isLiked;
  int likesCount;
  int commentsCount;
  int sharesCount;
  int inspiredCount;
  bool isSaved;
  bool isLikeLoading = false;
  bool isSaveLoading = false;
  final String videoUrl;
  final String thumbnailUrl;
  final Duration fallbackDuration;
  final double fallbackAspectRatio;

  _FullscreenReelItem({
    this.postId,
    this.userId,
    this.username = '',
    this.displayName = '',
    this.userProfileImage,
    this.description = '',
    this.followingStatus = 'none',
    this.isLiked = false,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.inspiredCount = 0,
    this.isSaved = false,
    required this.videoUrl,
    required this.thumbnailUrl,
    required this.fallbackDuration,
    required this.fallbackAspectRatio,
  });
}

class _ReelControllerEntry {
  final VideoPlayerController controller;
  bool isInitializing = false;
  bool hasError = false;
  VoidCallback? listener;

  _ReelControllerEntry(this.controller);
}

class FullscreenVideoPlayerScreen extends StatefulWidget {
  final VideoPlayerController? controller;
  final String initialVideoUrl;
  final String thumbnailUrl;
  final Duration fallbackDuration;
  final double fallbackAspectRatio;
  final bool initialMuted;
  final bool loadInitialFromPost;
  final String? initialPostId;
  final String? initialUserId;
  final String? initialUsername;
  final String? initialDisplayName;
  final String? initialUserProfileImage;
  final String? initialDescription;
  final String? initialFollowingStatus;
  final bool initialIsLiked;
  final int initialLikesCount;
  final int initialCommentsCount;
  final int initialSharesCount;
  final int initialInspiredCount;
  final bool initialIsSaved;
  final ValueChanged<String>? onFollowStatusChanged;
  final void Function(bool isLiked, int likesCount)? onLikeChanged;
  final ValueChanged<int>? onCommentsCountChanged;
  final ValueChanged<bool>? onSaveChanged;

  const FullscreenVideoPlayerScreen({
    super.key,
    this.controller,
    this.initialVideoUrl = '',
    this.thumbnailUrl = '',
    this.fallbackDuration = Duration.zero,
    this.fallbackAspectRatio = 9 / 16,
    this.initialMuted = false,
    this.loadInitialFromPost = false,
    this.initialPostId,
    this.initialUserId,
    this.initialUsername,
    this.initialDisplayName,
    this.initialUserProfileImage,
    this.initialDescription,
    this.initialFollowingStatus,
    this.initialIsLiked = false,
    this.initialLikesCount = 0,
    this.initialCommentsCount = 0,
    this.initialSharesCount = 0,
    this.initialInspiredCount = 0,
    this.initialIsSaved = false,
    this.onFollowStatusChanged,
    this.onLikeChanged,
    this.onCommentsCountChanged,
    this.onSaveChanged,
  });

  @override
  State<FullscreenVideoPlayerScreen> createState() =>
      _FullscreenVideoPlayerScreenState();
}

class _FullscreenVideoPlayerScreenState
    extends State<FullscreenVideoPlayerScreen> {
  static const int _reelsPageSize = 8;

  final ApiService _apiService = ApiService();
  final PageController _pageController = PageController();
  final List<_FullscreenReelItem> _items = [];
  final Map<int, _ReelControllerEntry> _reelControllers = {};
  final Set<String> _seenPostIds = {};
  final Set<String> _seenVideoUrls = {};
  final Map<String, String> _userFollowStatusOverrides = {};

  late bool _isMuted;
  int _currentPage = 0;
  final bool _isLandscape = false;
  bool _page0Initializing = false;
  bool _page0Error = false;
  bool _showControls = false;
  bool _isDraggingSlider = false;
  double _sliderDragMs = 0.0;
  Timer? _hideTimer;

  bool _hasRequestedReels = false;
  bool _isFetchingReels = false;
  bool _hasMoreReels = true;
  bool _reelsLoadFailed = false;
  bool _isLoadingInitialPost = false;
  bool _initialPostLoadFailed = false;
  int _nextPage = 1;

  String _resolveUserDisplayName(HomeFeedUser user) {
    final first = user.firstName?.trim() ?? '';
    final last = user.lastName?.trim() ?? '';
    final full = '$first $last'.trim();
    if (full.isNotEmpty) return full;
    return user.username.trim();
  }

  String _resolveProfileImageUrl(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty || trimmed == 'null') return '';
    if (trimmed.startsWith('http') ||
        trimmed.startsWith('data:image') ||
        trimmed.startsWith('assets/')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '${ApiConfig.baseUrlImage}$trimmed';
    }
    return '${ApiConfig.baseUrlImage}/$trimmed';
  }

  String _resolveFollowingStatus(
    HomeFeedPost post,
    Map<String, dynamic>? rawPost,
  ) {
    final userId = post.user.userid.trim();
    if (userId.isNotEmpty && _userFollowStatusOverrides.containsKey(userId)) {
      return _userFollowStatusOverrides[userId]!;
    }

    final direct = post.followingStatus.trim();
    if (direct.isNotEmpty && direct.toLowerCase() != 'none') {
      return direct;
    }

    final rawUser = rawPost?['user'];
    if (rawUser is Map) {
      final isChasing = rawUser['is_chasing'] == true;
      final isFollowing = rawUser['is_following'] == true;
      if (isChasing && isFollowing) return 'both';
      if (isChasing) return 'following';
      if (isFollowing) return 'follower';
    }
    return direct.isNotEmpty ? direct : 'none';
  }

  bool get _hasBorrowedPage0 => widget.controller != null;
  bool get _hasInitialVideoPage0 =>
      _hasBorrowedPage0 || widget.initialVideoUrl.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _isMuted = widget.initialMuted;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    if (_hasInitialVideoPage0) {
      final initialUsername = widget.initialUsername?.trim() ?? '';
      final initialDisplayName =
          (widget.initialDisplayName?.trim().isNotEmpty ?? false)
          ? widget.initialDisplayName!.trim()
          : initialUsername;
      final initialVideoUrl = widget.initialVideoUrl.trim();
      _items.add(
        _FullscreenReelItem(
          postId: widget.initialPostId,
          userId: widget.initialUserId,
          username: initialUsername,
          displayName: initialDisplayName,
          userProfileImage: _resolveProfileImageUrl(
            widget.initialUserProfileImage,
          ),
          description: widget.initialDescription?.trim() ?? '',
          followingStatus:
              (widget.initialFollowingStatus?.trim().isNotEmpty ?? false)
              ? widget.initialFollowingStatus!.trim()
              : 'none',
          isLiked: widget.initialIsLiked,
          likesCount: widget.initialLikesCount,
          commentsCount: widget.initialCommentsCount,
          sharesCount: widget.initialSharesCount,
          inspiredCount: widget.initialInspiredCount,
          isSaved: widget.initialIsSaved,
          videoUrl: initialVideoUrl,
          thumbnailUrl: widget.thumbnailUrl,
          fallbackDuration: widget.fallbackDuration,
          fallbackAspectRatio: widget.fallbackAspectRatio,
        ),
      );
      if (widget.initialPostId != null && widget.initialPostId!.isNotEmpty) {
        _seenPostIds.add(widget.initialPostId!);
      }
      if (initialVideoUrl.isNotEmpty) {
        _seenVideoUrls.add(initialVideoUrl);
      }

      if (_hasBorrowedPage0) {
        widget.controller!.addListener(_onPage0ControllerUpdate);
        _initAndPlayPage0();
      } else {
        _ensureReelInitializedAndPlay(0, autoPlay: true);
      }
    } else if (widget.loadInitialFromPost &&
        (widget.initialPostId?.trim().isNotEmpty ?? false)) {
      _loadInitialFlickFromPost();
    } else {
      _loadMoreReels();
    }
  }

  Future<void> _loadInitialFlickFromPost() async {
    final postId = widget.initialPostId?.trim() ?? '';
    final cleanUsername = widget.initialUsername?.trim() ?? '';
    if (postId.isEmpty) {
      await _loadMoreReels();
      return;
    }

    setState(() {
      _isLoadingInitialPost = true;
      _initialPostLoadFailed = false;
    });

    try {
      _FullscreenReelItem? loadedItem;
      String fallbackUsername = cleanUsername;
      String fallbackPostId = postId;

      if (cleanUsername.isNotEmpty && cleanUsername != 'user') {
        final SinglePostModel post = await _apiService.getSinglePost(
          cleanUsername,
          postId,
        );
        fallbackUsername = post.user.username.isNotEmpty
            ? post.user.username
            : cleanUsername;
        fallbackPostId = post.id.isNotEmpty ? post.id : postId;

        final video = post.video;
        if (video != null && video.hasPlayableVideo) {
          final resolvedVideoUrl = video.resolvedVideoUrl(
            ApiConfig.baseUrlImage,
          );
          if (resolvedVideoUrl.isNotEmpty) {
            final full = '${post.firstName} ${post.lastName}'.trim();
            final username = fallbackUsername.trim();
            loadedItem = _FullscreenReelItem(
              postId: fallbackPostId,
              userId: post.user.uuid.trim().isNotEmpty
                  ? post.user.uuid.trim()
                  : null,
              username: username,
              displayName: full.isNotEmpty ? full : username,
              userProfileImage: _resolveProfileImageUrl(
                post.user.profileImage.isNotEmpty
                    ? post.user.profileImage
                    : post.profileImage,
              ),
              description: post.description.trim(),
              followingStatus: post.followingStatus.trim().isNotEmpty
                  ? post.followingStatus.trim()
                  : 'none',
              isLiked: post.isLiked,
              likesCount: post.likesCount,
              commentsCount: post.commentsCount,
              sharesCount: post.sharesCount,
              inspiredCount: post.inspiredCount,
              isSaved: post.isSaved,
              videoUrl: resolvedVideoUrl,
              thumbnailUrl: video.resolvedThumbnailUrl(ApiConfig.baseUrlImage),
              fallbackDuration: Duration(
                milliseconds: (video.duration * 1000).round(),
              ),
              fallbackAspectRatio: video.aspectRatio,
            );
          }
        }
      } else {
        final UserPostModel? post = await _apiService.fetchSinglePost(postId);
        if (post != null) {
          fallbackUsername = post.user.trim().isNotEmpty
              ? post.user.trim()
              : cleanUsername;
          fallbackPostId = post.id.trim().isNotEmpty
              ? post.id.trim()
              : postId;
          final video = post.video;
          if (video != null && video.hasPlayableVideo) {
            final resolvedVideoUrl = video.resolvedVideoUrl(
              ApiConfig.baseUrlImage,
            );
            if (resolvedVideoUrl.isNotEmpty) {
              final first = post.userFirstName?.trim() ?? '';
              final last = post.userLastName?.trim() ?? '';
              final full = '$first $last'.trim();
              loadedItem = _FullscreenReelItem(
                postId: fallbackPostId,
                userId: post.userId?.trim(),
                username: fallbackUsername,
                displayName: full.isNotEmpty ? full : fallbackUsername,
                userProfileImage: _resolveProfileImageUrl(
                  post.userProfileImage,
                ),
                description: post.description.trim(),
                followingStatus: 'none',
                isLiked: post.isLiked,
                likesCount: post.likesCount,
                commentsCount: post.commentCount,
                sharesCount: post.sharesCount,
                inspiredCount: post.inspiredCount,
                isSaved: post.isSaved,
                videoUrl: resolvedVideoUrl,
                thumbnailUrl: video.resolvedThumbnailUrl(
                  ApiConfig.baseUrlImage,
                ),
                fallbackDuration: Duration(
                  milliseconds: (video.duration * 1000).round(),
                ),
                fallbackAspectRatio: video.aspectRatio,
              );
            }
          }
        }
      }

      if (!mounted) return;

      if (loadedItem == null) {
        setState(() {
          _isLoadingInitialPost = false;
        });
        if (fallbackUsername.isNotEmpty && fallbackUsername != 'user') {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => SinglePostDetails(
                username: fallbackUsername,
                postId: fallbackPostId,
              ),
            ),
          );
        } else {
          setState(() {
            _initialPostLoadFailed = true;
          });
        }
        return;
      }

      if (loadedItem.postId != null && loadedItem.postId!.isNotEmpty) {
        _seenPostIds.add(loadedItem.postId!);
      }
      if (loadedItem.videoUrl.isNotEmpty) {
        _seenVideoUrls.add(loadedItem.videoUrl);
      }

      setState(() {
        _items.insert(0, loadedItem!);
        _isLoadingInitialPost = false;
        _initialPostLoadFailed = false;
      });

      await _ensureReelInitializedAndPlay(0, autoPlay: true);
    } catch (e) {
      debugPrint('Error loading flick from link: $e');
      if (!mounted) return;
      setState(() {
        _isLoadingInitialPost = false;
        _initialPostLoadFailed = true;
      });
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    if (_hasBorrowedPage0) {
      widget.controller!.removeListener(_onPage0ControllerUpdate);
    }
    for (final entry in _reelControllers.values) {
      if (entry.listener != null) {
        entry.controller.removeListener(entry.listener!);
      }
      entry.controller.dispose();
    }
    _reelControllers.clear();
    _pageController.dispose();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  VideoPlayerController? _controllerForPage(int index) {
    if (_hasBorrowedPage0 && index == 0) return widget.controller;
    return _reelControllers[index]?.controller;
  }

  VideoPlayerController? get _activeController =>
      _currentPage < _items.length ? _controllerForPage(_currentPage) : null;

  bool _isInitializingForPage(int index) {
    if (_hasBorrowedPage0 && index == 0) return _page0Initializing;
    return _reelControllers[index]?.isInitializing ?? false;
  }

  bool _hasErrorForPage(int index) {
    if (_hasBorrowedPage0 && index == 0) return _page0Error;
    return _reelControllers[index]?.hasError ?? false;
  }

  void _onPage0ControllerUpdate() {
    final controller = widget.controller;
    if (!mounted || controller == null) return;
    final value = controller.value;
    if (value.hasError) {
      _page0Error = true;
      _page0Initializing = false;
      if (_currentPage == 0) {
        _showControls = true;
        _hideTimer?.cancel();
      }
    }
    if (isVideoPlayerEnded(value) && _currentPage == 0) {
      _hideTimer?.cancel();
      _showControls = true;
    }
    if (_currentPage == 0) {
      setState(() {});
    }
  }

  Future<void> _initAndPlayPage0() async {
    final controller = widget.controller;
    if (controller == null) return;
    if (!controller.value.isInitialized) {
      setState(() {
        _page0Initializing = true;
        _page0Error = false;
      });
      try {
        await controller.initialize();
        if (!mounted) return;
        await controller.setVolume(_isMuted ? 0.0 : 1.0);
        if (_currentPage == 0) {
          _hideTimer?.cancel();
          _showControls = false;
          await controller.play();
        }
        setState(() {
          _page0Initializing = false;
        });
      } catch (e) {
        debugPrint('Error initializing fullscreen video: $e');
        if (mounted) {
          setState(() {
            _page0Initializing = false;
            _page0Error = true;
          });
        }
      }
    } else if (_currentPage == 0) {
      if (!controller.value.isPlaying) {
        if (isVideoPlayerEnded(controller.value)) {
          await controller.seekTo(Duration.zero);
        }
        await controller.setVolume(_isMuted ? 0.0 : 1.0);
        await controller.play();
      }
      _hideTimer?.cancel();
      if (mounted && _showControls) {
        setState(() => _showControls = false);
      } else {
        _showControls = false;
      }
    }
  }

  _ReelControllerEntry _getOrCreateReelEntry(int index) {
    final existing = _reelControllers[index];
    if (existing != null) return existing;

    final item = _items[index];
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(item.videoUrl),
    );
    final entry = _ReelControllerEntry(controller);

    void listener() {
      if (!mounted) return;
      final value = controller.value;
      if (value.hasError && !entry.hasError) {
        entry.hasError = true;
        entry.isInitializing = false;
        if (_currentPage == index) {
          _showControls = true;
          _hideTimer?.cancel();
        }
      }
      if (isVideoPlayerEnded(value) && _currentPage == index) {
        _hideTimer?.cancel();
        _showControls = true;
      }
      if (_currentPage == index) {
        setState(() {});
      }
    }

    entry.listener = listener;
    controller.addListener(listener);
    _reelControllers[index] = entry;
    return entry;
  }

  Future<void> _ensureReelInitializedAndPlay(
    int index, {
    required bool autoPlay,
  }) async {
    if (index < 0 || index >= _items.length) return;
    if (_hasBorrowedPage0 && index == 0) {
      if (autoPlay) await _initAndPlayPage0();
      return;
    }
    final entry = _getOrCreateReelEntry(index);
    final controller = entry.controller;

    if (!controller.value.isInitialized) {
      if (entry.isInitializing) return;
      if (mounted && _currentPage == index) {
        setState(() {
          entry.isInitializing = true;
          entry.hasError = false;
        });
      } else {
        entry.isInitializing = true;
        entry.hasError = false;
      }

      try {
        await controller.initialize();
        if (!mounted || _reelControllers[index] != entry) return;
        await controller.setVolume(_isMuted ? 0.0 : 1.0);
        entry.isInitializing = false;
        if (autoPlay && _currentPage == index) {
          _hideTimer?.cancel();
          _showControls = false;
          await controller.play();
        }
        if (mounted) setState(() {});
      } catch (e) {
        debugPrint('Error initializing reel video ($index): $e');
        if (!mounted || _reelControllers[index] != entry) return;
        entry.isInitializing = false;
        entry.hasError = true;
        if (_currentPage == index) {
          setState(() => _showControls = true);
        }
      }
      return;
    }

    if (autoPlay && _currentPage == index) {
      if (isVideoPlayerEnded(controller.value)) {
        await controller.seekTo(Duration.zero);
      }
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      _hideTimer?.cancel();
      _showControls = false;
      await controller.play();
      if (mounted) setState(() {});
    }
  }

  void _pausePage(int index) {
    final controller = _controllerForPage(index);
    if (controller != null &&
        controller.value.isInitialized &&
        controller.value.isPlaying) {
      controller.pause();
    }
  }

  void _evictDistantReelControllers(int activeIndex) {
    final int minManagedIndex = _hasBorrowedPage0 ? 1 : 0;
    final keysToRemove = _reelControllers.keys
        .where(
          (index) =>
              index >= minManagedIndex && (index - activeIndex).abs() > 1,
        )
        .toList();
    for (final key in keysToRemove) {
      final entry = _reelControllers.remove(key);
      if (entry != null) {
        if (entry.listener != null) {
          entry.controller.removeListener(entry.listener!);
        }
        entry.controller.dispose();
      }
    }
  }

  Future<void> _loadMoreReels() async {
    if (_isFetchingReels || !_hasMoreReels) return;

    setState(() {
      _hasRequestedReels = true;
      _isFetchingReels = true;
      _reelsLoadFailed = false;
    });

    try {
      final List<_FullscreenReelItem> newItems = [];

      // Keep fetching if an entire page only duplicated already-shown items.
      while (newItems.isEmpty && _hasMoreReels) {
        final raw = await _apiService.fetchReels(
          page: _nextPage,
          limit: _reelsPageSize,
        );
        final feed = HomeFeedResponse.fromJson(raw);
        _nextPage += 1;

        final rawResults = raw['results'] is List
            ? raw['results'] as List
            : const [];

        for (int i = 0; i < feed.results.length; i++) {
          final post = feed.results[i];
          final Map<String, dynamic>? rawPost =
              i < rawResults.length && rawResults[i] is Map
              ? Map<String, dynamic>.from(rawResults[i] as Map)
              : null;
          final video = post.video;
          if (video == null || !video.hasPlayableVideo) continue;

          final resolvedVideoUrl = video.resolvedVideoUrl(
            ApiConfig.baseUrlImage,
          );
          if (resolvedVideoUrl.isEmpty) continue;
          if (post.id.isNotEmpty && _seenPostIds.contains(post.id)) continue;
          if (_seenVideoUrls.contains(resolvedVideoUrl)) continue;

          if (post.id.isNotEmpty) {
            _seenPostIds.add(post.id);
          }
          _seenVideoUrls.add(resolvedVideoUrl);

          newItems.add(
            _FullscreenReelItem(
              postId: post.id,
              userId: post.user.userid,
              username: post.user.username.trim(),
              displayName: _resolveUserDisplayName(post.user),
              userProfileImage: _resolveProfileImageUrl(post.user.profileImage),
              description: post.description.trim(),
              followingStatus: _resolveFollowingStatus(post, rawPost),
              isLiked: post.isLikedByCurrentUser,
              likesCount: post.likesCount,
              commentsCount: post.commentsCount,
              sharesCount: post.sharesCount,
              inspiredCount: post.inspiredCount,
              isSaved: post.isSaved,
              videoUrl: resolvedVideoUrl,
              thumbnailUrl: video.resolvedThumbnailUrl(ApiConfig.baseUrlImage),
              fallbackDuration: Duration(
                milliseconds: (video.duration * 1000).round(),
              ),
              fallbackAspectRatio: video.aspectRatio,
            ),
          );
        }

        _hasMoreReels = (feed.hasMore ?? false) && feed.results.isNotEmpty;
      }

      if (!mounted) return;
      setState(() {
        _items.addAll(newItems);
        _isFetchingReels = false;
      });

      if (_currentPage < _items.length) {
        if (!_hasBorrowedPage0 || _currentPage > 0) {
          await _ensureReelInitializedAndPlay(_currentPage, autoPlay: true);
        }
        if (_currentPage + 1 < _items.length) {
          unawaited(
            _ensureReelInitializedAndPlay(_currentPage + 1, autoPlay: false),
          );
        }
      } else if (!_hasMoreReels &&
          _items.isNotEmpty &&
          _pageController.hasClients) {
        await _pageController.animateToPage(
          _items.length - 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      debugPrint('Error fetching reels: $e');
      if (!mounted) return;
      setState(() {
        _isFetchingReels = false;
        _reelsLoadFailed = true;
      });
    }
  }

  void _onPageChanged(int newIndex) {
    final previousIndex = _currentPage;
    if (previousIndex != newIndex) {
      _pausePage(previousIndex);
    }

    _hideTimer?.cancel();
    setState(() {
      _currentPage = newIndex;
      _isDraggingSlider = false;
      _sliderDragMs = 0.0;
      _showControls = false;
    });

    _evictDistantReelControllers(newIndex);

    if (_hasBorrowedPage0 && newIndex == 0) {
      _initAndPlayPage0();
    } else if (newIndex < _items.length) {
      _ensureReelInitializedAndPlay(newIndex, autoPlay: true);
    }

    if (newIndex + 1 < _items.length) {
      unawaited(_ensureReelInitializedAndPlay(newIndex + 1, autoPlay: false));
    }

    if (newIndex >= _items.length - 2 && _hasMoreReels && !_isFetchingReels) {
      _loadMoreReels();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      final controller = _activeController;
      if (controller != null &&
          controller.value.isPlaying &&
          !_isDraggingSlider) {
        setState(() => _showControls = false);
      }
    });
  }

  Future<void> _togglePlayPause() async {
    if (_currentPage >= _items.length) return;

    if (_hasBorrowedPage0 && _currentPage == 0) {
      final borrowed = widget.controller!;
      if (!borrowed.value.isInitialized) {
        await _initAndPlayPage0();
        return;
      }
      if (borrowed.value.isPlaying) {
        await borrowed.pause();
        _hideTimer?.cancel();
        setState(() => _showControls = true);
      } else {
        if (isVideoPlayerEnded(borrowed.value)) {
          await borrowed.seekTo(Duration.zero);
        }
        await borrowed.setVolume(_isMuted ? 0.0 : 1.0);
        await borrowed.play();
        _hideTimer?.cancel();
        setState(() => _showControls = false);
      }
      return;
    }

    final entry = _reelControllers[_currentPage];
    final controller = entry?.controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        entry!.hasError) {
      if (entry != null && entry.hasError) {
        final removed = _reelControllers.remove(_currentPage);
        if (removed?.listener != null) {
          removed!.controller.removeListener(removed.listener!);
        }
        removed?.controller.dispose();
      }
      await _ensureReelInitializedAndPlay(_currentPage, autoPlay: true);
      return;
    }

    if (controller.value.isPlaying) {
      await controller.pause();
      _hideTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      if (isVideoPlayerEnded(controller.value)) {
        await controller.seekTo(Duration.zero);
      }
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      await controller.play();
      _hideTimer?.cancel();
      setState(() => _showControls = false);
    }
  }

  void _toggleMute() {
    final controller = _activeController;
    final bool isPlaying = controller?.value.isPlaying ?? false;
    _hideTimer?.cancel();
    setState(() {
      _isMuted = !_isMuted;
      if (isPlaying) {
        _showControls = false;
      }
    });
    controller?.setVolume(_isMuted ? 0.0 : 1.0);
  }

  Future<void> _exitFullscreen() async {
    if (_isLandscape) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    }
    if (!mounted) return;
    Navigator.of(context).pop(FullscreenVideoResult(isMuted: _isMuted));
  }

  bool _isBorrowedPage0Item(_FullscreenReelItem item) {
    return _hasInitialVideoPage0 &&
        _items.isNotEmpty &&
        identical(item, _items.first);
  }

  Future<void> _toggleReelLike(_FullscreenReelItem item) async {
    final postId = item.postId?.trim() ?? '';
    if (postId.isEmpty || item.isLikeLoading) return;

    final previousIsLiked = item.isLiked;
    final previousLikesCount = item.likesCount;

    setState(() {
      item.isLiked = !previousIsLiked;
      item.likesCount = item.isLiked
          ? previousLikesCount + 1
          : (previousLikesCount - 1).clamp(0, 1 << 30);
      item.isLikeLoading = true;
    });

    if (_isBorrowedPage0Item(item)) {
      widget.onLikeChanged?.call(item.isLiked, item.likesCount);
    }

    final result = await LikeService().togglePostLike(
      context: context,
      postId: postId,
      currentLikeState: previousIsLiked,
      currentLikesCount: previousLikesCount,
    );

    if (!mounted) return;
    setState(() {
      item.isLikeLoading = false;
      if (!result.success) {
        item.isLiked = previousIsLiked;
        item.likesCount = previousLikesCount;
      } else {
        item.isLiked = result.isLiked;
        item.likesCount = result.likesCount;
      }
    });

    if (!result.success && result.message.isNotEmpty) {
      showToast(message: result.message);
    }

    if (_isBorrowedPage0Item(item)) {
      widget.onLikeChanged?.call(item.isLiked, item.likesCount);
    }
  }

  void _openReelComments(_FullscreenReelItem item) {
    final postId = item.postId?.trim() ?? '';
    if (postId.isEmpty) return;

    final currentUsername = Provider.of<UserProvider>(
      context,
      listen: false,
    ).username;

    BottomSheetUtils.showCommentsBottomSheet(
      context: context,
      postId: postId,
      currentUsername: currentUsername,
      onCommentsCountChanged: (newCount) {
        if (!mounted) return;
        setState(() {
          item.commentsCount = newCount;
        });
        if (_isBorrowedPage0Item(item)) {
          widget.onCommentsCountChanged?.call(newCount);
        }
      },
    );
  }

  Future<void> _toggleReelSave(_FullscreenReelItem item) async {
    final postId = item.postId?.trim() ?? '';
    if (postId.isEmpty || item.isSaveLoading) return;

    final previousIsSaved = item.isSaved;
    setState(() {
      item.isSaved = !previousIsSaved;
      item.isSaveLoading = true;
    });

    try {
      final res = await _apiService.toggleSavePost(postId: postId);
      if (!mounted) return;
      final dynamic savedVal =
          res['is_saved'] ?? res['is_saved_by_current_user'] ?? res['saved'];
      if (savedVal != null) {
        final bool serverSaved =
            savedVal == true ||
            savedVal == 1 ||
            savedVal.toString().toLowerCase() == 'true';
        setState(() {
          item.isSaved = serverSaved;
        });
      }
      if (_isBorrowedPage0Item(item)) {
        widget.onSaveChanged?.call(item.isSaved);
      }
    } catch (e) {
      debugPrint('Error toggling save reel post: $e');
      if (mounted) {
        setState(() {
          item.isSaved = previousIsSaved;
        });
        showToast(message: 'Failed to update save status');
      }
    } finally {
      if (mounted) {
        setState(() {
          item.isSaveLoading = false;
        });
      }
    }
  }

  Widget _buildReelActionButton({
    required Widget icon,
    int count = 0,
    bool showCount = true,
    VoidCallback? onTap,
  }) {
    final bool hasCount = count > 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap ?? () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            if (showCount) ...[
              const SizedBox(height: 2),
              Text(
                hasCount ? LikeService.getLikesCountText(count) : '0',
                style: TextStyle(
                  color: hasCount ? Colors.white : Colors.transparent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  shadows: hasCount
                      ? const [
                          Shadow(color: Colors.black54, blurRadius: 6),
                        ]
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReelRightActions(_FullscreenReelItem item) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildReelActionButton(
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: item.isLiked
                  ? AppIcons.filledHeart(
                      key: const ValueKey('reel_like_filled'),
                      size: 29,
                    )
                  : AppIcons.outlineHeart(
                      key: const ValueKey('reel_like_outline'),
                      size: 30,
                      color: Colors.white,
                    ),
            ),
            count: item.likesCount,
            onTap: () => _toggleReelLike(item),
          ),
          const SizedBox(height: 10),
          _buildReelActionButton(
            icon: AppIcons.commnetBox(
              size: 26,
              color: Colors.white,
            ),
            count: item.commentsCount,
            onTap: () => _openReelComments(item),
          ),
          const SizedBox(height: 10),
          _buildReelActionButton(
            icon: AppIcons.icInspire(
              size: 24.5,
              color: Colors.white,
            ),
            count: item.inspiredCount,
          ),
          const SizedBox(height: 10),
          _buildReelActionButton(
            icon: AppIcons.sharePost(
              size: 25,
              color: Colors.white,
            ),
            count: item.sharesCount,
          ),
          const SizedBox(height: 10),
          _buildReelActionButton(
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: item.isSaved
                  ? AppIcons.filledSave(
                      key: const ValueKey('reel_save_filled'),
                      size: 28,
                      color: Colors.white,
                    )
                  : AppIcons.outlineSave(
                      key: const ValueKey('reel_save_outline'),
                      size: 27,
                      color: Colors.white,
                    ),
            ),
            showCount: false,
            onTap: () => _toggleReelSave(item),
          ),
        ],
      ),
    );
  }

  Widget _buildReelUserAvatar(_FullscreenReelItem item) {
    final imageUrl = item.userProfileImage ?? '';
    final bool hasNetworkAvatar =
        imageUrl.isNotEmpty &&
        !imageUrl.endsWith('ic_avatar.png') &&
        !imageUrl.startsWith('assets/');

    return Container(
      width: 35,
      height: 35,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(0.25), width: 1),
      ),
      child: ClipOval(
        child: hasNetworkAvatar
            ? AppCachedNetworkImage(
                imageUrl: imageUrl,
                width: 35,
                height: 35,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Image.asset(
                  Assets.images.icAvatar.path,
                  width: 35,
                  height: 35,
                  fit: BoxFit.cover,
                ),
              )
            : Image.asset(
                imageUrl.startsWith('assets/')
                    ? imageUrl
                    : Assets.images.icAvatar.path,
                width: 35,
                height: 35,
                fit: BoxFit.cover,
              ),
      ),
    );
  }

  Future<void> _openReelUserProfile(
    _FullscreenReelItem item,
    bool isCurrentUser,
  ) async {
    if (!isCurrentUser &&
        item.username.isEmpty &&
        (item.userId?.isEmpty ?? true)) {
      return;
    }

    final bool wasPlaying = _activeController?.value.isPlaying ?? false;
    _pausePage(_currentPage);

    if (_isLandscape) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    }
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => isCurrentUser
            ? const ProfileScreen()
            : PublicProfileScreen(
                userId: item.userId,
                username: item.username,
              ),
      ),
    );

    if (!mounted) return;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (_isLandscape) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }

    if (wasPlaying) {
      final controller = _activeController;
      if (controller != null && controller.value.isInitialized) {
        await controller.setVolume(_isMuted ? 0.0 : 1.0);
        await controller.play();
      }
    }
  }

  Widget _buildReelUserHeader(BuildContext context, _FullscreenReelItem item) {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final currentUsername = userProvider.username?.trim().toLowerCase() ?? '';
    final currentUserId = userProvider.userId?.trim() ?? '';
    final bool isCurrentUser =
        (currentUsername.isNotEmpty &&
            item.username.toLowerCase() == currentUsername) ||
        (currentUserId.isNotEmpty &&
            (item.userId?.trim() ?? '') == currentUserId);

    final bool hasUserHeader =
        item.displayName.isNotEmpty || item.username.isNotEmpty;
    final bool hasDescription = item.description.isNotEmpty;
    final bool showChaseButton =
        !isCurrentUser &&
        item.username.isNotEmpty &&
        (item.userId?.isNotEmpty ?? false);

    if (!hasUserHeader && !hasDescription) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasUserHeader)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openReelUserProfile(item, isCurrentUser),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildReelUserAvatar(item),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            item.displayName.isNotEmpty
                                ? item.displayName
                                : item.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.2,
                              fontWeight: FontWeight.w600,
                              shadows: [
                                Shadow(color: Colors.black54, blurRadius: 6),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (showChaseButton) ...[
                  const SizedBox(width: 10),
                  FullscreenToggleChaseButton(
                    key: ValueKey(
                      'fullscreen_chase_${item.postId ?? _currentPage}_${item.userId}',
                    ),
                    username: item.username,
                    userId: item.userId,
                    followStatus: item.followingStatus,
                    apiService: _apiService,
                    onToggle: (newStatus) {
                      if (!mounted) return;
                      setState(() {
                        final uid = item.userId?.trim() ?? '';
                        if (uid.isNotEmpty) {
                          _userFollowStatusOverrides[uid] = newStatus;
                        }
                        for (final reel in _items) {
                          if ((item.userId != null &&
                                  item.userId!.isNotEmpty &&
                                  reel.userId == item.userId) ||
                              (item.username.isNotEmpty &&
                                  reel.username == item.username)) {
                            reel.followingStatus = newStatus;
                          }
                        }
                      });
                      if (_currentPage == 0) {
                        widget.onFollowStatusChanged?.call(newStatus);
                      }
                    },
                  ),
                ],
              ],
            ),
          if (hasDescription) ...[
            if (hasUserHeader) const SizedBox(height: 8),
            ExpandableDescriptionWithHashtags(
              key: ValueKey('reel_desc_${item.postId ?? _currentPage}'),
              description: item.description,
              textColor: Colors.white.withOpacity(0.95),
              hashtagColor: Theme.of(context).colorScheme.primary,
              readMoreColor: Colors.white70,
              fontSize: 14.5,
              hashtagFontSize: 14.5,
              lineHeight: 1.3,
              shadows: const [
                Shadow(color: Colors.black54, blurRadius: 6),
              ],
              maxExpandedHeight: MediaQuery.of(context).size.height * 0.35,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReelPage(BuildContext context, int index) {
    if (index >= _items.length) {
      if (_isLoadingInitialPost) {
        return const Center(
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: Colors.white,
          ),
        );
      }
      if (_initialPostLoadFailed && _items.isEmpty) {
        return Center(
          child: GestureDetector(
            onTap: _loadInitialFlickFromPost,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.refresh_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
          ),
        );
      }
      if (!_isFetchingReels && !_reelsLoadFailed && _items.isEmpty) {
        return const Center(
          child: Text(
            'No flicks available',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        );
      }
      return Center(
        child: _reelsLoadFailed
            ? GestureDetector(
                onTap: _loadMoreReels,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              )
            : const CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
      );
    }

    final item = _items[index];
    final controller = _controllerForPage(index);
    final value = controller?.value;
    final bool isInitialized = value?.isInitialized ?? false;
    final double aspectRatio = (isInitialized && value!.aspectRatio > 0)
        ? value.aspectRatio
        : item.fallbackAspectRatio;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayPause,
      child: Center(
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: isInitialized
              ? VideoPlayer(controller!)
              : (item.thumbnailUrl.isNotEmpty
                    ? AppCachedNetworkImage(
                        imageUrl: item.thumbnailUrl,
                        fit: BoxFit.contain,
                      )
                    : const SizedBox.shrink()),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isVideoPage = _currentPage < _items.length;
    final _FullscreenReelItem? activeItem = isVideoPage
        ? _items[_currentPage]
        : null;
    final VideoPlayerController? activeController = _activeController;
    final VideoPlayerValue? value = activeController?.value;

    final bool isInitialized = value?.isInitialized ?? false;
    final bool isPlaying = value?.isPlaying ?? false;
    final bool isBuffering = value?.isBuffering ?? false;
    final bool isEnded = isVideoPlayerEnded(value);
    final bool isInitializing = isVideoPage
        ? _isInitializingForPage(_currentPage)
        : false;
    final bool hasError = isVideoPage ? _hasErrorForPage(_currentPage) : false;

    final Duration totalDuration =
        (isInitialized && value!.duration > Duration.zero)
        ? value.duration
        : (activeItem?.fallbackDuration ?? Duration.zero);
    final Duration position = isInitialized ? value!.position : Duration.zero;

    final double maxMs = totalDuration.inMilliseconds > 0
        ? totalDuration.inMilliseconds.toDouble()
        : 1.0;
    final double currentMs = _isDraggingSlider
        ? _sliderDragMs.clamp(0.0, maxMs)
        : (isEnded
              ? maxMs
              : position.inMilliseconds.toDouble().clamp(0.0, maxMs));

    final bool controlsVisible =
        !isVideoPage ||
        _showControls ||
        !isPlaying ||
        isEnded ||
        isInitializing ||
        hasError;

    final int pageCount =
        _items.length +
        ((_hasMoreReels || !_hasRequestedReels || _items.isEmpty) ? 1 : 0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _exitFullscreen();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (!_hasRequestedReels &&
                    notification is ScrollUpdateNotification &&
                    notification.metrics.axis == Axis.vertical &&
                    notification.metrics.pixels > 0) {
                  _loadMoreReels();
                }
                return false;
              },
              child: PageView.builder(
                controller: _pageController,
                scrollDirection: Axis.vertical,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: pageCount,
                onPageChanged: _onPageChanged,
                itemBuilder: _buildReelPage,
              ),
            ),

            // if (controlsVisible)
            //   Positioned(
            //     top: MediaQuery.of(context).padding.top + 12,
            //     right: MediaQuery.of(context).padding.right + 16,
            //     child: GestureDetector(
            //       onTap: _exitFullscreen,
            //       child: Container(
            //         width: 34,
            //         height: 34,
            //         decoration: BoxDecoration(
            //           color: Colors.black.withOpacity(0.55),
            //           shape: BoxShape.circle,
            //         ),
            //         child: const Icon(
            //           Icons.close,
            //           color: Colors.white,
            //           size: 20,
            //         ),
            //       ),
            //     ),
            //   ),

            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              left: MediaQuery.of(context).padding.left + 22,
              child: PrimaryBackButton(
                color: Colors.white,
                onTap: _exitFullscreen,
              ),
            ),

            if (isVideoPage && (controlsVisible || isBuffering))
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isInitialized &&
                        !isInitializing &&
                        !hasError &&
                        (!isPlaying || isEnded))
                      GestureDetector(
                        onTap: _toggleMute,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Icon(
                              _isMuted
                                  ? Icons.volume_off_outlined
                                  : Icons.volume_up_outlined,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 36),
                    const SizedBox(height: 16),
                    GestureDetector(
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
                              (isInitializing ||
                                  (!isInitialized && !hasError) ||
                                  (isBuffering && isPlaying))
                              ? const SizedBox(
                                  width: 26,
                                  height: 26,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  hasError
                                      ? Icons.refresh_rounded
                                      : isEnded
                                      ? Icons.replay_rounded
                                      : (isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded),
                                  color: Colors.white,
                                  size: 34,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 52),
                  ],
                ),
              ),

            if (isVideoPage)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 220,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withOpacity(0.72),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            if (isVideoPage)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.of(context).padding.bottom,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (activeItem != null)
                      Padding(
                        padding: EdgeInsets.only(
                          left: MediaQuery.of(context).padding.left + 16,
                          right: MediaQuery.of(context).padding.right + 68,
                        ),
                        child: _buildReelUserHeader(context, activeItem),
                      ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: SizedBox(
                        width: double.infinity,
                        height: 16,
                        child: SliderTheme(
                          data: _videoSliderTheme(
                            overlayRadius: 10.0,
                          ),
                          child: Slider(
                            value: currentMs,
                            min: 0.0,
                            max: maxMs,
                            onChangeStart: (v) {
                              _hideTimer?.cancel();
                              setState(() {
                                _isDraggingSlider = true;
                                _sliderDragMs = v;
                              });
                            },
                            onChanged: (v) {
                              setState(() {
                                _sliderDragMs = v;
                              });
                            },
                            onChangeEnd: (v) async {
                              setState(() {
                                _isDraggingSlider = false;
                              });
                              final controller = _activeController;
                              if (controller != null &&
                                  controller.value.isInitialized) {
                                await controller.seekTo(
                                  Duration(milliseconds: v.round()),
                                );
                                if (controller.value.isPlaying) {
                                  _scheduleHide();
                                }
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (isVideoPage && activeItem != null)
              Positioned(
                right: MediaQuery.of(context).padding.right + 10,
                bottom: MediaQuery.of(context).padding.bottom + 170,
                child: _buildReelRightActions(activeItem),
              ),
          ],
        ),
      ),
    );
  }
}
