// ignore_for_file: invalid_null_aware_operator, unnecessary_non_null_assertion, unnecessary_null_comparison, deprecated_member_use
import 'package:polzet_app/core/constants/feather_icons_compat.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../api/api_service.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/themes/app_text_colors.dart';
import '../../../core/themes/app_text_styles.dart';
import '../../../core/utils/bottomsheet_util.dart';
import '../../../gen/assets.gen.dart';
import '../../../languages/l10n/generated/app_localizations.dart';
import '../../../mixin/utility_mixins.dart';
import '../../../widgets/tabbar/indicatore_animation.dart';
import '../../../provider/user_provider.dart';
import '../../../widgets/dialog/custom_diolog.dart';
import '../../../api/services/like/like_service.dart';
import '../../../models/like/like_uers_model.dart';
import '../../../widgets/show_toast.dart';
import '../../../core/utils/like_util.dart';
import '../../../api/services/share/share_service.dart';
import '../../../models/posts/user_post_model.dart';
import '../../../widgets/loader.dart';
import '../../../widgets/image/app_cached_network_image.dart';
import '../../../api/api_config.dart';
import '../home feed/rank/result/image/image_result_screen.dart';
import '../home feed/rank/result/things/things_result_screen.dart';
import '../create/poll/new_poll.dart';
import '../../../models/poll/inspired_poll_data.dart';
import '../settings/settings_screen.dart';
import 'chase/user_chase.dart';
import 'edit_profile/edit_profile.dart';
import 'public/public_profile_screen.dart';
import 'rank/image/user_image_ranking.dart';
import 'rank/things/user_things_ranking.dart';
import 'widgets/profile_image_preview.dart';
import '../../../widgets/expandable_bio.dart';
import '../../../widgets/expandable_description_with_hashtags.dart';
import '../../../widgets/image/post_images_carousel.dart';
import '../../../widgets/video/post_video_player.dart';

class ProfileScreen extends StatefulWidget {
  final String handle;
  final String? avatarUrl;

  const ProfileScreen({super.key, this.handle = '', this.avatarUrl});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin, UtilityMixin {
  late TabController _tabController;

  final ApiService apiService = ApiService();

  final Map<String, Uint8List?> _decodedImageCache = {};

  Uint8List? _getCachedProfileImage(String? base64Str, UserProvider provider) {
    if (base64Str == null || base64Str.isEmpty) return null;
    if (_decodedImageCache.containsKey(base64Str)) {
      return _decodedImageCache[base64Str];
    }
    final bytes = provider.getProfileImage(base64Str);
    _decodedImageCache[base64Str] = bytes;
    return bytes;
  }

  String _timeAgo(DateTime dt) {
    try {
      final diff = DateTime.now().difference(dt.toLocal());
      if (diff.inSeconds < 60) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
      if (diff.inHours < 24) return '${diff.inHours} h ago';
      if (diff.inDays < 7) return '${diff.inDays} d ago';
      if (diff.inDays < 30) return '${(diff.inDays / 7).floor()} w ago';
      if (diff.inDays < 365) return '${(diff.inDays / 30).floor()} mo ago';
      return '${(diff.inDays / 365).floor()} y ago';
    } catch (_) {
      return '';
    }
  }

  List<UserPostModel>? _postsList;
  List<UserPostModel>? _pollsList;
  List<UserPostModel>? _savedPosts;
  bool _isLoadingPosts = true;
  bool _isLoadingPolls = true;
  bool _isLoadingMorePosts = false;
  bool _hasMorePosts = false;
  int _postsCurrentPage = 1;
  bool _isLoadingSaved = true;
  bool _isLoadingSavedMore = false;
  bool _hasMoreSaved = false;
  int _savedCurrentPage = 1;
  String? _savedSnapshot;
  int? _totalPollsCount;

  Map<String, bool> postLikeStates = {};
  Map<String, bool> postSaveStates = {};
  Map<String, int> postLikeCounts = {};
  Map<String, int> postCommentsCounts = {};
  Map<String, int> postSharesCounts = {};
  Map<String, List<LikeUser>> postLikedUsers = {};
  Map<String, bool> likedUsersLoading = {};
  final Set<String> _votingPollPostIds = {};
  late final LikeService likeService = LikeService();

  void _initializePostStates(List<UserPostModel> posts) {
    for (var post in posts) {
      postLikeStates[post.id] = post.isLiked;
      postSaveStates[post.id] = post.isSaved;
      postLikeCounts[post.id] = post.likesCount;
      postCommentsCounts[post.id] = post.commentsCount;
      postSharesCounts[post.id] = post.sharesCount;
      if (post.likesCount > 0) {
        _fetchLikedUsersSilently(post.id);
      }
    }
  }

  Future<void> _fetchSavedPosts({bool isRefresh = false}) async {
    if (isRefresh) {
      _savedCurrentPage = 1;
      _savedSnapshot = null;
      _hasMoreSaved = false;
    }

    try {
      final response = await apiService.getSavedPostList(page: 1);
      if (mounted) {
        final page = response['page'] as int? ?? 1;
        final hasMore = response['has_more'] as bool? ?? false;
        final snapshot = response['snapshot'] as String?;
        final results = response['results'] as List<dynamic>? ?? [];

        final fetchedPosts = results
            .map((e) => UserPostModel.fromJson(e as Map<String, dynamic>))
            .toList();

        setState(() {
          _savedPosts = fetchedPosts;
          _savedCurrentPage = page;
          _savedSnapshot = snapshot;
          _hasMoreSaved = hasMore;
          _isLoadingSaved = false;
        });
        _initializePostStates(fetchedPosts);
      }
    } catch (e) {
      debugPrint('Error fetching saved posts: $e');
      if (mounted) {
        setState(() {
          _savedPosts ??= [];
          _isLoadingSaved = false;
        });
      }
    }
  }

  Future<void> _fetchMoreSavedPosts() async {
    if (_isLoadingSavedMore || !_hasMoreSaved) return;

    setState(() {
      _isLoadingSavedMore = true;
    });

    try {
      final nextPage = _savedCurrentPage + 1;
      final response = await apiService.getSavedPostList(
        page: nextPage,
        snapshot: _savedSnapshot,
      );
      if (mounted) {
        final hasMore = response['has_more'] as bool? ?? false;
        final snapshot = response['snapshot'] as String?;
        final results = response['results'] as List<dynamic>? ?? [];

        final fetchedPosts = results
            .map((e) => UserPostModel.fromJson(e as Map<String, dynamic>))
            .toList();

        setState(() {
          _savedPosts!.addAll(fetchedPosts);
          _savedCurrentPage = nextPage;
          _savedSnapshot = snapshot;
          _hasMoreSaved = hasMore;
          _isLoadingSavedMore = false;
        });
        _initializePostStates(fetchedPosts);
      }
    } catch (e) {
      debugPrint('Error fetching more saved posts: $e');
      if (mounted) {
        setState(() {
          _isLoadingSavedMore = false;
        });
      }
    }
  }

  Future<void> _toggleSavePost(UserPostModel post) async {
    final currentSaved = postSaveStates[post.id] ?? post.isSaved;
    final nextSaved = !currentSaved;

    setState(() {
      postSaveStates[post.id] = nextSaved;
      post.isSaved = nextSaved;
    });

    try {
      final res = await apiService.toggleSavePost(postId: post.id);
      final dynamic savedVal =
          res['is_saved'] ?? res['is_saved_by_current_user'] ?? res['saved'];
      if (savedVal != null && mounted) {
        final bool serverSaved =
            savedVal == true ||
            savedVal == 1 ||
            savedVal.toString().toLowerCase() == 'true';
        setState(() {
          postSaveStates[post.id] = serverSaved;
          post.isSaved = serverSaved;
        });
      }
    } catch (e) {
      debugPrint('Error toggling save post: $e');
      if (mounted) {
        setState(() {
          postSaveStates[post.id] = currentSaved;
          post.isSaved = currentSaved;
        });
        showToast(message: 'Failed to update save status');
      }
    }
  }

  // ─── 6-Hour Poll Timer Verification ─────────────────────────────
  bool _isVerifiedPollType(UserPostModel post) {
    if (post.polls.isEmpty) return false;
    return post.polls.any((poll) {
      final pType = (poll.pollType.isNotEmpty ? poll.pollType : poll.type)
          .trim()
          .toLowerCase();

      // Check all poll types: Text, image, battle, this_ot_that, hot_take and anynoouse
      final bool isText = pType == 'text' ||
          (pType.isEmpty &&
              poll.options.isNotEmpty &&
              poll.options.every((o) => o.image == null));
      final bool isImage = pType == 'image' ||
          post.images.isNotEmpty ||
          poll.options.any((o) => o.image != null);
      final bool isBattle = pType == 'battle';
      final bool isThisOrThat =
          pType == 'this_or_that' || pType == 'this_ot_that';
      final bool isHotTake = pType == 'hot_take';
      final bool isAnonymous = pType == 'anonymous' ||
          pType == 'anynoouse' ||
          pType == 'anonymous_poll';

      return isText ||
          isImage ||
          isBattle ||
          isThisOrThat ||
          isHotTake ||
          isAnonymous;
    });
  }

  void _verifyCreatedPollsAndManageTimer() {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final username = userProvider.username;
    if (username == null || username.isEmpty) return;

    final posts = _postsList;
    final polls = _pollsList;

    if (posts == null && polls == null) return;

    final Set<String> seenIds = <String>{};
    final List<UserPostModel> allPosts = [];

    if (posts != null) {
      for (final p in posts) {
        if (seenIds.add(p.id)) {
          allPosts.add(p);
        }
      }
    }
    if (polls != null) {
      for (final p in polls) {
        if (seenIds.add(p.id)) {
          allPosts.add(p);
        }
      }
    }

    // Verify proper created polls across all required types:
    // Text, image, battle, this_ot_that, hot_take, and anynoouse
    DateTime? newestVerifiedPollTime;

    for (final post in allPosts) {
      if (_isVerifiedPollType(post)) {
        if (newestVerifiedPollTime == null ||
            post.createdAt.isAfter(newestVerifiedPollTime)) {
          newestVerifiedPollTime = post.createdAt;
        }
      }
    }

    if (newestVerifiedPollTime != null) {
      userProvider.updatePollHideTimerFromCreatedPoll(
        pollCreatedAt: newestVerifiedPollTime,
        userKey: username,
      );
    } else {
      userProvider.checkOrClearExpiredTimer();
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);

    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final username = userProvider.username;

    if (username != null) {
      if (userProvider.cachedPostsMap.containsKey(username)) {
        _postsList = userProvider.cachedPostsMap[username];
        _isLoadingPosts = false;
        if (_postsList != null) {
          _initializePostStates(_postsList!);
        }
      }
      if (userProvider.cachedPollsMap.containsKey(username)) {
        _pollsList = userProvider.cachedPollsMap[username];
        _isLoadingPolls = false;
        if (_pollsList != null) {
          _initializePostStates(_pollsList!);
        }
      }
      if (userProvider.cachedTotalPollsCountMap.containsKey(username)) {
        _totalPollsCount = userProvider.cachedTotalPollsCountMap[username];
      }
      _verifyCreatedPollsAndManageTimer();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchCounts();
      _fetchPosts();
      _fetchSavedPosts();
    });
  }

  Future<void> _fetchCounts() async {
    if (!mounted) return;
    try {
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      final myUserId = userProvider.userId ?? '';
      if (myUserId.isEmpty) return;

      final results = await Future.wait([
        apiService.fetchChaseList(targetUserId: myUserId, page: 1),
        apiService.fetchRechaseList(targetUserId: myUserId, page: 1),
      ]);

      if (results[0] != null && results[1] != null && mounted) {
        final chase = int.tryParse(results[0]!['count']?.toString() ?? '') ?? 0;
        final rechase =
            int.tryParse(results[1]!['count']?.toString() ?? '') ?? 0;

        userProvider.cachedChaseCount = chase;
        userProvider.cachedRechaseCount = rechase;
        userProvider.updateUserFields({
          'followers_count': chase.toString(),
          'following_count': rechase.toString(),
        });
      }
    } catch (e) {
      debugPrint('Error fetching chase/rechase counts: $e');
    }
  }

  Future<void> _handleRefresh() async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    await userProvider.loadUserDataSilently();
    await _fetchCounts();
    await Future.wait([_fetchPosts(), _fetchSavedPosts(isRefresh: true)]);
  }

  Future<void> _fetchPosts({bool isRefresh = false}) async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final username = userProvider.username;
    if (username == null || username.isEmpty) return;

    if (isRefresh) {
      _postsCurrentPage = 1;
      _hasMorePosts = false;
      _isLoadingMorePosts = false;
    }

    try {
      final response = await apiService.fetchUserPostsResponse(
        username,
        page: 1,
      );
      if (mounted) {
        final posts = response.results
            .where((post) => post.polls.isEmpty && post.hasPostContent)
            .toList();

        final polls = response.results
            .where((post) => post.polls.isNotEmpty)
            .toList();

        setState(() {
          _postsList = posts;
          _pollsList = polls;
          _postsCurrentPage = 1;
          _hasMorePosts = response.next != null && response.next!.isNotEmpty;
          _totalPollsCount = response.count;
          _isLoadingPosts = false;
          _isLoadingPolls = false;
        });

        _initializePostStates(response.results);

        userProvider.cachedPostsMap[username] = _postsList!;
        userProvider.cachedPollsMap[username] = _pollsList!;
        userProvider.cachedTotalPollsCountMap[username] = response.count;
        _verifyCreatedPollsAndManageTimer();
      }
    } catch (e) {
      debugPrint('Error fetching profile posts: $e');
      if (mounted) {
        setState(() {
          _isLoadingPosts = false;
          _isLoadingPolls = false;
        });
      }
    }
  }

  Future<void> _fetchMorePosts() async {
    if (_isLoadingMorePosts || !_hasMorePosts) return;

    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final username = userProvider.username;
    if (username == null || username.isEmpty) return;

    setState(() {
      _isLoadingMorePosts = true;
    });

    try {
      final nextPage = _postsCurrentPage + 1;
      final response = await apiService.fetchUserPostsResponse(
        username,
        page: nextPage,
      );

      if (mounted) {
        final newPosts = response.results
            .where((post) => post.polls.isEmpty && post.hasPostContent)
            .toList();

        final newPolls = response.results
            .where((post) => post.polls.isNotEmpty)
            .toList();

        setState(() {
          _postsList ??= [];
          _pollsList ??= [];

          for (final item in newPosts) {
            if (!_postsList!.any((p) => p.id == item.id)) {
              _postsList!.add(item);
            }
          }

          for (final item in newPolls) {
            if (!_pollsList!.any((p) => p.id == item.id)) {
              _pollsList!.add(item);
            }
          }

          _postsCurrentPage = nextPage;
          _hasMorePosts = response.next != null && response.next!.isNotEmpty;
          _isLoadingMorePosts = false;
        });

        _initializePostStates(response.results);

        userProvider.cachedPostsMap[username] = _postsList!;
        userProvider.cachedPollsMap[username] = _pollsList!;
        userProvider.cachedTotalPollsCountMap[username] = response.count;
        _verifyCreatedPollsAndManageTimer();
      }
    } catch (e) {
      debugPrint('Error fetching more profile posts: $e');
      if (mounted) {
        setState(() {
          _isLoadingMorePosts = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showCommentsBottomSheet(String postId, String username) async {
    BottomSheetUtils.showCommentsBottomSheet(
      context: context,
      postId: postId,
      currentUsername: username,
      onCommentsCountChanged: (newCount) {
        setState(() => postCommentsCounts[postId] = newCount);
      },
    );
  }

  void _showLikedUsersBottomSheet(String postId, String username) {
    BottomSheetUtils.showLikedUsersBottomSheet(
      context: context,
      postId: postId,
    );
  }

  void _onBattleOptionTap(
    UserPostModel post,
    UserPollQuestion poll,
    bool hasImages,
  ) {
    if (post.is_polled_by_current_user) {
      if (hasImages) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ImageResultScreen(
              username: post.user.isNotEmpty
                  ? post.user
                  : (Provider.of<UserProvider>(
                          context,
                          listen: false,
                        ).username ??
                        ''),
              postId: post.id,
            ),
          ),
        );
      } else {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ThingsResultScreen(
              username: post.user.isNotEmpty
                  ? post.user
                  : (Provider.of<UserProvider>(
                          context,
                          listen: false,
                        ).username ??
                        ''),
              postId: post.id,
            ),
          ),
        );
      }
    } else {
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      final postProfilePic =
          (post.userProfileImage != null && post.userProfileImage!.isNotEmpty)
          ? post.userProfileImage
          : (post.user == userProvider.username
                ? userProvider.profile_picture
                : null);

      if (hasImages) {
        Navigator.of(context)
            .push(
              MaterialPageRoute(
                builder: (_) => UserImageRanking(
                  post: post,
                  poll: poll,
                  firstName:
                      post.userFirstName ??
                      (post.user == userProvider.username
                          ? userProvider.firstName
                          : ''),
                  lastName:
                      post.userLastName ??
                      (post.user == userProvider.username
                          ? userProvider.lastName
                          : ''),
                  profileImage: postProfilePic,
                ),
              ),
            )
            .then((result) {
              if (result == true) {
                setState(() {});
                _fetchSavedPosts();
                _fetchPosts();
              }
            });
      } else {
        Navigator.of(context)
            .push(
              MaterialPageRoute(
                builder: (_) => UserThingsRanking(
                  firstName:
                      post.userFirstName ??
                      (post.user == userProvider.username
                          ? userProvider.firstName
                          : ''),
                  lastName:
                      post.userLastName ??
                      (post.user == userProvider.username
                          ? userProvider.lastName
                          : ''),
                  profileImage: postProfilePic,
                  post: post,
                  poll: poll,
                ),
              ),
            )
            .then((result) {
              if (result == true) {
                setState(() {});
                _fetchSavedPosts();
                _fetchPosts();
              }
            });
      }
    }
  }

  void _showAllImagesGrid(
    String postId,
    UserPollQuestion poll,
    bool isPolledByCurrentUser,
    UserPostModel post,
  ) {
    if (isPolledByCurrentUser) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ImageResultScreen(
            username: post.user.isNotEmpty
                ? post.user
                : (Provider.of<UserProvider>(context, listen: false).username ??
                      ''),
            postId: post.id,
          ),
        ),
      );
    } else {
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      final postProfilePic =
          (post.userProfileImage != null && post.userProfileImage!.isNotEmpty)
          ? post.userProfileImage
          : (post.user == userProvider.username
                ? userProvider.profile_picture
                : null);
      Navigator.of(context)
          .push(
            MaterialPageRoute(
              builder: (_) => UserImageRanking(
                post: post,
                poll: poll,
                firstName:
                    post.userFirstName ??
                    (post.user == userProvider.username
                        ? userProvider.firstName
                        : ''),
                lastName:
                    post.userLastName ??
                    (post.user == userProvider.username
                        ? userProvider.lastName
                        : ''),
                profileImage: postProfilePic,
              ),
            ),
          )
          .then((result) {
            if (result == true) {
              setState(() {});
              _fetchSavedPosts();
              _fetchPosts();
            }
          });
    }
  }

  Future<void> _deletePost(String postId) async {
    try {
      bool success = await apiService.userDeletePost(postId);
      if (success) {
        if (mounted) {
          setState(() {
            _postsList?.removeWhere((post) => post.id == postId);
            _pollsList?.removeWhere((post) => post.id == postId);
            _savedPosts?.removeWhere((post) => post.id == postId);
            postLikeStates.remove(postId);
            postLikeCounts.remove(postId);
            postCommentsCounts.remove(postId);
            postSharesCounts.remove(postId);
            postLikedUsers.remove(postId);
            likedUsersLoading.remove(postId);
            _totalPollsCount =
                (_postsList?.length ?? 0) + (_pollsList?.length ?? 0);

            final userProvider = Provider.of<UserProvider>(
              context,
              listen: false,
            );
            final username = userProvider.username;
            if (username != null) {
              if (_postsList != null) {
                userProvider.cachedPostsMap[username] = _postsList!;
              }
              if (_pollsList != null) {
                userProvider.cachedPollsMap[username] = _pollsList!;
              }
              if (_totalPollsCount != null) {
                userProvider.cachedTotalPollsCountMap[username] =
                    _totalPollsCount!;
              }
              _verifyCreatedPollsAndManageTimer();
            }
          });
        }
        showToast(message: 'Post deleted');
      } else {
        showToast(message: 'Failed to delete post');
      }
    } catch (error) {
      showToast(message: 'Error: ${error.toString()}');
    }
  }

  Future<void> _fetchLikedUsersSilently(
    String postId, {
    bool force = false,
  }) async {
    if (!force && postLikedUsers.containsKey(postId)) return;
    try {
      final users = await ApiService().fetchLikedUsers(postId);
      if (mounted) {
        setState(() {
          postLikedUsers[postId] = users.take(3).toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleLike(String postId) async {
    final currentLikeState = postLikeStates[postId] ?? false;
    final currentLikeCount = postLikeCounts[postId] ?? 0;

    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final currentUserId = userProvider.userId ?? '';
    final currentUsername = userProvider.username ?? '';
    final currentUserFullName =
        '${userProvider.firstName ?? ''} ${userProvider.lastName ?? ''}'.trim();
    final currentUserImage = userProvider.profile_picture;

    final previousViewLikes = List<LikeUser>.from(postLikedUsers[postId] ?? []);

    setState(() {
      postLikeStates[postId] = !currentLikeState;
      postLikeCounts[postId] = currentLikeState
          ? currentLikeCount - 1
          : currentLikeCount + 1;

      final newLikeState = !currentLikeState;
      if (newLikeState) {
        final list = List<LikeUser>.from(postLikedUsers[postId] ?? []);
        list.insert(
          0,
          LikeUser(
            id: currentUserId,
            fullName: currentUserFullName.isNotEmpty
                ? currentUserFullName
                : currentUsername,
            username: currentUsername,
            profileImage: currentUserImage,
          ),
        );
        postLikedUsers[postId] = list.take(3).toList();
      } else {
        final list = List<LikeUser>.from(postLikedUsers[postId] ?? []);
        list.removeWhere((user) => user.username == currentUsername);
        postLikedUsers[postId] = list;
      }
    });

    try {
      final result = await likeService.togglePostLike(
        context: context,
        postId: postId,
        currentLikeState: currentLikeState,
        currentLikesCount: currentLikeCount,
      );

      if (mounted) {
        if (!result.success) {
          setState(() {
            postLikeStates[postId] = currentLikeState;
            postLikeCounts[postId] = currentLikeCount;
            postLikedUsers[postId] = previousViewLikes;
          });
          showToast(message: result.message);
        } else {
          setState(() {
            postLikeStates[postId] = result.isLiked;
            postLikeCounts[postId] = result.likesCount;
          });

          if (result.likesCount > 0) {
            _fetchLikedUsersSilently(postId, force: true);
          } else {
            setState(() {
              postLikedUsers.remove(postId);
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          postLikeStates[postId] = currentLikeState;
          postLikeCounts[postId] = currentLikeCount;
          postLikedUsers[postId] = previousViewLikes;
        });
        showToast(message: 'Failed to update like');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final txt = AppTextColors.of(context);
    final top = MediaQuery.of(context).padding.top;
    final userProvider = Provider.of<UserProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.background,
        surfaceTintColor: Theme.of(context).colorScheme.background,
        toolbarHeight: 35.h,
        elevation: 0,
        centerTitle: false,
        title: Text(
          AppLocalizations.of(context)!.profile,
          style: AppTextStyles.pageTitleTextStyle(context),
        ),
        actions: [
          IconButton(
            onPressed: () {
              navigationPush(context, const SettingsScreen());
            },
            icon: Icon(FeatherIcons.settings, size: 22, color: txt.heading),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: Theme.of(context).colorScheme.primary,
        child: NestedScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverToBoxAdapter(child: _buildHeader(top, userProvider)),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverAppBarDelegate(
                  TabBar(
                    controller: _tabController,
                    indicatorColor: Theme.of(context).colorScheme.primary,
                    indicatorSize: TabBarIndicatorSize.tab,
                    labelColor: Theme.of(context).colorScheme.onBackground,
                    labelStyle: AppTextStyles.bodyText.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                    dividerColor: Colors.transparent,
                    indicator: FadeUnderlineTabIndicator(),
                    overlayColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    unselectedLabelColor: Theme.of(
                      context,
                    ).colorScheme.onBackground.withOpacity(0.5),

                    tabs: [
                      Tab(text: AppLocalizations.of(context)!.posts),
                      Tab(text: AppLocalizations.of(context)!.polls),
                      Tab(text: AppLocalizations.of(context)!.saved),
                    ],
                  ),
                ),
              ),
            ];
          },
          body: ColoredBox(
            color: Theme.of(context).colorScheme.background,
            child: TabBarView(
              controller: _tabController,
              children: [
                _isLoadingPosts
                    ? Center(
                        child: Loader(
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : (_postsList == null || _postsList!.isEmpty)
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            isDarkMode
                                ? const SizedBox()
                                : Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Image.asset(
                                      Assets.images.noThingsPost.path,
                                      height: 0.20.sh,
                                      width: 0.20.sh,
                                      fit: BoxFit.contain,
                                    ),
                                  ),

                            Text(
                              AppLocalizations.of(context)!.nopostsavailable,

                              textAlign: TextAlign.center,
                              style: AppTextStyles.sectionHeading.copyWith(
                                fontSize: 18.5,
                                color: txt.title,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.stayactiveandsharepollstobuildyourcommunity,
                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 13,
                                color: txt.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (scrollInfo) {
                          if (!_isLoadingMorePosts &&
                              _hasMorePosts &&
                              scrollInfo.metrics.pixels >=
                                  scrollInfo.metrics.maxScrollExtent - 200) {
                            _fetchMorePosts();
                          }
                          return false;
                        },
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(10.w, 12.h, 10.w, 100),
                          itemCount:
                              _postsList!.length +
                              (_isLoadingMorePosts ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index < _postsList!.length) {
                              final post = _postsList![index];
                              return _buildSimplePostCard(
                                post,
                                isImage: post.images.isNotEmpty,
                                userProvider: userProvider,
                                index: index,
                              );
                            } else {
                              return Padding(
                                padding: EdgeInsets.symmetric(vertical: 16.h),
                                child: Center(
                                  child: Loader(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                _isLoadingPolls
                    ? Center(
                        child: Loader(
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : (_pollsList == null || _pollsList!.isEmpty)
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            isDarkMode
                                ? const SizedBox()
                                : Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Image.asset(
                                      Assets.images.noImagePoll.path,
                                      height: 0.20.sh,
                                      width: 0.20.sh,
                                      fit: BoxFit.contain,
                                    ),
                                  ),

                            Text(
                              'No polls yet',

                              textAlign: TextAlign.center,
                              style: AppTextStyles.sectionHeading.copyWith(
                                fontSize: 18.5,
                                color: txt.title,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.createyourfirstpollandstartgatheringopinions,

                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 13,
                                color: txt.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (scrollInfo) {
                          if (!_isLoadingMorePosts &&
                              _hasMorePosts &&
                              scrollInfo.metrics.pixels >=
                                  scrollInfo.metrics.maxScrollExtent - 200) {
                            _fetchMorePosts();
                          }
                          return false;
                        },
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(10.w, 12.h, 10.w, 100),
                          itemCount:
                              _pollsList!.length +
                              (_isLoadingMorePosts ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index < _pollsList!.length) {
                              final post = _pollsList![index];
                              return _buildSimplePostCard(
                                post,
                                isImage: post.isImagePoll,
                                userProvider: userProvider,
                                index: index,
                              );
                            } else {
                              return Padding(
                                padding: EdgeInsets.symmetric(vertical: 16.h),
                                child: Center(
                                  child: Loader(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                _isLoadingSaved
                    ? Center(
                        child: Loader(
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : (_savedPosts == null || _savedPosts!.isEmpty)
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            isDarkMode
                                ? const SizedBox()
                                : Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Image.asset(
                                      Assets.images.noSavedPost.path,
                                      height: 0.20.sh,
                                      width: 0.20.sh,
                                      fit: BoxFit.contain,
                                    ),
                                  ),

                            Text(
                              AppLocalizations.of(context)!.nothingsavedyet,

                              textAlign: TextAlign.center,
                              style: AppTextStyles.sectionHeading.copyWith(
                                fontSize: 18.5,
                                color: txt.title,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.savedpollsyouwanttorevisitlater,

                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 13,
                                color: txt.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (scrollInfo) {
                          if (!_isLoadingSavedMore &&
                              _hasMoreSaved &&
                              scrollInfo.metrics.pixels >=
                                  scrollInfo.metrics.maxScrollExtent - 200) {
                            _fetchMoreSavedPosts();
                          }
                          return false;
                        },
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(10.w, 12.h, 10.w, 100),
                          itemCount:
                              _savedPosts!.length +
                              (_isLoadingSavedMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index < _savedPosts!.length) {
                              final post = _savedPosts![index];
                              return _buildSimplePostCard(
                                post,
                                isImage: post.isImagePoll,
                                userProvider: userProvider,
                                index: index,
                              );
                            } else {
                              return Padding(
                                padding: EdgeInsets.symmetric(vertical: 16.h),
                                child: Center(
                                  child: Loader(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(double topPadding, UserProvider userProvider) {
    return Container(
      color: Theme.of(context).colorScheme.background,
      child: Column(
        children: [
          GestureDetector(
            onTap: () {
              final originalImageSource =
                  userProvider.profile_picture_path ??
                  userProvider.profile_picture;
              if (originalImageSource == null ||
                  originalImageSource.isEmpty ||
                  originalImageSource == Assets.images.icAvatar.path ||
                  originalImageSource.endsWith('ic_avatar.png')) {
                return;
              }
              Navigator.of(context).push(
                PageRouteBuilder(
                  opaque: false,
                  barrierColor: Colors.transparent,
                  transitionDuration: const Duration(milliseconds: 150),
                  reverseTransitionDuration: const Duration(milliseconds: 150),
                  pageBuilder: (context, animation, secondaryAnimation) {
                    return ProfileImagePreview(
                      imageSource: originalImageSource,
                      username: userProvider.username,
                    );
                  },
                  transitionsBuilder:
                      (context, animation, secondaryAnimation, child) {
                        return FadeTransition(opacity: animation, child: child);
                      },
                ),
              );
            },
            child: Stack(
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: const BoxDecoration(shape: BoxShape.circle),
                  child: ClipOval(
                    child: (() {
                      final profilePic = userProvider.profile_picture;
                      if (profilePic != null &&
                          profilePic.isNotEmpty &&
                          profilePic != 'null') {
                        if (profilePic == Assets.images.icAvatar.path ||
                            profilePic.endsWith('ic_avatar.png')) {
                          return Image.asset(
                            Assets.images.icAvatar.path,
                            fit: BoxFit.cover,
                          );
                        }
                        if (profilePic.startsWith('assets/')) {
                          return Image.asset(
                            profilePic,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Image.asset(
                              Assets.images.icAvatar.path,
                              fit: BoxFit.cover,
                            ),
                          );
                        }
                        final cachedImage = _getCachedProfileImage(
                          profilePic,
                          userProvider,
                        );
                        if (cachedImage != null) {
                          return Image.memory(
                            cachedImage,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Image.asset(
                              Assets.images.icAvatar.path,
                              fit: BoxFit.cover,
                            ),
                          );
                        } else if (profilePic.startsWith('http') ||
                            profilePic.startsWith('/') ||
                            profilePic.contains('/')) {
                          final imageUrl = profilePic.startsWith('http')
                              ? profilePic
                              : (profilePic.startsWith('/')
                                    ? '${ApiConfig.baseUrlImage}$profilePic'
                                    : '${ApiConfig.baseUrlImage}/$profilePic');
                          return CachedNetworkImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Image.asset(
                              Assets.images.icAvatar.path,
                              fit: BoxFit.cover,
                            ),
                          );
                        }
                      }
                      return Image.asset(
                        Assets.images.icAvatar.path,
                        fit: BoxFit.cover,
                      );
                    })(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          // Name
          Text(
            userProvider.isLoading
                ? '-'
                : (userProvider.firstName != null &&
                          userProvider.firstName!.isNotEmpty
                      ? '${userProvider.firstName} ${userProvider.lastName ?? ''}'
                            .trim()
                      : (userProvider.username ?? 'Polzet User')),
            style: AppTextStyles.sectionHeading.copyWith(
              color: Theme.of(context).colorScheme.onBackground,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            userProvider.isLoading
                ? '-'
                : (userProvider.username != null
                      ? '@${userProvider.username}'
                      : '@polzet_user'),
            style: AppTextStyles.subText.copyWith(
              color: const Color(0XFF898989),
              fontSize: 13.7,
            ),
          ),
          if (userProvider.bio != null && userProvider.bio!.isNotEmpty) ...[
            const SizedBox(height: 8),
            ExpandableBio(bio: userProvider.bio!),
          ],
          const SizedBox(height: 20),
          // Stats
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _StatCard(
                  value: userProvider.following_count ?? '0',
                  label: AppLocalizations.of(context)!.revibe,
                  onTap: () =>
                      navigationPush(
                        context,
                        UserChase(
                          username: userProvider.username ?? '-',
                          followingCount: userProvider.following_count ?? '0',
                          followerCount: userProvider.followers_count ?? '0',
                          initialIndex: 1,
                        ),
                      ).then((_) {
                        _fetchCounts();
                      }),
                ),
                const SizedBox(width: 15),
                _StatCard(
                  value: userProvider.followers_count ?? '0',
                  label: AppLocalizations.of(context)!.vibe,
                  onTap: () =>
                      navigationPush(
                        context,
                        UserChase(
                          username: userProvider.username ?? '-',
                          followingCount: userProvider.following_count ?? '0',
                          followerCount: userProvider.followers_count ?? '0',
                          initialIndex: 0,
                        ),
                      ).then((_) {
                        _fetchCounts();
                      }),
                ),
                const SizedBox(width: 15),
                _StatCard(
                  value: userProvider.isLoading || _totalPollsCount == null
                      ? '0'
                      : _totalPollsCount.toString(),
                  label: AppLocalizations.of(context)!.polls,
                  onTap: () {},
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Action buttons
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        navigationPush(context, const EditProfile());
                      },
                      icon: const Icon(
                        FeatherIcons.edit2,
                        // Icons.edit_outlined,
                        size: 16,
                        color: Colors.white,
                      ),
                      label: Text(
                        AppLocalizations.of(context)!.editprofile,
                        style: AppTextStyles.subText.copyWith(
                          fontSize: 14.5,
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 38,
                  child: OutlinedButton(
                    onPressed: () {
                      final username = userProvider.username;
                      if (username != null && username.isNotEmpty) {
                        ShareService.shareProfile(
                          username: username,
                          profileId:
                              userProvider.userId?.toString() ?? username,
                          context: context,
                        );
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                        color: Color(0xFFDDDDDD),
                        width: 1,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.shareprofile,
                      style: AppTextStyles.subText.copyWith(
                        fontSize: 14.5,
                        color: Theme.of(context).colorScheme.onBackground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                // const SizedBox(width: 8),
                // const Icon(
                //   FeatherIcons.moreVertical,
                //   size: 25,
                //   color: Color(0XFF727272),
                // ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildDescriptionWithHashtags(
    BuildContext context,
    String description,
    AppTextColors txt,
  ) {
    final cleaned = description
        .replaceAll(RegExp(r'\s*\[inspired_by:[^\]]+\]'), '')
        .trim();
    return ExpandableDescriptionWithHashtags(
      description: cleaned,
      txt: txt,
    );
  }

  Widget _buildInspiredPostBadge(
    BuildContext context,
    InspiredByPost inspiredByPost,
  ) {
    final txt = AppTextColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
   
    final backgroundColor = isDark
        ? const Color(0xFF1E1517)
        : const Color(0x0D9B3046);
    final borderColor =
        isDark ? const Color(0xFF382328) : const Color(0xFFF3E4E7);

    final rawUsername = inspiredByPost.author.username.trim();
    final cleanUsername = rawUsername.startsWith('@')
        ? rawUsername.substring(1).trim()
        : rawUsername;
    final displayUsername =
        cleanUsername.isNotEmpty ? cleanUsername : 'user';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (displayUsername.isNotEmpty && displayUsername != 'user') {
          navigationPush(
            context,
            PublicProfileScreen(username: displayUsername),
          );
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcons.icInspire(
              size: 15,
              color: Theme.of(context).colorScheme.primary,
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 13.5,
                    color: txt.title,
                    fontWeight: FontWeight.w400,
                  ),
                  children: [
                    TextSpan(text: '${AppLocalizations.of(context)!.inspiredby} '),
                    TextSpan(
                      text: displayUsername,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(text: ' ${AppLocalizations.of(context)!.polllowercase
                    }'),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostVideoPlayer(UserPostModel post) {
    return PostVideoPlayer(
      video: post.video!,
      postId: post.id,
      userId: post.userId,
      username: post.user,
      displayName: () {
        final fn = post.userFirstName?.trim() ?? '';
        final ln = post.userLastName?.trim() ?? '';
        final full = '$fn $ln'.trim();
        return full.isNotEmpty ? full : post.user;
      }(),
      userProfileImage: post.userProfileImage,
      description: post.description,
      initialIsLiked: postLikeStates[post.id] ?? post.isLiked,
      initialLikesCount: postLikeCounts[post.id] ?? post.likesCount,
      initialCommentsCount: postCommentsCounts[post.id] ?? post.commentsCount,
      initialSharesCount: postSharesCounts[post.id] ?? post.sharesCount,
      initialInspiredCount: post.inspiredCount,
      initialIsSaved: postSaveStates[post.id] ?? post.isSaved,
      fitFeedResolution: true,
      onLikeChanged: (newIsLiked, newLikesCount) {
        if (!mounted) return;
        setState(() {
          postLikeStates[post.id] = newIsLiked;
          postLikeCounts[post.id] = newLikesCount;
        });
        if (newLikesCount > 0) {
          _fetchLikedUsersSilently(post.id, force: true);
        } else {
          setState(() {
            postLikedUsers.remove(post.id);
          });
        }
      },
      onCommentsCountChanged: (newCount) {
        if (!mounted) return;
        setState(() {
          postCommentsCounts[post.id] = newCount;
        });
      },
      onSaveChanged: (newIsSaved) {
        if (!mounted) return;
        setState(() {
          postSaveStates[post.id] = newIsSaved;
          post.isSaved = newIsSaved;
        });
      },
    );
  }

  Widget _buildPollVideoBlock(
    UserPostModel post, {
    bool addTopSpaceIfNoHeader = false,
  }) {
    if (!post.hasVideo) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Padding(
        padding: EdgeInsets.only(
          top: addTopSpaceIfNoHeader ? 5.h : 0,
          bottom: 12,
        ),
        child: _buildPostVideoPlayer(post),
      ),
    );
  }

  Widget _buildImagePostSection(BuildContext context, UserPostModel post) {
    final txt = AppTextColors.of(context);
    final hasImages = post.images.isNotEmpty;
    final hasVideo = post.hasVideo;
    final hasDescription = post.description.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasDescription) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: _buildDescriptionWithHashtags(
              context,
              post.description,
              txt,
            ),
          ),
        ],
        if (hasImages) ...[
          PostImagesCarousel(images: post.images),
        ],
        if (hasImages && hasVideo) SizedBox(height: 8.h),
        if (hasVideo) ...[
          _buildPostVideoPlayer(post),
        ],
      ],
    );
  }

  Widget _buildSimplePostCard(
    UserPostModel post, {
    required bool isImage,
    required UserProvider userProvider,
    int index = 0,
  }) {
    final txt = AppTextColors.of(context);
    final bool hasPolls = post.polls.isNotEmpty;
    final bool hasImages = post.images.isNotEmpty;
    final bool hasVideo = post.hasVideo;
    final bool hasDescription = post.description.trim().isNotEmpty;

    if (!hasPolls && !hasImages && !hasVideo && !hasDescription) {
      return const SizedBox.shrink();
    }
    if (hasPolls && post.polls.any((p) => p.options.isEmpty)) {
      return const SizedBox.shrink();
    }

    final poll = hasPolls ? post.polls.first : null;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final double pct1 = (poll != null && poll.options != null && poll.options!.isNotEmpty)
        ? poll.options![0].percentage
        : 0.0;
    final double pct2 = (poll != null && poll.options != null && poll.options!.length > 1)
        ? poll.options![1].percentage
        : 0.0;

    final firstImage = (poll == null || poll.options == null || poll.options!.isEmpty)
        ? null
        : (poll.options!
              .firstWhere(
                (o) => o.image != null,
                orElse: () => poll.options![0],
              )
              .image);

    final isLiked = postLikeStates[post.id] ?? post.isLiked;
    final isSaved = postSaveStates[post.id] ?? post.isSaved;
    final likesCount = postLikeCounts[post.id] ?? post.likesCount;
    final commentsCount = postCommentsCounts[post.id] ?? post.commentsCount;
    final sharesCount = postSharesCounts[post.id] ?? post.sharesCount;
    final viewLikes = postLikedUsers[post.id] ?? [];
    final currentUsername = userProvider.username ?? '';

    final String postUsername = post.user.isNotEmpty
        ? post.user
        : (userProvider.username ?? 'polzet_user');

    final bool isPolzetAi =
        post.user.trim().toLowerCase() == 'polzet_ai' ||
        postUsername.trim().toLowerCase() == 'polzet_ai';

    final String postDisplayName =
        (post.userFirstName != null && post.userFirstName!.isNotEmpty)
        ? '${post.userFirstName} ${post.userLastName ?? ''}'.trim()
        : (post.user == userProvider.username &&
                  userProvider.firstName != null &&
                  userProvider.firstName!.isNotEmpty
              ? '${userProvider.firstName} ${userProvider.lastName ?? ''}'
                    .trim()
              : postUsername);

    final String? postProfilePic =
        (post.userProfileImage != null && post.userProfileImage!.isNotEmpty)
        ? post.userProfileImage
        : (post.user == userProvider.username
              ? userProvider.profile_picture
              : null);

    final bool isAuthor =
        post.user.isEmpty ||
        post.user == userProvider.username ||
        (userProvider.userId != null &&
            post.userId != null &&
            post.userId == userProvider.userId?.toString());

    return ProfilePostCardAnimation(
      index: index,
      child: Container(
        margin: EdgeInsets.only(bottom: 20.h),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline,
            width: 1,
          ),
          boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 2)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(10.w, 10.h, 10.w, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () {
                      if (post.user.isNotEmpty &&
                          post.user != userProvider.username) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PublicProfileScreen(
                              userId: post.userId,
                              username: post.user,
                            ),
                          ),
                        );
                      }
                    },
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 42,
                          height: 42,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              ClipOval(
                                child: (() {
                                  if (isPolzetAi) {
                                    return Center(
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: 8,
                                          bottom: 0,
                                          left: 10,
                                          right: 9,
                                        ),
                                        child: Image.asset(
                                          Assets.images.icSplash.path,
                                        ),
                                      ),
                                    );
                                  }
                                  if (postProfilePic != null &&
                                      postProfilePic.isNotEmpty &&
                                      postProfilePic != 'null') {
                                    if (postProfilePic ==
                                            Assets.images.icAvatar.path ||
                                        postProfilePic
                                            .endsWith('ic_avatar.png')) {
                                      return Image.asset(
                                        Assets.images.icAvatar.path,
                                        fit: BoxFit.cover,
                                        width: double.infinity,
                                        height: double.infinity,
                                      );
                                    }
                                    if (postProfilePic.startsWith('assets/')) {
                                      return Image.asset(
                                        postProfilePic,
                                        fit: BoxFit.cover,
                                        width: double.infinity,
                                        height: double.infinity,
                                        errorBuilder: (_, __, ___) =>
                                            Image.asset(
                                              Assets.images.icAvatar.path,
                                              fit: BoxFit.cover,
                                              width: double.infinity,
                                              height: double.infinity,
                                            ),
                                      );
                                    }
                                    if (postProfilePic ==
                                        userProvider.profile_picture) {
                                      final cachedImage =
                                          _getCachedProfileImage(
                                            postProfilePic,
                                            userProvider,
                                          );
                                      if (cachedImage != null) {
                                        return Image.memory(
                                          cachedImage,
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                          height: double.infinity,
                                          errorBuilder: (_, __, ___) =>
                                              Image.asset(
                                                Assets.images.icAvatar.path,
                                                fit: BoxFit.cover,
                                                width: double.infinity,
                                                height: double.infinity,
                                              ),
                                        );
                                      }
                                    }
                                    final imageUrl =
                                        postProfilePic.startsWith('http')
                                        ? postProfilePic
                                        : (postProfilePic.startsWith('/')
                                              ? '${ApiConfig.baseUrlImage}$postProfilePic'
                                              : '${ApiConfig.baseUrlImage}/$postProfilePic');
                                    return CachedNetworkImage(
                                      imageUrl: imageUrl,
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      height: double.infinity,
                                      errorWidget: (_, __, ___) =>
                                          Image.asset(
                                            Assets.images.icAvatar.path,
                                            fit: BoxFit.cover,
                                            width: double.infinity,
                                            height: double.infinity,
                                          ),
                                    );
                                  }
                                  return Image.asset(
                                    Assets.images.icAvatar.path,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                  );
                                })(),
                              ),
                              if (isPolzetAi)
                                Positioned.fill(
                                  child: Image.asset(
                                    Assets.images.aiFrame.path,
                                    height: 55,
                                    width: 55,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  userProvider.isLoading && post.user.isEmpty
                                      ? '-'
                                      : postDisplayName,
                                  style: AppTextStyles.sectionHeading.copyWith(
                                    color: txt.title,
                                    fontSize: 14,
                                  ),
                                ),
                                if (isPolzetAi ||
                                    postUsername.trim().toLowerCase() ==
                                        'polzet') ...[
                                  SizedBox(width: 4.w),
                                  Image.asset(
                                    Assets.images.icVerify.path,
                                    height: 13,
                                    width: 13,
                                  ),
                                ],
                              ],
                            ),

                            Row(
                              children: [
                                Text(
                                  userProvider.isLoading && post.user.isEmpty
                                      ? '-'
                                      : '@$postUsername',
                                  style: AppTextStyles.bodyText.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: txt.body,
                                  ),
                                ),
                                Text(
                                  '  • ${_timeAgo(post.createdAt)}',
                                  style: AppTextStyles.subText.copyWith(
                                    color: txt.muted,
                                    fontWeight: FontWeight.w400,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (isPolzetAi) ...[
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 7.h,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onPrimary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            "assets/images/ic_ai_pick.png",
                            height: 15,
                            width: 15,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            'AI Pick',
                            style: AppTextStyles.subText.copyWith(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                              color: Theme.of(context).colorScheme.onBackground,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  GestureDetector(
                    onTapDown: (TapDownDetails details) async {
                      final screenSize = MediaQuery.of(context).size;
                      final double tapY = details.globalPosition.dy;
                      final double tapX = details.globalPosition.dx;
                      final bool showAbove = tapY > screenSize.height - 180;

                      final result = await showGeneralDialog<String>(
                        context: context,
                        barrierDismissible: true,
                        barrierLabel: 'Dismiss',
                        barrierColor: Colors.black.withOpacity(0.35),
                        transitionDuration: const Duration(milliseconds: 160),
                        pageBuilder: (ctx, anim1, anim2) {
                          return Stack(
                            children: [
                              Positioned(
                                top: showAbove ? null : tapY + 8,
                                bottom: showAbove
                                    ? (screenSize.height - tapY + 8)
                                    : null,
                                right: (screenSize.width - tapX - 20).clamp(
                                  12.0,
                                  screenSize.width - 160.0,
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: Container(
                                    width: 155,
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.tertiaryContainer,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.18),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (poll != null &&
                                            (post.is_polled_by_current_user ||
                                                isAuthor))
                                          InkWell(
                                            onTap: () => Navigator.pop(
                                              ctx,
                                              'view_result',
                                            ),
                                            child: Container(
                                              width: double.infinity,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 9,
                                                  ),
                                              child: Text(
                                               AppLocalizations.of(context)!.viewresult,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      color: txt.title,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      fontSize: 13.5,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        InkWell(
                                          onTap: () =>
                                              Navigator.pop(ctx, 'save_poll'),
                                          child: Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 9,
                                            ),
                                            child: Text(
                                              isSaved
                                                  ? AppLocalizations.of(context)!.unsavepoll
                                                  : AppLocalizations.of(context)!.savepoll,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    color: txt.title,
                                                    fontWeight: FontWeight.w500,
                                                    fontSize: 13.5,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        if (!isAuthor && post.user.isNotEmpty)
                                          InkWell(
                                            onTap: () => Navigator.pop(
                                              ctx,
                                              'go_to_profile',
                                            ),
                                            child: Container(
                                              width: double.infinity,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 9,
                                                  ),
                                              child: Text(
                                               AppLocalizations.of(context)!.gotoprofile,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      color: txt.title,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      fontSize: 13.5,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        if (isAuthor)
                                          InkWell(
                                            onTap: () => Navigator.pop(
                                              ctx,
                                              'delete_poll',
                                            ),
                                            child: Container(
                                              width: double.infinity,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 9,
                                                  ),
                                              child: Text(
                                                AppLocalizations.of(context)!.deletepoll,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      color: Colors.red,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      fontSize: 13.5,
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                        transitionBuilder: (ctx, anim1, anim2, child) {
                          return FadeTransition(
                            opacity: anim1,
                            child: ScaleTransition(
                              scale: CurvedAnimation(
                                parent: anim1,
                                curve: Curves.easeOutCubic,
                              ),
                              alignment: showAbove
                                  ? Alignment.bottomRight
                                  : Alignment.topRight,
                              child: child,
                            ),
                          );
                        },
                      );

                      if (result == 'view_result' && poll != null) {
                        final hasImages = _hasImageOptions(poll);
                        if (hasImages) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ImageResultScreen(
                                username: post.user.isNotEmpty
                                    ? post.user
                                    : (userProvider.username ?? ''),
                                postId: post.id,
                              ),
                            ),
                          );
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ThingsResultScreen(
                                username: post.user.isNotEmpty
                                    ? post.user
                                    : (userProvider.username ?? ''),
                                postId: post.id,
                              ),
                            ),
                          );
                        }
                      } else if (result == 'save_poll') {
                        _toggleSavePost(post);
                      } else if (result == 'go_to_profile') {
                        if (post.user.isNotEmpty &&
                            post.user != userProvider.username) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PublicProfileScreen(
                                userId: post.userId,
                                username: post.user,
                              ),
                            ),
                          );
                        }
                      } else if (result == 'delete_poll') {
                        showUserDeletePostDiolog(context, () {
                          Navigator.pop(context);
                          _deletePost(post.id);
                        });
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Icon(
                        Icons.more_vert,
                        size: 20,
                        color: Theme.of(context).colorScheme.onBackground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: Theme.of(context).colorScheme.outlineVariant),
            if (post.inspiredByPost != null)
              Padding(
                padding: EdgeInsets.fromLTRB(10.w, 4.h, 10.w, 6.h),
                child: _buildInspiredPostBadge(
                  context,
                  post.inspiredByPost!,
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(10.w, 5.h, 10.w, 10.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (poll == null) ...[
                    _buildImagePostSection(context, post),
                  ] else if (poll.pollType == 'hot_take') ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            poll.question,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              color: txt.title,
                            ),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Text(
                          '${poll.totalVotes} ${AppLocalizations.of(context)!.votes}',
                          style: AppTextStyles.subText.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        ),
                      ],
                    ),
                    if (post.description.isNotEmpty) ...[
                      SizedBox(height: 5.h),
                      _buildDescriptionWithHashtags(
                        context,
                        post.description,
                        txt,
                      ),
                    ],
                    if (firstImage != null) ...[
                      SizedBox(height: 12.h),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        child: CachedNetworkImage(
                          imageUrl: firstImage.resolvedUrl(
                            ApiConfig.baseUrlImage,
                          ),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: 150.h,
                          placeholder: (context, url) => Container(
                            color: Theme.of(context).colorScheme.background,
                            height: 150.h,
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          ),
                          errorWidget: (context, url, error) => Container(
                            color: Theme.of(context).colorScheme.background,
                            height: 150.h,
                            child: const Icon(Icons.error),
                          ),
                        ),
                      ),
                    ],
                    if (post.hasVideo) ...[
                      SizedBox(height: 12.h),
                      _buildPostVideoPlayer(post),
                    ],
                    const SizedBox(height: 15),
                    GestureDetector(
                      onTap: () {
                        if (post.is_polled_by_current_user) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ThingsResultScreen(
                                username: post.user,
                                postId: post.id,
                              ),
                            ),
                          );
                        }
                      },
                      child: SizedBox(
                        height: 50,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (!post.is_polled_by_current_user) {
                                    final optionId =
                                        (poll.options != null &&
                                            poll.options!.isNotEmpty)
                                        ? poll.options![0].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(
                                        poll,
                                        optionId,
                                        post,
                                      );
                                    }
                                  }
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: isDarkMode
                                        ? const Color(0xFF101F1B)
                                        : const Color(0xFFECFDF5),
                                    border: Border.all(
                                      color: isDarkMode
                                          ? const Color(0xFF19322A)
                                          : Colors.transparent,
                                      width: 1.5,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.card,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.card,
                                    ),
                                    child: Stack(
                                      children: [
                                        if (post.is_polled_by_current_user)
                                          Positioned.fill(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: FractionallySizedBox(
                                                widthFactor: pct1 / 100.0,
                                                child: Container(
                                                  color: isDarkMode
                                                      ? const Color(0xFF0F3A2E)
                                                      : const Color(
                                                          0xFF16A34A,
                                                        ).withOpacity(0.2),
                                                ),
                                              ),
                                            ),
                                          ),
                                        Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  post.is_polled_by_current_user
                                                  ? MainAxisAlignment.start
                                                  : MainAxisAlignment.center,
                                              children: [
                                                Image.asset(
                                                  Assets.images.icAgree.path,
                                                  height: 22,
                                                  width: 22,
                                                ),
                                                SizedBox(width: 10.w),
                                                Text(
                                                  'Agree',
                                                  style: AppTextStyles
                                                      .sectionHeading
                                                      .copyWith(
                                                        color: isDarkMode
                                                            ? const Color(
                                                                0xFF10B981,
                                                              )
                                                            : const Color(
                                                                0xFF059669,
                                                              ),
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w400,
                                                      ),
                                                ),
                                                if (post
                                                    .is_polled_by_current_user) ...[
                                                  const Spacer(),
                                                  Text(
                                                    '${pct1.round()}%',
                                                    style: AppTextStyles
                                                        .sectionHeading
                                                        .copyWith(
                                                          color: isDarkMode
                                                              ? const Color(
                                                                  0xFF10B981,
                                                                )
                                                              : const Color(
                                                                  0xFF059669,
                                                                ),
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (!post.is_polled_by_current_user) {
                                    final optionId =
                                        (poll.options != null &&
                                            poll.options!.length > 1)
                                        ? poll.options![1].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(
                                        poll,
                                        optionId,
                                        post,
                                      );
                                    }
                                  }
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: isDarkMode
                                        ? const Color(0xFF201315)
                                        : const Color(0xFFFDE5E5),
                                    border: Border.all(
                                      color: isDarkMode
                                          ? const Color(
                                              0xFFCB5B5B,
                                            ).withOpacity(0.5)
                                          : Colors.transparent,
                                      width: 1,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.card,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.card,
                                    ),
                                    child: Stack(
                                      children: [
                                        if (post.is_polled_by_current_user)
                                          Positioned.fill(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: FractionallySizedBox(
                                                widthFactor: pct2 / 100.0,
                                                child: Container(
                                                  color: isDarkMode
                                                      ? const Color(0xFF4C1D24)
                                                      : const Color(0xFFFECACA),
                                                ),
                                              ),
                                            ),
                                          ),
                                        Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  post.is_polled_by_current_user
                                                  ? MainAxisAlignment.start
                                                  : MainAxisAlignment.center,
                                              children: [
                                                Image.asset(
                                                  Assets.images.icDisagree.path,
                                                  height: 22,
                                                  width: 22,
                                                ),
                                                SizedBox(width: 10.w),
                                                Text(
                                                  'Disagree',
                                                  style: AppTextStyles
                                                      .sectionHeading
                                                      .copyWith(
                                                        color: isDarkMode
                                                            ? const Color(
                                                                0xFFE53E3E,
                                                              )
                                                            : const Color(
                                                                0xFFC81E1E,
                                                              ),
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w400,
                                                      ),
                                                ),
                                                if (post
                                                    .is_polled_by_current_user) ...[
                                                  const Spacer(),
                                                  Text(
                                                    '${pct2.round()}%',
                                                    style: AppTextStyles
                                                        .sectionHeading
                                                        .copyWith(
                                                          color: isDarkMode
                                                              ? const Color(
                                                                  0xFFE53E3E,
                                                                )
                                                              : const Color(
                                                                  0xFFC81E1E,
                                                                ),
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else if (poll.pollType == 'battle') ...[
                    _buildBattlePollSection(context, poll, post),
                  ] else if (poll.pollType == 'this_or_that') ...[
                    _buildThisOrThatPollSection(context, poll, post),
                  ] else if (poll.pollType == 'anonymous' &&
                      _hasImageOptions(poll) &&
                      _hasTextOptions(poll)) ...[
                    _buildAnonymousImageTextPollSection(context, poll, post),
                  ] else if (_hasImageOptions(poll)) ...[
                    if (poll.vottingType == 'single_choice')
                      _buildSingleChoiceImagePollSection(
                        context,
                        poll,
                        post,
                        userProvider,
                      )
                    else
                      _buildRankingImagePollSection(
                        context,
                        poll,
                        post,
                        userProvider,
                      ),
                  ] else if (_hasTextOptions(poll) || isPolzetAi) ...[
                    _buildTextPollSection(context, poll, post, userProvider),
                  ],
                  SizedBox(height: 12.h),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => _toggleLike(post.id),
                        child: isLiked
                            ? AppIcons.filledHeart(
                                key: const ValueKey('filled'),
                              )
                            : AppIcons.outlineHeart(
                                key: const ValueKey('outline'),
                              ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _showLikedUsersBottomSheet(
                          post.id,
                          currentUsername,
                        ),
                        child: Text(
                          likesCount > 0 ? '$likesCount' : '',
                          style: AppTextStyles.subText.copyWith(
                            color: txt.body,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      GestureDetector(
                        onTap: () =>
                            _showCommentsBottomSheet(post.id, currentUsername),
                        child: AppIcons.commnetBox(),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () =>
                            _showCommentsBottomSheet(post.id, currentUsername),
                        child: Text(
                          commentsCount > 0 ? '$commentsCount' : '',
                          style: AppTextStyles.subText.copyWith(
                            color: txt.body,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      GestureDetector(
                        onTap: () {
                          ShareService.sharePost(
                            post,
                            context: context,
                            usernameOverride: currentUsername,
                            onShareSuccess: (newCount) {
                              if (mounted) {
                                setState(() {
                                  postSharesCounts[post.id] = newCount;
                                });
                              }
                            },
                          );
                        },
                        child: Row(
                          children: [
                            AppIcons.sharePost(),
                            const SizedBox(width: 8),
                            Text(
                              sharesCount > 0 ? '$sharesCount' : '',
                              style: AppTextStyles.subText.copyWith(
                                color: txt.body,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8.w),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          final currentUserProvider =
                              Provider.of<UserProvider>(context, listen: false);
                          final currentUsername =
                              currentUserProvider.username?.trim() ?? '';
                          final currentUserId =
                              currentUserProvider.userId?.toString().trim() ??
                                  '';
                          final postUsername = post.user.trim();
                          final postUserId =
                              post.userId?.toString().trim() ?? '';

                          final bool isOwnPost = postUsername.isEmpty ||
                              (currentUsername.isNotEmpty &&
                                  postUsername.toLowerCase() ==
                                      currentUsername.toLowerCase()) ||
                              (currentUserId.isNotEmpty &&
                                  postUserId.isNotEmpty &&
                                  postUserId == currentUserId);

                          if (isOwnPost) {
                            showToast(
                              message:
                                  'You can’t create an inspired post from your own post.',
                            );
                            return;
                          }

                          navigationPush(
                            context,
                            NewPoll(
                              inspiredData:
                                  InspiredPollData.fromUserPost(post),
                              inspiredPostId: post.id,
                            ),
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcons.icInspire(
                              color: isDarkMode
                                  ? const Color(0xFF595959)
                                  : const Color(0xFF6D6C6C),
                            ),
                            if (post.inspiredCount > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${post.inspiredCount}',
                                style: AppTextStyles.subText.copyWith(
                                  color: txt.body,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => _toggleSavePost(post),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(scale: animation, child: child),
                          child: isSaved
                              ? AppIcons.filledSave(
                                  key: const ValueKey('saved_filled'),
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                )
                              : AppIcons.outlineSave(
                                  key: const ValueKey('saved_outline'),
                                ),
                        ),
                      ),
                    ],
                  ),
                  if (likesCount > 0 && viewLikes.isNotEmpty) ...[
                    SizedBox(height: 5.h),
                    GestureDetector(
                      onTap: () =>
                          _showLikedUsersBottomSheet(post.id, currentUsername),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          LikeUtils.buildLikeAvatarsStack(
                            context,
                            viewLikes,
                            avatarSize: 14,
                          ),
                          SizedBox(width: 5.w),
                          Expanded(
                            child: SizedBox(
                              height: 20.h,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: RichText(
                                  overflow: TextOverflow.ellipsis,
                                  text: LikeUtils.buildLikedByRichText(
                                    context,
                                    viewLikes,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getOptionPercentageText(UserPollOption option) {
    final percentage = option.percentage;
    if (percentage <= 0) {
      return "";
    }
    final num val = percentage == percentage.toInt()
        ? percentage.toInt()
        : percentage;
    return "$val%";
  }

  Widget _buildSingleChoiceImagePollSection(
    BuildContext context,
    UserPollQuestion poll,
    UserPostModel post,
    UserProvider userProvider,
  ) {
    final txt = AppTextColors.of(context);
    final validOptions = poll.options.where((o) => o.image != null).toList();
    if (validOptions.isEmpty) return const SizedBox.shrink();

    final hasUserPolled = post.is_polled_by_current_user;

    Widget optionsWidget;
    if (validOptions.length == 4) {
      optionsWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildSingleChoiceImageOptionCard(
                  context,
                  validOptions[0],
                  0,
                  poll,
                  post,
                  userProvider,
                  hasUserPolled,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildSingleChoiceImageOptionCard(
                  context,
                  validOptions[1],
                  1,
                  poll,
                  post,
                  userProvider,
                  hasUserPolled,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildSingleChoiceImageOptionCard(
                  context,
                  validOptions[2],
                  2,
                  poll,
                  post,
                  userProvider,
                  hasUserPolled,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildSingleChoiceImageOptionCard(
                  context,
                  validOptions[3],
                  3,
                  poll,
                  post,
                  userProvider,
                  hasUserPolled,
                ),
              ),
            ],
          ),
        ],
      );
    } else {
      optionsWidget = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(validOptions.length, (index) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: index < validOptions.length - 1 ? 10 : 0,
              ),
              child: _buildSingleChoiceImageOptionCard(
                context,
                validOptions[index],
                index,
                poll,
                post,
                userProvider,
                hasUserPolled,
              ),
            ),
          );
        }),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (poll.question.isNotEmpty) ...[
          SizedBox(height: 5.h),
          _buildQuestionRow(
            context,
            poll,
            txt,
            onVotesTap: () {
              BottomSheetUtils.showPollVotersBottomSheet(
                context: context,
                postId: post.id,
                question: poll.question,
                pollType: poll.pollType,
              );
            },
          ),
        ],
        if (post.description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: _buildDescriptionWithHashtags(
              context,
              post.description,
              txt,
            ),
          ),
        if (poll.question.isNotEmpty || post.description.isNotEmpty)
          SizedBox(height: 12.h),
        _buildPollVideoBlock(
          post,
          addTopSpaceIfNoHeader:
              poll.question.isEmpty && post.description.isEmpty,
        ),
        optionsWidget,
        SizedBox(height: 5.h),
      ],
    );
  }

  Widget _buildSingleChoiceImageOptionCard(
    BuildContext context,
    UserPollOption option,
    int index,
    UserPollQuestion poll,
    UserPostModel post,
    UserProvider userProvider,
    bool hasUserPolled,
  ) {
    Widget imageWidget = const SizedBox.shrink();
    if (option.image != null) {
      imageWidget = AppCachedNetworkImage(
        imageUrl: option.image!.resolvedUrl(ApiConfig.baseUrlImage),
        fit: BoxFit.cover,
        showSpinnerPlaceholder: true,
      );
    }

    return GestureDetector(
      onTap: hasUserPolled
          ? () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ImageResultScreen(
                    username: post.user.isNotEmpty
                        ? post.user
                        : (userProvider.username ?? ''),
                    postId: post.id,
                  ),
                ),
              );
            }
          : () {
              _submitSinglePollVote(poll, option.id, post);
            },
      child: SizedBox(
        height: 155.h,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: Stack(
              fit: StackFit.expand,
              children: [
                imageWidget,
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.60),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
                if (hasUserPolled)
                  Positioned(
                    bottom: 2,
                    left: 8.w,
                    right: 8.w,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (option.text != null && option.text!.isNotEmpty)
                          Text(
                            option.text!,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        if (_getOptionPercentageText(option).isNotEmpty)
                          Text(
                            _getOptionPercentageText(option),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  )
                else if (option.text != null && option.text!.isNotEmpty)
                  Positioned(
                    bottom: 5.h,
                    left: 8.w,
                    right: 8.w,
                    child: Text(
                      option.text!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRankingImagePollSection(
    BuildContext context,
    UserPollQuestion poll,
    UserPostModel post,
    UserProvider userProvider,
  ) {
    final txt = AppTextColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (poll.question.isNotEmpty) ...[
          SizedBox(height: 5.h),
          _buildQuestionRow(
            context,
            poll,
            txt,
            onVotesTap: () {
              BottomSheetUtils.showPollVotersBottomSheet(
                context: context,
                postId: post.id,
                question: poll.question,
                pollType: poll.pollType,
              );
            },
          ),
        ],
        if (post.description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: _buildDescriptionWithHashtags(
              context,
              post.description,
              txt,
            ),
          ),
        if (post.hasVideo) ...[
          SizedBox(height: 12.h),
          _buildPostVideoPlayer(post),
        ],
        Container(
          margin: const EdgeInsets.only(top: 12),
          height: 165.h,
          width: double.infinity,
          child: _buildImagesStack(post, poll, userProvider),
        ),
        SizedBox(height: 5.h),
      ],
    );
  }

  Widget _buildTextPollSection(
    BuildContext context,
    UserPollQuestion poll,
    UserPostModel post,
    UserProvider userProvider,
  ) {
    final txt = AppTextColors.of(context);
    final validOptions = poll.options
        .where((o) => o.text != null && o.text!.isNotEmpty)
        .toList();
    if (validOptions.isEmpty) return const SizedBox.shrink();

    final hasUserPolled = post.is_polled_by_current_user;
    final isSingleChoice = poll.vottingType == 'single_choice';
    final hasPostImage =
        post.images.isNotEmpty && post.images.first.url.isNotEmpty;
    final PostImage? postImage = hasPostImage ? post.images.first : null;
    final postProfilePic =
        (post.userProfileImage != null && post.userProfileImage!.isNotEmpty)
        ? post.userProfileImage
        : (post.user == userProvider.username
              ? userProvider.profile_picture
              : null);

    return GestureDetector(
      onTap: () {
        if (hasUserPolled) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ThingsResultScreen(
                username: post.user.isNotEmpty
                    ? post.user
                    : (userProvider.username ?? ''),
                postId: post.id,
              ),
            ),
          );
        } else if (!isSingleChoice) {
          Navigator.of(context)
              .push(
                MaterialPageRoute(
                  builder: (_) => UserThingsRanking(
                    firstName:
                        post.userFirstName ??
                        (post.user == userProvider.username
                            ? userProvider.firstName
                            : ''),
                    lastName:
                        post.userLastName ??
                        (post.user == userProvider.username
                            ? userProvider.lastName
                            : ''),
                    profileImage: postProfilePic,
                    post: post,
                    poll: poll,
                  ),
                ),
              )
              .then((result) {
                if (result == true) {
                  setState(() {});
                  _fetchSavedPosts();
                  _fetchPosts();
                }
              });
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (poll.question.isNotEmpty) ...[
            SizedBox(height: 5.h),
            _buildQuestionRow(
              context,
              poll,
              txt,
              onVotesTap: () {
                BottomSheetUtils.showPollVotersBottomSheet(
                  context: context,
                  postId: post.id,
                  question: poll.question,
                  pollType: poll.pollType,
                );
              },
            ),
          ],
          if (post.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _buildDescriptionWithHashtags(
                context,
                post.description,
                txt,
              ),
            ),
          if (poll.question.isNotEmpty || post.description.isNotEmpty)
            const SizedBox(height: 12),
          _buildPollVideoBlock(
            post,
            addTopSpaceIfNoHeader:
                poll.question.isEmpty && post.description.isEmpty,
          ),
          if (postImage != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              height: 165.h,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.button),
                child: AppCachedNetworkImage(
                  imageUrl: postImage.resolvedUrl(ApiConfig.baseUrlImage),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ],
          ...validOptions.asMap().entries.map((entry) {
            final optionIndex = entry.key;
            final option = entry.value;
            return _buildTextPollOption(
              context,
              option,
              optionIndex,
              poll,
              post,
              userProvider,
              isSingleChoice: isSingleChoice,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTextPollOption(
    BuildContext context,
    UserPollOption option,
    int optionIndex,
    UserPollQuestion poll,
    UserPostModel post,
    UserProvider userProvider, {
    required bool isSingleChoice,
  }) {
    final txt = AppTextColors.of(context);
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final hasUserPolled = post.is_polled_by_current_user;

    return GestureDetector(
      onTap: hasUserPolled
          ? () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ThingsResultScreen(
                    username: post.user.isNotEmpty
                        ? post.user
                        : (userProvider.username ?? ''),
                    postId: post.id,
                  ),
                ),
              );
            }
          : (isSingleChoice
                ? () {
                    _submitSinglePollVote(poll, option.id, post);
                  }
                : () {
                    final postProfilePic =
                        (post.userProfileImage != null &&
                            post.userProfileImage!.isNotEmpty)
                        ? post.userProfileImage
                        : (post.user == userProvider.username
                              ? userProvider.profile_picture
                              : null);
                    Navigator.of(context)
                        .push(
                          MaterialPageRoute(
                            builder: (_) => UserThingsRanking(
                              firstName:
                                  post.userFirstName ??
                                  (post.user == userProvider.username
                                      ? userProvider.firstName
                                      : ''),
                              lastName:
                                  post.userLastName ??
                                  (post.user == userProvider.username
                                      ? userProvider.lastName
                                      : ''),
                              profileImage: postProfilePic,
                              post: post,
                              poll: poll,
                            ),
                          ),
                        )
                        .then((result) {
                          if (result == true) {
                            setState(() {});
                            _fetchSavedPosts();
                            _fetchPosts();
                          }
                        });
                  }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        margin: EdgeInsets.only(bottom: 10.h),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.card),
          color: hasUserPolled
              ? (isDarkMode
                    ? const Color(0XFF2A2026).withOpacity(0.7)
                    : const Color(0xFFFCF9F9))
              : (isDarkMode
                    ? const Color(0xFF242831).withOpacity(0.7)
                    : Colors.white),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline,
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  option.text ?? '',
                  style: AppTextStyles.subText.copyWith(
                    color: txt.title,
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              if ((!isSingleChoice || hasUserPolled) &&
                  _getOptionPercentageText(option).isNotEmpty)
                Text(
                  _getOptionPercentageText(option),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagesStack(
    UserPostModel post, [
    UserPollQuestion? pollParam,
    UserProvider? userProviderParam,
  ]) {
    if (post.polls.isEmpty) return const SizedBox.shrink();

    List<PollOptionImage> validImages = [];
    UserPollQuestion? firstPollWithImages = pollParam;

    if (firstPollWithImages != null) {
      for (var option in firstPollWithImages.options) {
        if (option.image != null) {
          validImages.add(option.image!);
        }
      }
    } else {
      for (var p in post.polls) {
        for (var option in p.options) {
          if (option.image != null) {
            validImages.add(option.image!);
            firstPollWithImages ??= p;
          }
        }
      }
    }

    if (validImages.isEmpty || firstPollWithImages == null) {
      return const SizedBox.shrink();
    }

    List<Alignment> getAlignments(int totalImages) {
      switch (totalImages) {
        case 1:
          return [Alignment.center];
        case 2:
          return [Alignment.centerLeft, Alignment.centerRight];
        case 3:
          return [
            Alignment.centerLeft,
            Alignment.center,
            Alignment.centerRight,
          ];
        case 4:
        default:
          return [
            Alignment.centerLeft,
            Alignment.center,
            Alignment.centerRight,
            Alignment.centerRight,
          ];
      }
    }

    List<Alignment> alignments = getAlignments(validImages.length);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        double availableWidth = constraints.maxWidth;
        double imageHeight = 165.h;

        return GestureDetector(
          onTap: () => _showAllImagesGrid(
            post.id,
            firstPollWithImages!,
            post.is_polled_by_current_user,
            post,
          ),
          child: SizedBox(
            height: imageHeight,
            width: availableWidth,
            child: Stack(
              children: validImages
                  .asMap()
                  .entries
                  .map<Widget>((entry) {
                    int index = entry.key;
                    PollOptionImage imageData = entry.value;
                    Alignment alignment = alignments[index];
                    double imageWidth = (availableWidth * 0.7) - (index * 8.0);
                    imageWidth = imageWidth < 60.w ? 60.w : imageWidth;

                    return Align(
                      alignment: alignment,
                      child: Container(
                        margin: EdgeInsets.symmetric(horizontal: 3.w),
                        width: imageWidth,
                        height: imageHeight,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.background,
                            border: Border.all(
                              color: Theme.of(
                                context,
                              ).colorScheme.outlineVariant,
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                            child: CachedNetworkImage(
                              imageUrl: imageData.resolvedUrl(
                                ApiConfig.baseUrlImage,
                              ),
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              placeholder: (context, url) => Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20.r),
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.background,
                                ),
                                child: Center(
                                  child: Loader(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary.withOpacity(0.7),
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.button,
                                  ),
                                  color: isDarkMode
                                      ? const Color.fromARGB(104, 46, 46, 46)
                                      : Theme.of(
                                          context,
                                        ).colorScheme.background,
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.image_not_supported_outlined,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface.withOpacity(0.4),
                                    size: 30,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  })
                  .toList()
                  .reversed
                  .toList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildThisOrThatPollSection(
    BuildContext context,
    UserPollQuestion poll,
    UserPostModel post,
  ) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final option1 = (poll.options != null && poll.options!.isNotEmpty)
        ? poll.options![0].text ?? ''
        : '';
    final option2 = (poll.options != null && poll.options!.length > 1)
        ? poll.options![1].text ?? ''
        : '';

    final double pct1 = (poll.options != null && poll.options!.isNotEmpty)
        ? poll.options![0].percentage
        : 0.0;
    final double pct2 = (poll.options != null && poll.options!.length > 1)
        ? poll.options![1].percentage
        : 0.0;

    final hasImages = _hasImageOptions(poll);

    return GestureDetector(
      onTap: () {
        if (post.is_polled_by_current_user) {
          if (hasImages) {
            navigationPush(
              context,
              ImageResultScreen(username: post.user, postId: post.id),
            );
          } else {
            navigationPush(
              context,
              ThingsResultScreen(username: post.user, postId: post.id),
            );
          }
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (poll.question.isNotEmpty) ...[
            SizedBox(height: 5.h),
            _buildQuestionRow(context, poll, txt),
          ],
          if (post.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _buildDescriptionWithHashtags(
                context,
                post.description,
                txt,
              ),
            ),
          if (poll.question.isNotEmpty || post.description.isNotEmpty)
            const SizedBox(height: 12),
          _buildPollVideoBlock(
            post,
            addTopSpaceIfNoHeader:
                poll.question.isEmpty && post.description.isEmpty,
          ),
          if (hasImages) ...[
            GestureDetector(
              onTap: post.is_polled_by_current_user ? null : () {},
              child: SizedBox(
                height: 165.h,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: post.is_polled_by_current_user
                                ? null
                                : () {
                                    final optionId =
                                        (poll.options != null &&
                                            poll.options!.isNotEmpty)
                                        ? poll.options![0].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(
                                        poll,
                                        optionId,
                                        post,
                                      );
                                    }
                                  },
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimary.withOpacity(0.10),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: 1,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (poll.options != null &&
                                        poll.options!.isNotEmpty &&
                                        poll.options![0].image != null)
                                      AppCachedNetworkImage(
                                        imageUrl: poll.options![0].image!
                                            .resolvedUrl(
                                              ApiConfig.baseUrlImage,
                                            ),
                                        fit: BoxFit.cover,
                                        showSpinnerPlaceholder: true,
                                      ),
                                    Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            Colors.black.withOpacity(0.60),
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),
                                    if (post.is_polled_by_current_user)
                                      Positioned(
                                        bottom: 2,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              option1,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                            Text(
                                              '${pct1.round()}%',
                                              textAlign: TextAlign.center,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Positioned(
                                        bottom: 5.h,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Text(
                                          option1,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.bodyText
                                              .copyWith(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: post.is_polled_by_current_user
                                ? null
                                : () {
                                    final optionId =
                                        (poll.options != null &&
                                            poll.options!.length > 1)
                                        ? poll.options![1].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(
                                        poll,
                                        optionId,
                                        post,
                                      );
                                    }
                                  },
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimary.withOpacity(0.10),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: 1,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (poll.options != null &&
                                        poll.options!.length > 1 &&
                                        poll.options![1].image != null)
                                      AppCachedNetworkImage(
                                        imageUrl: poll.options![1].image!
                                            .resolvedUrl(
                                              ApiConfig.baseUrlImage,
                                            ),
                                        fit: BoxFit.cover,
                                        showSpinnerPlaceholder: true,
                                      ),
                                    Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            Colors.black.withOpacity(0.60),
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),
                                    if (post.is_polled_by_current_user)
                                      Positioned(
                                        bottom: 2,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              option2,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                            Text(
                                              '${pct2.round()}%',
                                              textAlign: TextAlign.center,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Positioned(
                                        bottom: 5.h,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Text(
                                          option2,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.bodyText
                                              .copyWith(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Center(
                      child: Container(
                        width: 36.w,
                        height: 36.h,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isDarkMode
                                ? const [Color(0xFFFFFFFF), Color(0xFFFCFCFC)]
                                : const [Color(0xFF111111), Color(0xFF2C2C2C)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          border: Border.all(
                            color: isDarkMode
                                ? const Color(0xFF2E323D)
                                : const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Or',
                          style: TextStyle(
                            color: isDarkMode ? Colors.black : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ] else ...[
            SizedBox(
              height: post.is_polled_by_current_user ? 70 : 50,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: post.is_polled_by_current_user
                              ? null
                              : () {
                                  final optionId =
                                      (poll.options != null &&
                                          poll.options!.isNotEmpty)
                                      ? poll.options![0].id
                                      : null;
                                  if (optionId != null) {
                                    _submitSinglePollVote(poll, optionId, post);
                                  }
                                },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDarkMode
                                  ? const Color(0xFF242831)
                                  : Colors.white,
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outline,
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  option1,
                                  style: AppTextStyles.sectionHeading.copyWith(
                                    color: isDarkMode
                                        ? Colors.white
                                        : const Color(0xFF1F2937),
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (post.is_polled_by_current_user) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    '${pct1.round()}%',
                                    style: AppTextStyles.bodyText.copyWith(
                                      color: isDarkMode
                                          ? Colors.white70
                                          : const Color(0xFF4B5563),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: TweenAnimationBuilder<double>(
                                      duration: const Duration(
                                        milliseconds: 800,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      tween: Tween<double>(
                                        begin: 0,
                                        end: (pct1 / 100.0).clamp(0.0, 1.0),
                                      ),
                                      builder: (_, value, __) => ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          100,
                                        ),
                                        child: LinearProgressIndicator(
                                          value: value,
                                          minHeight: 6,
                                          backgroundColor: isDarkMode
                                              ? const Color(0xFF2D2D2D)
                                              : const Color(0xFFF6F3F2),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 16.w),
                      Expanded(
                        child: GestureDetector(
                          onTap: post.is_polled_by_current_user
                              ? null
                              : () {
                                  final optionId =
                                      (poll.options != null &&
                                          poll.options!.length > 1)
                                      ? poll.options![1].id
                                      : null;
                                  if (optionId != null) {
                                    _submitSinglePollVote(poll, optionId, post);
                                  }
                                },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDarkMode
                                  ? const Color(0xFF242831)
                                  : Colors.white,
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outline,
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  option2,
                                  style: AppTextStyles.sectionHeading.copyWith(
                                    color: isDarkMode
                                        ? Colors.white
                                        : const Color(0xFF1F2937),
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (post.is_polled_by_current_user) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    '${pct2.round()}%',
                                    style: AppTextStyles.bodyText.copyWith(
                                      color: isDarkMode
                                          ? Colors.white70
                                          : const Color(0xFF4B5563),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: TweenAnimationBuilder<double>(
                                      duration: const Duration(
                                        milliseconds: 800,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      tween: Tween<double>(
                                        begin: 0,
                                        end: (pct2 / 100.0).clamp(0.0, 1.0),
                                      ),
                                      builder: (_, value, __) => ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          100,
                                        ),
                                        child: LinearProgressIndicator(
                                          value: value,
                                          minHeight: 6,
                                          backgroundColor: isDarkMode
                                              ? const Color(0xFF2D2D2D)
                                              : const Color(0xFFF6F3F2),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    top: (post.is_polled_by_current_user ? 35 : 25) - 16.h,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 36.w,
                        height: 36.h,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isDarkMode
                                ? const [Color(0xFFFFFFFF), Color(0xFFFCFCFC)]
                                : const [Color(0xFF111111), Color(0xFF2C2C2C)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          border: Border.all(
                            color: isDarkMode
                                ? const Color(0xFF2E323D)
                                : const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Or',
                          style: TextStyle(
                            color: isDarkMode ? Colors.black : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Future<void> _submitSinglePollVote(
    UserPollQuestion poll,
    int optionId,
    UserPostModel post,
  ) async {
    if (_votingPollPostIds.contains(post.id)) return;
    _votingPollPostIds.add(post.id);
    try {
      final List<Map<String, int>> votes = [
        {'option_id': optionId, 'rank': 1},
      ];

      final result = await ApiService.voteOnPollSingle(
        postId: post.id,
        votes: votes,
      );

      if (result['success'] == true || result['success'] == 1) {
        if (mounted) {
          setState(() {
            post.is_polled_by_current_user = true;

            final rawTotalVotes = result['data']?['total_votes'];
            if (rawTotalVotes is num) {
              poll.totalVotes = rawTotalVotes.toInt().toString();
            } else {
              final currentVotes = int.tryParse(poll.totalVotes) ?? 0;
              poll.totalVotes = (currentVotes + 1).toString();
            }

            final responseOptions = result['data']?['options'];
            if (responseOptions is List && responseOptions.isNotEmpty) {
              for (final optionData in responseOptions) {
                if (optionData is! Map) continue;
                final rawId = optionData['option_id'];
                if (rawId == null) continue;
                final optId = rawId is int ? rawId : (rawId as num).toInt();
                final pct =
                    (optionData['percentage'] as num?)?.toDouble() ?? 0.0;

                if (poll.options != null) {
                  for (var option in poll.options!) {
                    if (option.id == optId) {
                      option.percentage = pct;
                    }
                  }
                }
              }
            }
          });
        }

        showToast(message: 'Vote submitted!');
        _fetchSavedPosts();
        _fetchPosts();
      } else {
        showToast(
          message:
              result['message']?.toString() ??
              'Failed to submit vote. Please try again.',
        );
      }
    } catch (e) {
      debugPrint('Error voting: $e');
      showToast(message: 'An error occurred. Please try again.');
    } finally {
      _votingPollPostIds.remove(post.id);
    }
  }

  bool _hasImageOptions(UserPollQuestion poll) =>
      poll.options != null && poll.options!.any((o) => o.image != null);

  bool _hasTextOptions(UserPollQuestion poll) =>
      poll.options != null &&
      poll.options!.any((o) => o.text != null && o.text!.isNotEmpty);

  Widget _buildAnonymousImageTextPollSection(
    BuildContext context,
    UserPollQuestion poll,
    UserPostModel post,
  ) {
    final txt = AppTextColors.of(context);
    final validOptions = poll.options!
        .where((o) => o.image != null && o.text != null && o.text!.isNotEmpty)
        .toList();

    if (validOptions.isEmpty) return const SizedBox.shrink();

    final hasUserPolled = post.is_polled_by_current_user;

    Widget optionsWidget;
    if (validOptions.length == 4) {
      optionsWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[0],
                  0,
                  hasUserPolled,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[1],
                  1,
                  hasUserPolled,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[2],
                  2,
                  hasUserPolled,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[3],
                  3,
                  hasUserPolled,
                ),
              ),
            ],
          ),
        ],
      );
    } else if (validOptions.length == 3) {
      optionsWidget = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _buildAnonymousOptionCard(
              context,
              validOptions[0],
              0,
              hasUserPolled,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildAnonymousOptionCard(
              context,
              validOptions[1],
              1,
              hasUserPolled,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildAnonymousOptionCard(
              context,
              validOptions[2],
              2,
              hasUserPolled,
            ),
          ),
        ],
      );
    } else {
      optionsWidget = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(validOptions.length, (index) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: index < validOptions.length - 1 ? 10 : 0,
              ),
              child: _buildAnonymousOptionCard(
                context,
                validOptions[index],
                index,
                hasUserPolled,
              ),
            ),
          );
        }),
      );
    }

    return GestureDetector(
      onTap: () => _showAllImagesGrid(
        post.id,
        poll,
        post.is_polled_by_current_user,
        post,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (poll.question.isNotEmpty) ...[
            SizedBox(height: 5.h),
            _buildQuestionRow(context, poll, txt),
          ],
          if (post.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _buildDescriptionWithHashtags(
                context,
                post.description,
                txt,
              ),
            ),
          if (poll.question.isNotEmpty || post.description.isNotEmpty)
            SizedBox(height: 12.h),
          _buildPollVideoBlock(
            post,
            addTopSpaceIfNoHeader:
                poll.question.isEmpty && post.description.isEmpty,
          ),
          optionsWidget,
          SizedBox(height: 5.h),
        ],
      ),
    );
  }

  Widget _buildAnonymousOptionCard(
    BuildContext context,
    UserPollOption option,
    int index,
    bool hasUserPolled,
  ) {
    Widget imageWidget = const SizedBox.shrink();
    if (option.image != null) {
      imageWidget = AppCachedNetworkImage(
        imageUrl: option.image!.resolvedUrl(ApiConfig.baseUrlImage),
        fit: BoxFit.cover,
      );
    }

    return SizedBox(
      height: 165.h,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.button),
          child: Stack(
            fit: StackFit.expand,
            children: [
              imageWidget,
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.60),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              if (hasUserPolled)
                Positioned(
                  bottom: 2,
                  left: 8.w,
                  right: 8.w,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.text ?? '',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '${option.percentage.round()}%',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Positioned(
                  bottom: 5.h,
                  left: 8.w,
                  right: 8.w,
                  child: Text(
                    option.text ?? '',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyText.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBattlePollSection(
    BuildContext context,
    UserPollQuestion poll,
    UserPostModel post,
  ) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final option1 = (poll.options != null && poll.options!.isNotEmpty)
        ? poll.options![0].text ?? ''
        : '';
    final option2 = (poll.options != null && poll.options!.length > 1)
        ? poll.options![1].text ?? ''
        : '';

    final double pct1 = (poll.options != null && poll.options!.isNotEmpty)
        ? poll.options![0].percentage
        : 0.0;
    final double pct2 = (poll.options != null && poll.options!.length > 1)
        ? poll.options![1].percentage
        : 0.0;

    final hasImages = _hasImageOptions(poll);

    return GestureDetector(
      onTap: () {
        if (post.is_polled_by_current_user) {
          if (hasImages) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    ImageResultScreen(username: post.user, postId: post.id),
              ),
            );
          } else {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    ThingsResultScreen(username: post.user, postId: post.id),
              ),
            );
          }
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (poll.question.isNotEmpty) ...[
            SizedBox(height: 5.h),
            _buildQuestionRow(context, poll, txt),
          ],
          if (post.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _buildDescriptionWithHashtags(
                context,
                post.description,
                txt,
              ),
            ),
          if (poll.question.isNotEmpty || post.description.isNotEmpty)
            const SizedBox(height: 12),
          _buildPollVideoBlock(
            post,
            addTopSpaceIfNoHeader:
                poll.question.isEmpty && post.description.isEmpty,
          ),
          if (hasImages) ...[
            GestureDetector(
              onTap: post.is_polled_by_current_user ? null : () {},
              child: SizedBox(
                height: 165.h,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: post.is_polled_by_current_user
                                ? null
                                : () {
                                    final optionId =
                                        (poll.options != null &&
                                            poll.options!.isNotEmpty)
                                        ? poll.options![0].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(
                                        poll,
                                        optionId,
                                        post,
                                      );
                                    }
                                  },
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimary.withOpacity(0.10),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: 1,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (poll.options != null &&
                                        poll.options!.isNotEmpty &&
                                        poll.options![0].image != null)
                                      AppCachedNetworkImage(
                                        imageUrl: poll.options![0].image!
                                            .resolvedUrl(
                                              ApiConfig.baseUrlImage,
                                            ),
                                        fit: BoxFit.cover,
                                        showSpinnerPlaceholder: true,
                                      ),
                                    Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            Colors.black.withOpacity(0.60),
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),
                                    if (post.is_polled_by_current_user)
                                      Positioned(
                                        bottom: 2.h,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              option1,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                            Text(
                                              '${pct1.round()}%',
                                              textAlign: TextAlign.center,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Positioned(
                                        bottom: 5.h,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Text(
                                          option1,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.bodyText
                                              .copyWith(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: post.is_polled_by_current_user
                                ? null
                                : () {
                                    final optionId =
                                        (poll.options != null &&
                                            poll.options!.length > 1)
                                        ? poll.options![1].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(
                                        poll,
                                        optionId,
                                        post,
                                      );
                                    }
                                  },
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimary.withOpacity(0.10),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: 1,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.button,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (poll.options != null &&
                                        poll.options!.length > 1 &&
                                        poll.options![1].image != null)
                                      AppCachedNetworkImage(
                                        imageUrl: poll.options![1].image!
                                            .resolvedUrl(
                                              ApiConfig.baseUrlImage,
                                            ),
                                        fit: BoxFit.cover,
                                        showSpinnerPlaceholder: true,
                                      ),
                                    Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            Colors.black.withOpacity(0.60),
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),
                                    if (post.is_polled_by_current_user)
                                      Positioned(
                                        bottom: 2.h,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              option2,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                            Text(
                                              '${pct2.round()}%',
                                              textAlign: TextAlign.center,
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Positioned(
                                        bottom: 5.h,
                                        left: 8.w,
                                        right: 8.w,
                                        child: Text(
                                          option2,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.bodyText
                                              .copyWith(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Center(
                      child: Container(
                        width: 36.w,
                        height: 36.h,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isDarkMode
                                ? const [Color(0xFFFFFFFF), Color(0xFFFCFCFC)]
                                : const [Color(0xFF111111), Color(0xFF2C2C2C)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          border: Border.all(
                            color: isDarkMode
                                ? const Color(0xFF2E323D)
                                : const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Vs',
                          style: TextStyle(
                            color: isDarkMode ? Colors.black : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            SizedBox(
              height: post.is_polled_by_current_user ? 70 : 60,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (post.is_polled_by_current_user) {
                              _onBattleOptionTap(post, poll, false);
                            } else {
                              final optionId =
                                  (poll.options != null &&
                                      poll.options!.isNotEmpty)
                                  ? poll.options![0].id
                                  : null;
                              if (optionId != null) {
                                _submitSinglePollVote(poll, optionId, post);
                              }
                            }
                          },
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.onPrimary.withOpacity(0.10),
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimary.withOpacity(0.2),
                                width: 1.2,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (post.is_polled_by_current_user) ...[
                                  Text(
                                    '${pct1.round()}%',
                                    style: AppTextStyles.bodyText.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onBackground,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                                Text(
                                  option1,
                                  style: AppTextStyles.sectionHeading.copyWith(
                                    color: txt.title,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (post.is_polled_by_current_user) {
                              _onBattleOptionTap(post, poll, false);
                            } else {
                              final optionId =
                                  (poll.options != null &&
                                      poll.options!.length > 1)
                                  ? poll.options![1].id
                                  : null;
                              if (optionId != null) {
                                _submitSinglePollVote(poll, optionId, post);
                              }
                            }
                          },
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.onPrimary.withOpacity(0.10),
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimary.withOpacity(0.2),
                                width: 1.2,
                              ),
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (post.is_polled_by_current_user) ...[
                                  SizedBox(height: 4.h),
                                  Text(
                                    '${pct2.round()}%',
                                    style: AppTextStyles.bodyText.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onBackground,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                                Text(
                                  option2,
                                  style: AppTextStyles.sectionHeading.copyWith(
                                    color: txt.title,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Center(
                    child: Container(
                      width: 36.w,
                      height: 36.h,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isDarkMode
                              ? const [Color(0xFFFFFFFF), Color(0xFFFCFCFC)]
                              : const [Color(0xFF111111), Color(0xFF2C2C2C)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        border: Border.all(
                          color: isDarkMode
                              ? const Color(0xFF2E323D)
                              : const Color(0xFFE5E7EB),
                          width: 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Vs',
                        style: TextStyle(
                          color: isDarkMode ? Colors.black : Colors.white,
                          fontStyle: FontStyle.italic,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestionRow(
    BuildContext context,
    UserPollQuestion poll,
    AppTextColors txt, {
    VoidCallback? onVotesTap,
  }) {
    final votes = int.tryParse(poll.totalVotes) ?? 0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            poll.question,
            style: AppTextStyles.bodyText.copyWith(
              color: txt.heading,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (votes > 0) ...[
          SizedBox(width: 8.w),
          GestureDetector(
            onTap: onVotesTap,
            behavior: HitTestBehavior.opaque,
            child: Text(
              '${poll.totalVotes} ${AppLocalizations.of(context)!.votes}',
              style: AppTextStyles.bodyText.copyWith(
                color: Theme.of(context).colorScheme.onPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ],
    );
  }
}


// ─── Stat Card ────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String value;
  final String label;
  final VoidCallback onTap;
  const _StatCard({
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0x00000000).withOpacity(0.06),
              blurRadius: 2,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppTextStyles.sectionHeading.copyWith(
                color: Theme.of(context).colorScheme.onBackground,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: AppTextStyles.bodyText.copyWith(
                color: const Color(0xFF898989),
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(this._tabBar);

  final TabBar _tabBar;

  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: isDark
          ? Theme.of(context).colorScheme.background
          : Theme.of(context).colorScheme.background,
      padding: EdgeInsets.symmetric(horizontal: 12.w),
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return true;
  }
}

class ProfilePostCardAnimation extends StatefulWidget {
  final Widget child;
  final int index;

  const ProfilePostCardAnimation({
    super.key,
    required this.child,
    required this.index,
  });

  @override
  State<ProfilePostCardAnimation> createState() =>
      _ProfilePostCardAnimationState();
}

class _ProfilePostCardAnimationState extends State<ProfilePostCardAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacityAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );

    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 1.0, curve: Curves.easeOut),
      ),
    );

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0.0, 0.08), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.0, 1.0, curve: Curves.easeOutCubic),
          ),
        );

    final int delayMs = widget.index < 4 ? (widget.index * 80) : 0;
    Future.delayed(Duration(milliseconds: delayMs), () {
      if (mounted) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacityAnimation,
      child: SlideTransition(position: _slideAnimation, child: widget.child),
    );
  }
}
