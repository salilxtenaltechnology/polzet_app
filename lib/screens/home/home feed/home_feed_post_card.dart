// ignore_for_file: deprecated_member_use, unused_local_variable, must_be_immutable, unused_element, avoid_function_literals_in_foreach_calls, dead_code, non_constant_identifier_names

import 'dart:async';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:polzet_app/widgets/image/app_cached_network_image.dart';
import 'package:polzet_app/api/api_service.dart';
import 'package:polzet_app/widgets/show_toast.dart';
import 'package:provider/provider.dart';

import '../../../../api/api_config.dart';
import '../../../api/services/like/like_service.dart';
import '../../../api/services/share/share_service.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/themes/app_text_colors.dart';
import '../../../core/themes/app_text_styles.dart';
import '../../../gen/assets.gen.dart';
import '../../../mixin/utility_mixins.dart';
import '../../../models/like/like_uers_model.dart';
import '../../../models/posts/homefeed_posts_model.dart';
import '../../../provider/user_provider.dart';
import '../../../widgets/base64/image_convert.dart';
import '../../../core/utils/bottomsheet_util.dart';
import '../../../core/utils/like_util.dart';
import '../../../widgets/dialog/custom_diolog.dart';
import '../../../widgets/image/post_images_carousel.dart';
import '../../../widgets/video/post_video_player.dart';
import '../dashboard/dashboard_import.dart';
import '../home_imports.dart';
import '../profile/public/public_profile_screen.dart';
import 'rank/image/homefeed_image_ranking.dart';
import 'rank/result/image/image_result_screen.dart';
import 'rank/result/things/things_result_screen.dart';
import 'rank/things/homefeed_things_ranking.dart';
import '../../../languages/l10n/generated/app_localizations.dart';
import '../../../models/poll/inspired_poll_data.dart';
import '../create/poll/new_poll.dart';

class HomeFeedPostCard extends StatefulWidget {
  final HomeFeedPost post;
  final VoidCallback? onPressed;
  Function(List<int>)? onImageSelectionChanged;
  HomeFeedPostCard({
    super.key,
    required this.post,
    this.onPressed,
    this.onImageSelectionChanged,
  });

  static final Map<String, String> globallyChasedUserStates = {};
  static final Map<String, Timer> activeChaseTimers = {};

  @override
  State<HomeFeedPostCard> createState() => _HomeFeedPostCardState();
}

class _HomeFeedPostCardState extends State<HomeFeedPostCard> with UtilityMixin {
  late bool isLike;
  late bool isSaved;
  bool isSaveLoading = false;
  late int likesCount;
  late int commentsCount;
  late int sharesCount;
  List<LikeUser> viewLikes = [];
  late String? user_id;
  bool isLikeLoading = false;
  List<int> randomImageIndices = [];
  double? percentage;
  late Random random;
  List<int> selectionOrder = [];
  Map<String, List<int>> selectedOptions = {};

  bool isPollVoting = false;
  Map<String, bool> pollVotingStates = {};
  Map<String, Set<int>> votedOptions = {};
  Map<String, int> pollTotalVotes = {};
  Map<String, bool> pollResultsLoaded = {};

  Uint8List? _profileImageBytes;

  final Map<int, double> _cachedPercentages = {};

  final Map<int, bool> _animationDone = {};

  bool isUserBlocked = false;
  HomeFeedVideo? _effectiveVideo;
  Timer? _videoPollTimer;
  int _videoPollAttempts = 0;
  bool _isPollingVideo = false;

  @override
  void initState() {
    super.initState();
    random = Random();
    isLike = widget.post.isLikedByCurrentUser;
    isSaved = widget.post.isSaved;
    likesCount = widget.post.likesCount;
    commentsCount = widget.post.commentsCount;
    viewLikes = [];
    sharesCount = widget.post.sharesCount;
    _effectiveVideo = widget.post.video;
    _syncVideoProcessingPoll();

    final userProvider = Provider.of<UserProvider>(context, listen: false);
    user_id = userProvider.userId;

    if (likesCount > 0) {
      _fetchLikedUsersSilently();
    }

    if (widget.post.followingStatus != 'none') {
      HomeFeedPostCard.globallyChasedUserStates[widget.post.user.userid] =
          'hidden';
    }

    if (widget.post.user.profileImage != null &&
        widget.post.user.profileImage!.isNotEmpty) {
      _profileImageBytes = getProfileImage(widget.post.user.profileImage);
    }

    for (var poll in widget.post.polls) {
      if (poll.totalVotes == 0) {
        int sum = 0;
        for (var option in poll.options) {
          sum += option.originalVoteCount;
        }
        if (sum > 0) {
          poll.totalVotes = sum;
        }
      }
      pollTotalVotes[poll.id.toString()] = poll.totalVotes;
      for (var option in poll.options) {
        option.voteCount = poll.totalVotes;
      }
    }

    final bool alreadyVoted = widget.post.isPolledByCurrentUser;

    if (alreadyVoted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final poll in widget.post.polls) {
          //3  _fetchAndApplyPollResults(poll);
        }
      });
    }
  }

  @override
  void dispose() {
    _videoPollTimer?.cancel();
    super.dispose();
  }

  void _syncVideoProcessingPoll() {
    final video = _effectiveVideo;
    if (video == null || !video.isProcessing) {
      _videoPollTimer?.cancel();
      _videoPollTimer = null;
      return;
    }
    if (_videoPollTimer != null) return;
    _videoPollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _pollProcessingVideo(),
    );
    Future.microtask(_pollProcessingVideo);
  }

  Future<void> _pollProcessingVideo() async {
    if (!mounted || _isPollingVideo) return;
    final current = _effectiveVideo;
    if (current == null || !current.isProcessing || _videoPollAttempts >= 30) {
      _videoPollTimer?.cancel();
      _videoPollTimer = null;
      return;
    }

    _isPollingVideo = true;
    _videoPollAttempts += 1;
    try {
      final updated = await ApiService().getSinglePost(
        widget.post.user.username,
        widget.post.id,
      );
      if (!mounted) return;
      final updatedVideo = updated.video;
      if (updatedVideo != null) {
        setState(() {
          _effectiveVideo = updatedVideo;
        });
        if (!updatedVideo.isProcessing) {
          _videoPollTimer?.cancel();
          _videoPollTimer = null;
        }
      }
    } catch (e) {
      debugPrint('Error polling video processing status: $e');
    } finally {
      _isPollingVideo = false;
    }
  }

  @override
  void didUpdateWidget(covariant HomeFeedPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.post.id != oldWidget.post.id ||
        widget.post.video != oldWidget.post.video) {
      _effectiveVideo = widget.post.video;
      _videoPollAttempts = 0;
      _syncVideoProcessingPoll();
    }
    if (widget.post.isSaved != oldWidget.post.isSaved) {
      isSaved = widget.post.isSaved;
    }
    if (widget.post.followingStatus != oldWidget.post.followingStatus) {
      if (widget.post.followingStatus != 'none') {
        HomeFeedPostCard.globallyChasedUserStates[widget.post.user.userid] =
            'hidden';
      }
    }
    for (var poll in widget.post.polls) {
      if (poll.totalVotes == 0) {
        int sum = 0;
        for (var option in poll.options) {
          sum += option.originalVoteCount;
        }
        if (sum > 0) {
          poll.totalVotes = sum;
        }
      }
      for (var option in poll.options) {
        option.voteCount = poll.totalVotes;
      }
    }
  }

  Future<void> _fetchLikedUsersSilently({bool force = false}) async {
    if (!force && viewLikes.isNotEmpty) return;
    try {
      final users = await ApiService().fetchLikedUsers(widget.post.id);
      if (mounted) {
        setState(() {
          viewLikes = users.take(3).toList();
        });
      }
    } catch (e) {
      debugPrint('Error fetching liked users in HomeFeedPostCard: $e');
    }
  }

  Future<void> _toggleLike() async {
    if (isLikeLoading) return;

    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final currentUserId = userProvider.userId ?? '';
    final currentUsername = userProvider.username ?? '';
    final currentUserImage = userProvider.profile_picture;

    final previousIsLike = isLike;
    final previousLikesCount = likesCount;
    final previousViewLikes = List<LikeUser>.from(viewLikes);

    setState(() {
      isLike = !isLike;
      if (isLike) {
        likesCount++;
        viewLikes.insert(
          0,
          LikeUser(
            id: currentUserId,
            username: currentUsername,
            profileImage: currentUserImage,
          ),
        );
        if (viewLikes.length > 3) viewLikes = viewLikes.take(3).toList();
      } else {
        likesCount--;
        viewLikes.removeWhere((like) => like.username == currentUsername);
      }
      isLikeLoading = true;
    });

    final result = await LikeService().togglePostLike(
      context: context,
      postId: widget.post.id,
      currentLikeState: previousIsLike,
      currentLikesCount: previousLikesCount,
    );

    setState(() {
      isLikeLoading = false;
      if (!result.success) {
        isLike = previousIsLike;
        likesCount = previousLikesCount;
        viewLikes = previousViewLikes;
        if (result.message.isNotEmpty) showToast(message: result.message);
      } else {
        isLike = result.isLiked;
        likesCount = result.likesCount;
      }
    });

    if (result.success) {
      if (likesCount > 0) {
        _fetchLikedUsersSilently(force: true);
      } else {
        setState(() {
          viewLikes = [];
        });
      }
    }
  }

  Future<void> _toggleSave() async {
    if (isSaveLoading) return;

    final previousIsSaved = isSaved;

    setState(() {
      isSaved = !isSaved;
      widget.post.isSaved = isSaved;
      isSaveLoading = true;
    });

    try {
      final res = await ApiService().toggleSavePost(postId: widget.post.id);
      if (mounted) {
        final dynamic savedVal =
            res['is_saved'] ?? res['is_saved_by_current_user'] ?? res['saved'];
        if (savedVal != null) {
          final bool serverSaved =
              savedVal == true ||
              savedVal == 1 ||
              savedVal.toString().toLowerCase() == 'true';
          setState(() {
            isSaved = serverSaved;
            widget.post.isSaved = serverSaved;
          });
        }
      }
    } catch (e) {
      debugPrint('Error toggling save post: $e');
      if (mounted) {
        setState(() {
          isSaved = previousIsSaved;
          widget.post.isSaved = previousIsSaved;
        });
        showToast(message: 'Failed to update save status');
      }
    } finally {
      if (mounted) {
        setState(() {
          isSaveLoading = false;
        });
      }
    }
  }

  void _showBlockUserConfirmationDialog() {
    showBlockUserDiolog(context, () async {
      Navigator.of(context).pop();
      await _handleBlockToggle();
    }, isUserBlocked);
  }

  Future<void> _handleBlockToggle() async {
    final targetUserId = widget.post.user.userid;
    if (targetUserId.isEmpty) {
      showToast(message: 'User ID not found');
      return;
    }

    try {
      final result = isUserBlocked
          ? await ApiService().unblockUser(targetUserId)
          : await ApiService().blockUser(targetUserId);

      if (!mounted) return;

      if (result['success'] == true || result['success'] == 1) {
        setState(() {
          isUserBlocked = !isUserBlocked;
        });
        showToast(
          message: isUserBlocked
              ? 'User blocked successfully'
              : 'User unblocked successfully',
        );
      } else {
        showToast(
          message:
              result['message']?.toString() ??
              (isUserBlocked
                  ? 'Failed to unblock user'
                  : 'Failed to block user'),
        );
      }
    } catch (e) {
      debugPrint('Error in block/unblock user: $e');
      if (mounted) {
        showToast(message: 'Something went wrong');
      }
    }
  }

  Future<String?> _getCurrentUsername() async =>
      Provider.of<UserProvider>(context, listen: false).username;

  void _showCommentsBottomSheet(String postId) async {
    final currentUsername = await _getCurrentUsername();
    BottomSheetUtils.showCommentsBottomSheet(
      context: context,
      postId: postId,
      currentUsername: currentUsername,
      onCommentsCountChanged: (newCount) =>
          setState(() => commentsCount = newCount),
    );
  }

  void _showLikedUsersBottomSheet() =>
      BottomSheetUtils.showLikedUsersBottomSheet(
        context: context,
        postId: widget.post.id,
      );

  // void _showThingsPostVotersBottomSheet(HomeFeedPoll poll) {
  //   poll.options.sort((a, b) {
  //     if (a.rankPosition != null && b.rankPosition != null) {
  //       return a.rankPosition!.compareTo(b.rankPosition!);
  //     }
  //     return b.percentage.compareTo(a.percentage);
  //   });
  //   BottomSheetUtils.showThingsPollVotersBottomSheet(
  //     context: context,
  //     poll: poll,
  //     postId: widget.post.id,
  //   );
  // }

  bool _hasImageOptions(HomeFeedPoll poll) =>
      poll.options.any((o) => o.image != null);

  bool _hasTextOptions(HomeFeedPoll poll) =>
      poll.options.any((o) => o.text != null && o.text!.isNotEmpty);

  List<PollOptionImage> _getPollImages(HomeFeedPoll poll) =>
      poll.options.where((o) => o.image != null).map((o) => o.image!).toList();

  void _showAllImagesGrid(
    List<PollOptionImage> images,
    HomeFeedPost post,
    HomeFeedPoll poll,
  ) {
    if (post.isPolledByCurrentUser) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ImageResultScreen(
            username: post.user.username,
            postId: post.id.toString(),
          ),
        ),
      );
    } else {
      Navigator.of(context)
          .push(
            MaterialPageRoute(
              builder: (_) => HomefeedImageRanking(
                user: post.user,
                poll: poll,
                post: post,
                question: poll.question,
                images: poll.options,
                createdAt: post.createdAt,
                postId: post.id,
                pollId: poll.id,
              ),
            ),
          )
          .then((result) {
            if (result == true) setState(() {});
          });
    }
  }

  String _getPercentageText(HomeFeedPoll poll, HomeFeedPollOption option) {
    final pollKey = poll.id.toString();
    if (pollVotingStates[pollKey] == true) {
      return "";
    }
    final percentage = option.percentage;
    final num val = percentage == percentage.toInt()
        ? percentage.toInt()
        : percentage;
    return "$val%";
  }

  String _getPercentageTextForValue(HomeFeedPoll poll, double percentage) {
    final pollKey = poll.id.toString();
    if (pollVotingStates[pollKey] == true) {
      return "";
    }
    final num val = percentage == percentage.toInt()
        ? percentage.toInt()
        : percentage;
    return "$val%";
  }

  Future<void> _submitPollVotes(HomeFeedPoll poll) async {
    final pollKey = poll.id.toString();
    if (pollVotingStates[pollKey] == true) return;
    final previousSelected = List<int>.from(selectedOptions[pollKey] ?? []);
    final previousIsPolled = widget.post.isPolledByCurrentUser;
    final previousTotalVotes = poll.totalVotes;
    final previousPercentages = poll.options.map((o) => o.percentage).toList();

    setState(() {
      pollVotingStates[pollKey] = true;
      selectedOptions[pollKey] = [];
    });

    try {
      final List<Map<String, int>> votes = [];
      for (int i = 0; i < previousSelected.length; i++) {
        final option = poll.options[previousSelected[i]];
        votes.add({'option_id': option.id, 'rank': i + 1});
      }

      final result = await ApiService.voteOnPollMultiple(
        postId: widget.post.id,
        votes: votes,
      );

      if (result['success'] == true || result['success'] == 1) {
        if (mounted) {
          setState(() {
            widget.post.isPolledByCurrentUser = true;
            pollResultsLoaded[pollKey] = true;
            pollVotingStates[pollKey] = false;

            final responseOptions = result['data']?['options'];
            if (responseOptions is List && responseOptions.isNotEmpty) {
              for (final optionData in responseOptions) {
                if (optionData is! Map) continue;
                final rawId = optionData['option_id'];
                if (rawId == null) continue;
                final optId = rawId is int ? rawId : (rawId as num).toInt();
                final pct =
                    (optionData['percentage'] as num?)?.toDouble() ?? 0.0;

                for (var option in poll.options) {
                  if (option.id == optId) {
                    option.percentage = pct;
                  }
                }
              }
            }

            final rawTotalVotes = result['data']?['total_votes'];
            if (rawTotalVotes is num) {
              poll.totalVotes = rawTotalVotes.toInt();
            } else {
              poll.totalVotes = previousTotalVotes + 1;
            }
            pollTotalVotes[pollKey] = poll.totalVotes;
          });
        }

        showToast(message: 'Vote submitted!');
        _updatePostInDashboard();
      } else {
        setState(() {
          widget.post.isPolledByCurrentUser = previousIsPolled;
          poll.totalVotes = previousTotalVotes;
          for (int i = 0; i < poll.options.length; i++) {
            if (i < previousPercentages.length) {
              poll.options[i].percentage = previousPercentages[i];
            }
          }
          selectedOptions[pollKey] = previousSelected;
          pollVotingStates[pollKey] = false;
        });
        showToast(
          message:
              result['message'] ?? 'Failed to submit votes. Please try again.',
        );
      }
    } catch (e) {
      debugPrint('Error submitting poll votes: $e');
      setState(() {
        widget.post.isPolledByCurrentUser = previousIsPolled;
        poll.totalVotes = previousTotalVotes;
        for (int i = 0; i < poll.options.length; i++) {
          if (i < previousPercentages.length) {
            poll.options[i].percentage = previousPercentages[i];
          }
        }
        selectedOptions[pollKey] = previousSelected;
        pollVotingStates[pollKey] = false;
      });
      showToast(message: 'An error occurred. Please try again.');
    }
  }

  Future<void> _submitSinglePollVote(HomeFeedPoll poll, int optionId) async {
    final pollKey = poll.id.toString();
    if (pollVotingStates[pollKey] == true) return;
    final previousIsPolled = widget.post.isPolledByCurrentUser;
    final previousTotalVotes = poll.totalVotes;
    final previousPercentages = poll.options.map((o) => o.percentage).toList();

    setState(() {
      pollVotingStates[pollKey] = true;
    });

    try {
      final List<Map<String, int>> votes = [
        {'option_id': optionId, 'rank': 1},
      ];

      final result = await ApiService.voteOnPollSingle(
        postId: widget.post.id,
        votes: votes,
      );

      if (result['success'] == true || result['success'] == 1) {
        if (mounted) {
          setState(() {
            widget.post.isPolledByCurrentUser = true;
            pollResultsLoaded[pollKey] = true;
            pollVotingStates[pollKey] = false;

            final responseOptions = result['data']?['options'];
            if (responseOptions is List && responseOptions.isNotEmpty) {
              for (final optionData in responseOptions) {
                if (optionData is! Map) continue;
                final rawId = optionData['option_id'];
                if (rawId == null) continue;
                final optId = rawId is int ? rawId : (rawId as num).toInt();
                final pct =
                    (optionData['percentage'] as num?)?.toDouble() ?? 0.0;

                for (var option in poll.options) {
                  if (option.id == optId) {
                    option.percentage = pct;
                  }
                }
              }
            }

            final rawTotalVotes = result['data']?['total_votes'];
            if (rawTotalVotes is num) {
              poll.totalVotes = rawTotalVotes.toInt();
            } else {
              poll.totalVotes = previousTotalVotes + 1;
            }
            pollTotalVotes[pollKey] = poll.totalVotes;
          });
        }

        showToast(message: 'Vote submitted!');
        _updatePostInDashboard();
      } else {
        if (mounted) {
          setState(() {
            widget.post.isPolledByCurrentUser = previousIsPolled;
            poll.totalVotes = previousTotalVotes;
            for (int i = 0; i < poll.options.length; i++) {
              if (i < previousPercentages.length) {
                poll.options[i].percentage = previousPercentages[i];
              }
            }
            pollVotingStates[pollKey] = false;
          });
        }
        showToast(
          message:
              result['message'] ?? 'Failed to submit vote. Please try again.',
        );
      }
    } catch (e) {
      debugPrint('Error submitting single poll vote: $e');
      if (mounted) {
        setState(() {
          widget.post.isPolledByCurrentUser = previousIsPolled;
          poll.totalVotes = previousTotalVotes;
          for (int i = 0; i < poll.options.length; i++) {
            if (i < previousPercentages.length) {
              poll.options[i].percentage = previousPercentages[i];
            }
          }
          pollVotingStates[pollKey] = false;
        });
      }
      showToast(message: 'An error occurred. Please try again.');
    }
  }

  void _notifyDashboardOfUpdate() {
    try {
      context.findAncestorStateOfType<DashboardState>()?.notifyPostsChanged();
    } catch (e) {
      debugPrint('Could not notify dashboard: $e');
    }
  }

  void _updatePostInDashboard() {
    try {
      context.findAncestorStateOfType<DashboardState>()?.updatePostLocally(
        widget.post,
      );
    } catch (e) {
      debugPrint('Could not update post in dashboard: $e');
    }
  }

  void _refreshHomeFeedSilently() {
    try {
      context.findAncestorStateOfType<DashboardState>()?.fetchHomeFeed(
        showLoader: false,
      );
    } catch (e) {
      debugPrint('Could not refresh home feed: $e');
    }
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

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    final bool hasPolls = widget.post.polls.isNotEmpty;
    if (hasPolls) {
      for (var poll in widget.post.polls) {
        if (poll.totalVotes == 0) {
          int sum = 0;
          for (var option in poll.options) {
            sum += option.originalVoteCount;
          }
          if (sum > 0) {
            poll.totalVotes = sum;
          }
        }
        for (var option in poll.options) {
          option.voteCount = poll.totalVotes;
        }
      }
    }
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final bool isAnonymous = widget.post.polls.any(
      (p) => p.pollType == 'anonymous',
    );

    final String chaseState =
        HomeFeedPostCard.globallyChasedUserStates[widget.post.user.userid] ??
        (widget.post.followingStatus != 'none' ? 'hidden' : 'none');

    final HomeFeedVideo? activeVideo = _effectiveVideo ?? widget.post.video;
    final bool hasImages = widget.post.images.isNotEmpty;
    final bool hasVideo = activeVideo != null && activeVideo.hasVideoContent;
    final bool hasDescription = widget.post.description.trim().isNotEmpty;

    if (!hasPolls && !hasImages && !hasVideo && !hasDescription) {
      return const SizedBox.shrink();
    }

    if (hasPolls && widget.post.polls.any((p) => p.options.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        Container(
          margin: EdgeInsets.only(bottom: 15.h),
          padding: EdgeInsets.only(bottom: 10.h),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: Theme.of(context).colorScheme.outline,
              width: 1,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x06000000), blurRadius: 2),
            ],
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
                        if (isAnonymous) return;
                        final userProvider = Provider.of<UserProvider>(
                          context,
                          listen: false,
                        );
                        if (widget.post.user.userid == userProvider.userId) {
                          final homeScreenState = context
                              .findAncestorStateOfType<HomeScreenState>();
                          if (homeScreenState != null) {
                            homeScreenState.setState(
                              () => homeScreenState.pageIndex = 4,
                            );
                            homeScreenState.bottomNavigationKey.currentState
                                ?.setPage(4);
                          }
                        } else {
                          navigationPush(
                            context,
                            PublicProfileScreen(
                              username: widget.post.user.username,
                            ),
                          );
                        }
                      },
                      child: SizedBox(
                        width: 45,
                        height: 45,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ClipOval(
                              child: (() {
                                final String currentUsername = widget
                                    .post
                                    .user
                                    .username
                                    .trim()
                                    .toLowerCase();
                                if (currentUsername == 'polzet_ai') {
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
                                final String raw =
                                    widget.post.user.profileImage ?? '';
                                return CircleAvatar(
                                  radius: 22.5,
                                  backgroundColor: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary.withOpacity(0.1),
                                  backgroundImage: (() {
                                    if (raw.isEmpty || raw == 'null') {
                                      return AssetImage(
                                            Assets.images.icAvatar.path,
                                          )
                                          as ImageProvider;
                                    }
                                    if (raw == Assets.images.icAvatar.path ||
                                        raw.endsWith('ic_avatar.png')) {
                                      return AssetImage(
                                            Assets.images.icAvatar.path,
                                          )
                                          as ImageProvider;
                                    }
                                    if (raw.startsWith('assets/')) {
                                      return AssetImage(raw) as ImageProvider;
                                    }
                                    if (_profileImageBytes != null) {
                                      return MemoryImage(_profileImageBytes!)
                                          as ImageProvider;
                                    }
                                    if (raw.startsWith('http') ||
                                        raw.startsWith('/') ||
                                        raw.contains('/')) {
                                      final imageUrl = raw.startsWith('http')
                                          ? raw
                                          : (raw.startsWith('/')
                                                ? '${ApiConfig.baseUrlImage}$raw'
                                                : '${ApiConfig.baseUrlImage}/$raw');
                                      return NetworkImage(imageUrl)
                                          as ImageProvider;
                                    }
                                    return AssetImage(
                                          Assets.images.icAvatar.path,
                                        )
                                        as ImageProvider;
                                  })(),
                                  onBackgroundImageError: (_, __) {},
                                );
                              })(),
                            ),
                            if (widget.post.user.username
                                    .trim()
                                    .toLowerCase() ==
                                'polzet_ai')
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
                    ),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  () {
                                    final fn =
                                        widget.post.user.firstName?.trim() ??
                                        '';
                                    final ln =
                                        widget.post.user.lastName?.trim() ?? '';
                                    final fullName = '$fn $ln'.trim();
                                    if (fullName.isNotEmpty) return fullName;
                                    return widget.post.user.username.isNotEmpty
                                        ? widget.post.user.username
                                        : 'Polzet User';
                                  }(),
                                  style: AppTextStyles.sectionHeading.copyWith(
                                    color: txt.title,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (widget.post.user.username
                                          .trim()
                                          .toLowerCase() ==
                                      'polzet_ai' ||
                                  widget.post.user.username
                                          .trim()
                                          .toLowerCase() ==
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
                              Flexible(
                                child: Text(
                                  '@${widget.post.user.username}',
                                  style: AppTextStyles.bodyText.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: txt.body,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '  • ${_timeAgo(DateTime.parse(widget.post.createdAt))}',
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
                    ),
                    if (widget.post.user.username.toLowerCase() ==
                        'polzet_ai') ...[
                      SizedBox(width: 8.w),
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
                              AppLocalizations.of(context)!.aipick,
                              style: AppTextStyles.subText.copyWith(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onBackground,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (chaseState != 'hidden' &&
                        widget.post.user.username != userProvider.username) ...[
                      SizedBox(width: 8.w),
                      GestureDetector(
                        onTap: () async {
                          final userId = widget.post.user.userid;
                          final username = widget.post.user.username;
                          final dashboardState = context
                              .findAncestorStateOfType<DashboardState>();

                          if (chaseState == 'chasing') {
                            // User wants to cancel request / unfriend
                            HomeFeedPostCard.activeChaseTimers[userId]
                                ?.cancel();
                            HomeFeedPostCard.activeChaseTimers.remove(userId);

                            setState(() {
                              HomeFeedPostCard
                                      .globallyChasedUserStates[userId] =
                                  'none';
                            });
                            _notifyDashboardOfUpdate();

                            try {
                              await ApiService().unfriend(userId);
                            } catch (e) {
                              debugPrint('Error unfriending user: $e');
                            }
                          } else {
                            // User wants to Chase
                            HomeFeedPostCard.activeChaseTimers[userId]
                                ?.cancel();

                            setState(() {
                              HomeFeedPostCard
                                      .globallyChasedUserStates[userId] =
                                  'chasing';
                            });
                            _notifyDashboardOfUpdate();

                            // Start a 10-second timer to hide the button
                            HomeFeedPostCard.activeChaseTimers[userId] = Timer(
                              const Duration(seconds: 10),
                              () {
                                HomeFeedPostCard
                                        .globallyChasedUserStates[userId] =
                                    'hidden';
                                HomeFeedPostCard.activeChaseTimers.remove(
                                  userId,
                                );
                                try {
                                  dashboardState?.notifyPostsChanged();
                                } catch (e) {
                                  debugPrint('Could not notify dashboard: $e');
                                }
                              },
                            );

                            try {
                              await ApiService().sendFriendRequest(username);
                            } catch (e) {
                              debugPrint('Error sending friend request: $e');
                              if (HomeFeedPostCard
                                      .globallyChasedUserStates[userId] ==
                                  'chasing') {
                                HomeFeedPostCard.activeChaseTimers[userId]
                                    ?.cancel();
                                HomeFeedPostCard.activeChaseTimers.remove(
                                  userId,
                                );
                                setState(() {
                                  HomeFeedPostCard
                                          .globallyChasedUserStates[userId] =
                                      'none';
                                });
                                _notifyDashboardOfUpdate();
                              }
                            }
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: chaseState == 'chasing'
                                ? Colors.transparent
                                : Theme.of(context).colorScheme.primary,
                            border: chaseState == 'chasing'
                                ? Border.all(
                                    color: isDarkMode
                                        ? Theme.of(context)
                                              .colorScheme
                                              .onPrimary
                                              .withOpacity(0.3)
                                        : Theme.of(context).colorScheme.primary
                                              .withOpacity(0.8),
                                    width: 1,
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                          child: Text(
                            chaseState == 'chasing' ? 'Chasing' : 'Chase',
                            style: AppTextStyles.subText.copyWith(
                              fontSize: 12.5,
                              color: chaseState == 'chasing'
                                  ? (isDarkMode
                                        ? Theme.of(context)
                                              .colorScheme
                                              .onPrimary
                                              .withOpacity(0.7)
                                        : Theme.of(context).colorScheme.primary)
                                  : Colors.white,
                            ),
                          ),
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
                                            color: Colors.black.withOpacity(
                                              0.18,
                                            ),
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
                                          if (hasPolls &&
                                              (widget
                                                      .post
                                                      .isPolledByCurrentUser ||
                                                  widget.post.user.userid ==
                                                      userProvider.userId))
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
                                                  AppLocalizations.of(
                                                    context,
                                                  )!.viewresult,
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
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 9,
                                                  ),
                                              child: Text(
                                                isSaved
                                                    ? AppLocalizations.of(
                                                        context,
                                                      )!.unsavepoll
                                                    : AppLocalizations.of(
                                                        context,
                                                      )!.savepoll,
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
                                                AppLocalizations.of(
                                                  context,
                                                )!.gotoprofile,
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
                                          if (widget.post.user.userid !=
                                              userProvider.userId)
                                            InkWell(
                                              onTap: () => Navigator.pop(
                                                ctx,
                                                'block_user',
                                              ),
                                              child: Container(
                                                width: double.infinity,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 9,
                                                    ),
                                                child: Text(
                                                  isUserBlocked
                                                      ? AppLocalizations.of(
                                                          context,
                                                        )!.unblockuser
                                                      : AppLocalizations.of(
                                                          context,
                                                        )!.blockuser,
                                                  style: AppTextStyles.bodyText
                                                      .copyWith(
                                                        color: isUserBlocked
                                                            ? txt.title
                                                            : Colors.red,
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

                        if (result == 'view_result') {
                          final hasImages = widget.post.polls.any(
                            (p) => _hasImageOptions(p),
                          );
                          if (hasImages) {
                            navigationPush(
                              context,
                              ImageResultScreen(
                                username: widget.post.user.username,
                                postId: widget.post.id.toString(),
                              ),
                            );
                          } else {
                            navigationPush(
                              context,
                              ThingsResultScreen(
                                username: widget.post.user.username,
                                postId: widget.post.id.toString(),
                              ),
                            );
                          }
                        } else if (result == 'save_poll') {
                          _toggleSave();
                        } else if (result == 'go_to_profile') {
                          if (isAnonymous) return;
                          final userProvider = Provider.of<UserProvider>(
                            context,
                            listen: false,
                          );
                          if (widget.post.user.userid == userProvider.userId) {
                            final homeScreenState = context
                                .findAncestorStateOfType<HomeScreenState>();
                            if (homeScreenState != null) {
                              homeScreenState.setState(
                                () => homeScreenState.pageIndex = 4,
                              );
                              homeScreenState.bottomNavigationKey.currentState
                                  ?.setPage(4);
                            }
                          } else {
                            navigationPush(
                              context,
                              PublicProfileScreen(
                                username: widget.post.user.username,
                              ),
                            );
                          }
                        } else if (result == 'block_user') {
                          _showBlockUserConfirmationDialog();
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

              if (widget.post.inspiredByPost != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 6.h),
                  child: _buildInspiredPostBadge(
                    context,
                    widget.post.inspiredByPost!,
                  ),
                ),

              if (hasPolls)
                ..._buildPollContent()
              else if (hasImages || hasVideo || hasDescription)
                Padding(
                  padding: EdgeInsets.fromLTRB(10.w, 5.h, 10.w, 10.h),
                  child: _buildImagePostSection(context, widget.post),
                ),

              /*──── Actions ────*/
              Padding(
                padding: EdgeInsets.fromLTRB(10.w, 5, 10.w, 0.h),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _toggleLike,
                      child: Row(
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, animation) =>
                                ScaleTransition(scale: animation, child: child),
                            child: isLike
                                ? AppIcons.filledHeart(
                                    key: const ValueKey('filled'),
                                  )
                                : AppIcons.outlineHeart(
                                    key: const ValueKey('outline'),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            likesCount > 0
                                ? LikeService.getLikesCountText(likesCount)
                                : '',
                            style: AppTextStyles.subText.copyWith(
                              color: txt.body,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _showCommentsBottomSheet(widget.post.id),
                      child: Row(
                        children: [
                          AppIcons.commnetBox(),
                          const SizedBox(width: 8),
                          Text(
                            commentsCount > 0 ? '$commentsCount' : '',
                            style: AppTextStyles.subText.copyWith(
                              color: txt.body,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => ShareService.sharePost(
                        widget.post,
                        context: context,
                        onShareSuccess: (newCount) {
                          if (mounted) {
                            setState(() {
                              sharesCount = newCount;
                            });
                          }
                        },
                      ),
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
                          const SizedBox(width: 2)
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        final userProvider =
                            Provider.of<UserProvider>(context, listen: false);
                        final currentUsername =
                            userProvider.username?.trim() ?? '';
                        final currentUserId =
                            userProvider.userId?.toString().trim() ?? '';
                        final postUsername = widget.post.user.username.trim();
                        final postUserId =
                            widget.post.user.userid.toString().trim();

                        final bool isOwnPost = (currentUsername.isNotEmpty &&
                                postUsername.toLowerCase() ==
                                    currentUsername.toLowerCase()) ||
                            (currentUserId.isNotEmpty &&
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
                            inspiredData: InspiredPollData.fromPost(
                              widget.post,
                            ),
                            inspiredPostId: widget.post.id,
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
                          if (widget.post.inspiredCount > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              '${widget.post.inspiredCount}',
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
                      onTap: _toggleSave,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: isSaved
                            ? AppIcons.filledSave(
                                key: const ValueKey('saved_filled'),
                                color: Theme.of(context).colorScheme.onPrimary,
                              )
                            : AppIcons.outlineSave(
                                key: const ValueKey('saved_outline'),
                              ),
                      ),
                    ),
                  ],
                ),
              ),

              viewLikes.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: EdgeInsets.fromLTRB(10.w, 3.h, 10.w, 0),
                      child: GestureDetector(
                        onTap: _showLikedUsersBottomSheet,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            LikeUtils.buildLikeAvatarsStack(
                              context,
                              viewLikes,
                              avatarSize: 15,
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
                    ),
            ],
          ),
        ),
      ],
    );
  }

  String _resolveVideoFollowingStatus(HomeFeedPost post) {
    final direct = post.followingStatus.trim();
    final String serverStatus =
        (direct.isNotEmpty && direct.toLowerCase() != 'none')
        ? direct
        : (post.user.isChasing && post.user.isFollowing
              ? 'both'
              : (post.user.isChasing
                    ? 'following'
                    : (post.user.isFollowing ? 'follower' : direct)));

    final override =
        HomeFeedPostCard.globallyChasedUserStates[post.user.userid];
    if (override == 'chasing') {
      return (serverStatus == 'follower' || serverStatus == 'followers')
          ? 'both'
          : 'following';
    }
    if (override == 'none') {
      return (serverStatus == 'both' ||
              serverStatus == 'follower' ||
              serverStatus == 'followers')
          ? 'follower'
          : 'none';
    }
    if (override == 'hidden') {
      if (serverStatus.isNotEmpty && serverStatus.toLowerCase() != 'none') {
        return serverStatus;
      }
      return 'following';
    }
    return serverStatus;
  }

  Widget _buildPostVideoPlayer(HomeFeedPost post, HomeFeedVideo activeVideo) {
    return PostVideoPlayer(
      video: activeVideo,
      postId: post.id,
      userId: post.user.userid,
      username: post.user.username,
      displayName: () {
        final fn = post.user.firstName?.trim() ?? '';
        final ln = post.user.lastName?.trim() ?? '';
        final full = '$fn $ln'.trim();
        return full.isNotEmpty ? full : post.user.username;
      }(),
      userProfileImage: post.user.profileImage,
      description: post.description,
      followingStatus: _resolveVideoFollowingStatus(post),
      initialIsLiked: isLike,
      initialLikesCount: likesCount,
      initialCommentsCount: commentsCount,
      initialSharesCount: sharesCount,
      initialInspiredCount: post.inspiredCount,
      initialIsSaved: isSaved,
      fitFeedResolution: true,
      onFollowStatusChanged: (newStatus) {
        final isNowChasing =
            newStatus == 'following' ||
            newStatus == 'both' ||
            newStatus == 'requested';
        HomeFeedPostCard.globallyChasedUserStates[post.user.userid] =
            isNowChasing ? 'chasing' : 'none';
        _notifyDashboardOfUpdate();
      },
      onLikeChanged: (newIsLiked, newLikesCount) {
        if (!mounted) return;
        setState(() {
          isLike = newIsLiked;
          likesCount = newLikesCount;
        });
        if (newLikesCount > 0) {
          _fetchLikedUsersSilently(force: true);
        } else {
          setState(() {
            viewLikes = [];
          });
        }
      },
      onCommentsCountChanged: (newCount) {
        if (!mounted) return;
        setState(() {
          commentsCount = newCount;
        });
      },
      onSaveChanged: (newIsSaved) {
        if (!mounted) return;
        setState(() {
          isSaved = newIsSaved;
          widget.post.isSaved = newIsSaved;
        });
      },
    );
  }

  Widget _buildPollVideoBlock(
    HomeFeedPost post, {
    bool showVideo = true,
    bool addTopSpaceIfNoHeader = false,
  }) {
    final activeVideo = _activeVideoForPost(post);
    if (!showVideo || activeVideo == null || !activeVideo.hasVideoContent) {
      return const SizedBox.shrink();
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Padding(
        padding: EdgeInsets.only(
          top: addTopSpaceIfNoHeader ? 5.h : 0,
          bottom: 12,
        ),
        child: _buildPostVideoPlayer(post, activeVideo),
      ),
    );
  }

  HomeFeedVideo? _activeVideoForPost(HomeFeedPost post) {
    return _effectiveVideo ?? post.video;
  }

  bool _hasVideoForPost(HomeFeedPost post) {
    final activeVideo = _activeVideoForPost(post);
    return activeVideo != null && activeVideo.hasVideoContent;
  }

  Widget _buildImagePostSection(BuildContext context, HomeFeedPost post) {
    final txt = AppTextColors.of(context);
    final HomeFeedVideo? activeVideo = _effectiveVideo ?? post.video;
    final hasImages = post.images.isNotEmpty;
    final hasVideo = activeVideo != null && activeVideo.hasVideoContent;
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
        if (hasImages) ...[PostImagesCarousel(images: post.images)],
        if (hasImages && hasVideo) SizedBox(height: 8.h),
        if (hasVideo) ...[
          _buildPostVideoPlayer(post, activeVideo),
        ],
      ],
    );
  }

  List<Widget> _buildPollContent() {
    final txt = AppTextColors.of(context);
    final List<Widget> widgets = [];
    for (int i = 0; i < widget.post.polls.length; i++) {
      final poll = widget.post.polls[i];
      final showVideo = i == 0;
      if (poll.pollType == 'battle') {
        widgets.add(
          _buildBattlePollSection(
            context,
            poll,
            widget.post,
            showVideo: showVideo,
          ),
        );
      } else if (poll.pollType == 'hot_take') {
        widgets.add(
          _buildHotTakePollSection(
            context,
            poll,
            widget.post,
            showVideo: showVideo,
          ),
        );
      } else if (poll.pollType == 'this_or_that') {
        widgets.add(
          _buildThisOrThatPollSection(
            context,
            poll,
            widget.post,
            showVideo: showVideo,
          ),
        );
      } else if (poll.pollType == 'anonymous' &&
          _hasImageOptions(poll) &&
          _hasTextOptions(poll)) {
        widgets.add(
          _buildAnonymousImageTextPollSection(
            context,
            poll,
            widget.post,
            showVideo: showVideo,
          ),
        );
      } else if (_hasImageOptions(poll)) {
        final images = _getPollImages(poll);
        if (images.isNotEmpty) {
          if (poll.vottingType == 'single_choice') {
            widgets.add(
              _buildSingleChoiceImagePollSection(
                context,
                poll,
                widget.post,
                showVideo: showVideo,
              ),
            );
          } else {
            widgets.add(
              Padding(
                padding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (poll.question.isNotEmpty) ...[
                      SizedBox(height: 5.h),
                      _buildQuestionRow(context, poll, txt),
                    ],
                    if (widget.post.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: _buildDescriptionWithHashtags(
                          context,
                          widget.post.description,
                          txt,
                        ),
                      ),
                    _buildPollVideoBlock(
                      widget.post,
                      showVideo: showVideo,
                      addTopSpaceIfNoHeader:
                          poll.question.isEmpty && widget.post.description.isEmpty,
                    ),
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      height: 165.h,
                      width: double.infinity,
                      child: _buildImagesStack(images, widget.post, poll),
                    ),
                    SizedBox(height: 5.h),
                  ],
                ),
              ),
            );
          }
        } else if (showVideo && _hasVideoForPost(widget.post)) {
          widgets.add(
            Padding(
              padding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 0),
              child: _buildPollVideoBlock(
                widget.post,
                showVideo: true,
                addTopSpaceIfNoHeader: true,
              ),
            ),
          );
        }
      } else if (_hasTextOptions(poll)) {
        widgets.add(
          _buildTextPollSection(
            context,
            poll,
            widget.post,
            showVideo: showVideo,
          ),
        );
      } else if (showVideo && _hasVideoForPost(widget.post)) {
        widgets.add(
          Padding(
            padding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 0),
            child: _buildPollVideoBlock(
              widget.post,
              showVideo: true,
              addTopSpaceIfNoHeader: true,
            ),
          ),
        );
      }
    }
    return widgets;
  }

  Widget _buildQuestionRow(
    BuildContext context,
    HomeFeedPoll poll,
    AppTextColors txt, {
    VoidCallback? onVotesTap,
  }) {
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
        if (poll.totalVotes > 0) ...[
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

  Widget _buildInspiredPostBadge(
    BuildContext context,
    InspiredByPost inspiredByPost,
  ) {
    final txt = AppTextColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final backgroundColor = isDark
        ? const Color(0xFF1E1517)
        : const Color(0x0D9B3046);
    final borderColor = isDark
        ? const Color(0xFF382328)
        : const Color(0xFFF3E4E7);
    final textColor = isDark
        ? const Color(0xFFDCDCDC)
        : const Color(0xFF222222);

    final rawUsername = inspiredByPost.author.username.trim();
    final cleanUsername = rawUsername.startsWith('@')
        ? rawUsername.substring(1).trim()
        : rawUsername;
    final displayUsername = cleanUsername.isNotEmpty ? cleanUsername : 'user';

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
                    TextSpan(text: ' ${AppLocalizations.of(context)!.polllowercase}'),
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

  Widget _buildDescriptionWithHashtags(
    BuildContext context,
    String description,
    AppTextColors txt,
  ) {
    final cleaned = description
        .replaceAll(RegExp(r'\s*\[inspired_by:[^\]]+\]'), '')
        .trim();
    if (cleaned.isEmpty) return const SizedBox.shrink();
    return _ExpandableDescriptionWithHashtags(description: cleaned, txt: txt);
  }

  Widget _buildAnonymousImageTextPollSection(
    BuildContext context,
    HomeFeedPoll poll,
    HomeFeedPost post, {
    bool showVideo = true,
  }) {
    final txt = AppTextColors.of(context);
    final validOptions = poll.options
        .where((o) => o.image != null && o.text != null && o.text!.isNotEmpty)
        .toList();

    if (validOptions.isEmpty) return const SizedBox.shrink();

    final hasUserPolled = post.isPolledByCurrentUser;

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
                  poll,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[1],
                  1,
                  hasUserPolled,
                  poll,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[2],
                  2,
                  hasUserPolled,
                  poll,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAnonymousOptionCard(
                  context,
                  validOptions[3],
                  3,
                  hasUserPolled,
                  poll,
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
              poll,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildAnonymousOptionCard(
              context,
              validOptions[1],
              1,
              hasUserPolled,
              poll,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildAnonymousOptionCard(
              context,
              validOptions[2],
              2,
              hasUserPolled,
              poll,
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
                poll,
              ),
            ),
          );
        }),
      );
    }

    return GestureDetector(
      onTap: () => _showAllImagesGrid(_getPollImages(poll), post, poll),
      child: Padding(
        padding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 0),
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
              showVideo: showVideo,
              addTopSpaceIfNoHeader:
                  poll.question.isEmpty && post.description.isEmpty,
            ),
            optionsWidget,
            SizedBox(height: 5.h),
          ],
        ),
      ),
    );
  }

  Widget _buildAnonymousOptionCard(
    BuildContext context,
    HomeFeedPollOption option,
    int index,
    bool hasUserPolled,
    HomeFeedPoll poll,
  ) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    Widget imageWidget = const SizedBox.shrink();
    if (option.image != null) {
      imageWidget = AppCachedNetworkImage(
        imageUrl: option.image!.resolvedUrl(ApiConfig.baseUrlImage),
        fit: BoxFit.cover,
      );
    }

    return SizedBox(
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
                        _getPercentageText(poll, option),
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

  Widget _buildSingleChoiceImageOptionCard(
    BuildContext context,
    HomeFeedPollOption option,
    int index,
    HomeFeedPoll poll,
    bool hasUserPolled,
  ) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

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
              navigationPush(
                context,
                ImageResultScreen(
                  username: widget.post.user.username,
                  postId: widget.post.id.toString(),
                ),
              );
            }
          : () {
              if (poll.vottingType == 'single_choice') {
                _submitSinglePollVote(poll, option.id);
              } else {
                final pollKey = poll.id.toString();
                setState(() {
                  selectedOptions[pollKey] = [index];
                });
                _submitPollVotes(poll);
              }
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
                        Text(
                          _getPercentageText(poll, option),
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

  Widget _buildSingleChoiceImagePollSection(
    BuildContext context,
    HomeFeedPoll poll,
    HomeFeedPost post, {
    bool showVideo = true,
  }) {
    final txt = AppTextColors.of(context);
    final validOptions = poll.options.where((o) => o.image != null).toList();
    if (validOptions.isEmpty) return const SizedBox.shrink();

    final hasUserPolled = post.isPolledByCurrentUser;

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
                hasUserPolled,
              ),
            ),
          );
        }),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(10.w, 0, 10.w, 0),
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
            showVideo: showVideo,
            addTopSpaceIfNoHeader:
                poll.question.isEmpty && post.description.isEmpty,
          ),
          optionsWidget,
          SizedBox(height: 5.h),
        ],
      ),
    );
  }

  Widget _buildImagesStack(
    List<PollOptionImage> images,
    HomeFeedPost post,
    HomeFeedPoll poll,
  ) {
    final txt = AppTextColors.of(context);
    final displayImages = images.take(4).toList();
    final n = displayImages.length;
    final hasUserPolled = post.isPolledByCurrentUser;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        final cardWidth = n == 1 ? w : w * 0.55;
        final spacing = n > 1 ? (w - cardWidth) / (n - 1) : 0.0;

        return GestureDetector(
          onTap: () => _showAllImagesGrid(images, post, poll),
          child: SizedBox(
            height: h,
            width: w,
            child: Stack(
              children: displayImages
                  .asMap()
                  .entries
                  .map<Widget>((entry) {
                    final i = entry.key;
                    final img = entry.value;

                    Widget imageWidget = Image.network(
                      img.resolvedUrl(ApiConfig.baseUrlImage),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withOpacity(0.4),
                          size: 30,
                        ),
                      ),
                      loadingBuilder: (_, child, progress) {
                        if (progress == null) return child;
                        return Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            value: progress.expectedTotalBytes != null
                                ? progress.cumulativeBytesLoaded /
                                      progress.expectedTotalBytes!
                                : null,
                          ),
                        );
                      },
                    );

                    if (i > 0) {
                      imageWidget = ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 2.0, sigmaY: 2.0),
                        child: imageWidget,
                      );
                    }

                    return Positioned(
                      left: i * spacing,
                      top: 0,
                      bottom: 0,
                      width: cardWidth,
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
                              if (hasUserPolled)
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    height: 28,
                                    width: 28,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                    child: Center(
                                      child: Text(
                                        '${i + 1}',
                                        style: AppTextStyles.subText.copyWith(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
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
    HomeFeedPoll poll,
    HomeFeedPost post, {
    bool showVideo = true,
  }) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final option1 = poll.options.isNotEmpty ? poll.options[0].text ?? '' : '';
    final option2 = poll.options.length > 1 ? poll.options[1].text ?? '' : '';

    final double pct1 = poll.options.isNotEmpty
        ? poll.options[0].percentage
        : 0.0;
    final double pct2 = poll.options.length > 1
        ? poll.options[1].percentage
        : 0.0;

    final hasImages = _hasImageOptions(poll);

    return GestureDetector(
      onTap: () {
        if (post.isPolledByCurrentUser) {
          if (hasImages) {
            navigationPush(
              context,
              ImageResultScreen(
                username: post.user.username,
                postId: post.id.toString(),
              ),
            );
          } else {
            navigationPush(
              context,
              ThingsResultScreen(
                username: post.user.username,
                postId: post.id.toString(),
              ),
            );
          }
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
              showVideo: showVideo,
              addTopSpaceIfNoHeader:
                  poll.question.isEmpty && post.description.isEmpty,
            ),
            if (hasImages) ...[
              GestureDetector(
                onTap: post.isPolledByCurrentUser ? null : () {},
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
                              onTap: post.isPolledByCurrentUser
                                  ? null
                                  : () {
                                      final optionId = poll.options.isNotEmpty
                                          ? poll.options[0].id
                                          : null;
                                      if (optionId != null) {
                                        _submitSinglePollVote(poll, optionId);
                                      }
                                    },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary.withOpacity(0.10),
                                  border: Border.all(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.outline,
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
                                      if (poll.options.isNotEmpty &&
                                          poll.options[0].image != null)
                                        AppCachedNetworkImage(
                                          imageUrl: poll.options[0].image!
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
                                      if (post.isPolledByCurrentUser)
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
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                              ),
                                              Text(
                                                _getPercentageTextForValue(
                                                  poll,
                                                  pct1,
                                                ),
                                                textAlign: TextAlign.center,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700,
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
                              onTap: post.isPolledByCurrentUser
                                  ? null
                                  : () {
                                      final optionId = poll.options.length > 1
                                          ? poll.options[1].id
                                          : null;
                                      if (optionId != null) {
                                        _submitSinglePollVote(poll, optionId);
                                      }
                                    },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary.withOpacity(0.10),
                                  border: Border.all(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.outline,
                                    width: 1.2,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.card,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.card - 1.2,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (poll.options.length > 1 &&
                                          poll.options[1].image != null)
                                        AppCachedNetworkImage(
                                          imageUrl: poll.options[1].image!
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
                                      if (post.isPolledByCurrentUser)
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
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                              ),
                                              Text(
                                                _getPercentageTextForValue(
                                                  poll,
                                                  pct2,
                                                ),
                                                textAlign: TextAlign.center,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700,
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
                                  : const [
                                      Color(0xFF111111),
                                      Color(0xFF2C2C2C),
                                    ],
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
                height: post.isPolledByCurrentUser ? 70 : 50,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: post.isPolledByCurrentUser
                                ? null
                                : () {
                                    final optionId = poll.options.isNotEmpty
                                        ? poll.options[0].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(poll, optionId);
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
                                    style: AppTextStyles.sectionHeading
                                        .copyWith(
                                          color: isDarkMode
                                              ? Colors.white
                                              : const Color(0xFF1F2937),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  if (post.isPolledByCurrentUser) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      _getPercentageTextForValue(poll, pct1),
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
                            onTap: post.isPolledByCurrentUser
                                ? null
                                : () {
                                    final optionId = poll.options.length > 1
                                        ? poll.options[1].id
                                        : null;
                                    if (optionId != null) {
                                      _submitSinglePollVote(poll, optionId);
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
                                    style: AppTextStyles.sectionHeading
                                        .copyWith(
                                          color: isDarkMode
                                              ? Colors.white
                                              : const Color(0xFF1F2937),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  if (post.isPolledByCurrentUser) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      _getPercentageTextForValue(poll, pct2),
                                      style: AppTextStyles.bodyText.copyWith(
                                        color: isDarkMode
                                            ? Colors.white70
                                            : const Color(0xFF4B5563),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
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
                      top: (post.isPolledByCurrentUser ? 35 : 25) - 16.h,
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
                                  : const [
                                      Color(0xFF111111),
                                      Color(0xFF2C2C2C),
                                    ],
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
      ),
    );
  }

  Widget _buildHotTakePollSection(
    BuildContext context,
    HomeFeedPoll poll,
    HomeFeedPost post, {
    bool showVideo = true,
  }) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final double pct1 = poll.options.isNotEmpty
        ? poll.options[0].percentage
        : 0.0;
    final double pct2 = poll.options.length > 1
        ? poll.options[1].percentage
        : 0.0;

    final firstImage = poll.options.any((o) => o.image != null)
        ? poll.options.firstWhere((o) => o.image != null).image
        : (post.images.isNotEmpty ? post.images.first : null);

    return GestureDetector(
      onTap: () {
        // Do not open ThingsResultScreen
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
                    postId: post.id.toString(),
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
              showVideo: showVideo,
              addTopSpaceIfNoHeader:
                  poll.question.isEmpty && post.description.isEmpty,
            ),
            if (firstImage != null) ...[
              GestureDetector(
                onTap: () {},
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  height: 165.h,
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    child: AppCachedNetworkImage(
                      imageUrl: firstImage.resolvedUrl(ApiConfig.baseUrlImage),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ],
            SizedBox(
              height: 50,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        if (!post.isPolledByCurrentUser) {
                          final optionId = poll.options.isNotEmpty
                              ? poll.options[0].id
                              : null;
                          if (optionId != null) {
                            _submitSinglePollVote(poll, optionId);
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
                          borderRadius: BorderRadius.circular(AppRadius.card),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10.r),
                          child: Stack(
                            children: [
                              if (post.isPolledByCurrentUser)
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
                                        post.isPolledByCurrentUser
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
                                        style: AppTextStyles.sectionHeading
                                            .copyWith(
                                              color: isDarkMode
                                                  ? const Color(0xFF10B981)
                                                  : const Color(0xFF059669),
                                              fontSize: 14,
                                              fontWeight: FontWeight.w400,
                                            ),
                                      ),
                                      if (post.isPolledByCurrentUser) ...[
                                        const Spacer(),
                                        Text(
                                          _getPercentageTextForValue(
                                            poll,
                                            pct1,
                                          ),
                                          style: AppTextStyles.sectionHeading
                                              .copyWith(
                                                color: isDarkMode
                                                    ? const Color(0xFF10B981)
                                                    : const Color(0xFF059669),
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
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
                  SizedBox(width: 10.w),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        if (!post.isPolledByCurrentUser) {
                          final optionId = poll.options.length > 1
                              ? poll.options[1].id
                              : null;
                          if (optionId != null) {
                            _submitSinglePollVote(poll, optionId);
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
                                ? const Color(0xFFCB5B5B).withOpacity(0.5)
                                : Colors.transparent,
                            width: 1,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.card),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          child: Stack(
                            children: [
                              if (post.isPolledByCurrentUser)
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
                                        post.isPolledByCurrentUser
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
                                        style: AppTextStyles.sectionHeading
                                            .copyWith(
                                              color: isDarkMode
                                                  ? const Color(0xFFE53E3E)
                                                  : const Color(0xFFC81E1E),
                                              fontSize: 14,
                                              fontWeight: FontWeight.w400,
                                            ),
                                      ),
                                      if (post.isPolledByCurrentUser) ...[
                                        const Spacer(),
                                        Text(
                                          _getPercentageTextForValue(
                                            poll,
                                            pct2,
                                          ),
                                          style: AppTextStyles.sectionHeading
                                              .copyWith(
                                                color: isDarkMode
                                                    ? const Color(0xFFE53E3E)
                                                    : const Color(0xFFC81E1E),
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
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
            const SizedBox(height: 5),
          ],
        ),
      ),
    );
  }

  Widget _buildBattlePollSection(
    BuildContext context,
    HomeFeedPoll poll,
    HomeFeedPost post, {
    bool showVideo = true,
  }) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final option1 = poll.options.isNotEmpty ? poll.options[0].text ?? '' : '';
    final option2 = poll.options.length > 1 ? poll.options[1].text ?? '' : '';

    final double pct1 = poll.options.isNotEmpty
        ? poll.options[0].percentage
        : 0.0;
    final double pct2 = poll.options.length > 1
        ? poll.options[1].percentage
        : 0.0;

    final hasImages = _hasImageOptions(poll);

    return GestureDetector(
      onTap: () {
        if (post.isPolledByCurrentUser) {
          if (hasImages) {
            navigationPush(
              context,
              ImageResultScreen(
                username: post.user.username,
                postId: post.id.toString(),
              ),
            );
          } else {
            navigationPush(
              context,
              ThingsResultScreen(
                username: post.user.username,
                postId: post.id.toString(),
              ),
            );
          }
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
              showVideo: showVideo,
              addTopSpaceIfNoHeader:
                  poll.question.isEmpty && post.description.isEmpty,
            ),
            if (hasImages) ...[
              GestureDetector(
                onTap: post.isPolledByCurrentUser ? null : () {},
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
                              onTap: post.isPolledByCurrentUser
                                  ? null
                                  : () {
                                      final optionId = poll.options.isNotEmpty
                                          ? poll.options[0].id
                                          : null;
                                      if (optionId != null) {
                                        _submitSinglePollVote(poll, optionId);
                                      }
                                    },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary.withOpacity(0.10),
                                  border: Border.all(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.outline,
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
                                      if (poll.options.isNotEmpty &&
                                          poll.options[0].image != null)
                                        AppCachedNetworkImage(
                                          imageUrl: poll.options[0].image!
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
                                      if (post.isPolledByCurrentUser)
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
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                              ),
                                              Text(
                                                _getPercentageTextForValue(
                                                  poll,
                                                  pct1,
                                                ),
                                                textAlign: TextAlign.center,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700,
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
                              onTap: post.isPolledByCurrentUser
                                  ? null
                                  : () {
                                      final optionId = poll.options.length > 1
                                          ? poll.options[1].id
                                          : null;
                                      if (optionId != null) {
                                        _submitSinglePollVote(poll, optionId);
                                      }
                                    },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary.withOpacity(0.10),
                                  border: Border.all(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.outline,
                                    width: 1.2,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.card,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.card - 1.2,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (poll.options.length > 1 &&
                                          poll.options[1].image != null)
                                        AppCachedNetworkImage(
                                          imageUrl: poll.options[1].image!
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
                                      if (post.isPolledByCurrentUser)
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
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                              ),
                                              Text(
                                                _getPercentageTextForValue(
                                                  poll,
                                                  pct2,
                                                ),
                                                textAlign: TextAlign.center,
                                                style: AppTextStyles.bodyText
                                                    .copyWith(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700,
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
                                  : const [
                                      Color(0xFF111111),
                                      Color(0xFF2C2C2C),
                                    ],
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
                height: post.isPolledByCurrentUser ? 70 : 60,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              if (!post.isPolledByCurrentUser) {
                                final optionId = poll.options.isNotEmpty
                                    ? poll.options[0].id
                                    : null;
                                if (optionId != null) {
                                  _submitSinglePollVote(poll, optionId);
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
                                  if (post.isPolledByCurrentUser) ...[
                                    Text(
                                      _getPercentageTextForValue(poll, pct1),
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
                                    style: AppTextStyles.sectionHeading
                                        .copyWith(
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
                              if (!post.isPolledByCurrentUser) {
                                final optionId = poll.options.length > 1
                                    ? poll.options[1].id
                                    : null;
                                if (optionId != null) {
                                  _submitSinglePollVote(poll, optionId);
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
                                  if (post.isPolledByCurrentUser) ...[
                                    SizedBox(height: 4.h),
                                    Text(
                                      _getPercentageTextForValue(poll, pct2),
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
                                    style: AppTextStyles.sectionHeading
                                        .copyWith(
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
                                ? const [
                                    Color(0xFFFFFFFF), // 0%
                                    Color(0xFFFCFCFC), // 100%
                                  ]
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
            const SizedBox(height: 5),
          ],
        ),
      ),
    );
  }

  Widget _buildTextPollSection(
    BuildContext context,
    HomeFeedPoll poll,
    HomeFeedPost post, {
    bool showVideo = true,
  }) {
    final txt = AppTextColors.of(context);
    final validOptions = poll.options
        .where((o) => o.text != null && o.text!.isNotEmpty)
        .toList();
    if (validOptions.isEmpty) return const SizedBox.shrink();

    final hasUserPolled = post.isPolledByCurrentUser;
    final isSingleChoice = poll.vottingType == 'single_choice';
    final hasPostImage =
        post.images.isNotEmpty && post.images.first.url.isNotEmpty;
    final PollOptionImage? postImage = hasPostImage ? post.images.first : null;

    return GestureDetector(
      onTap: () {
        if (post.isPolledByCurrentUser) {
          navigationPush(
            context,
            ThingsResultScreen(
              username: post.user.username,
              postId: post.id.toString(),
            ),
          );
        } else if (!isSingleChoice) {
          navigationPush(
            context,
            HomefeedThingsRanking(post: post, user: post.user, poll: poll),
          ).then((result) {
            if (result == true) setState(() {});
          });
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
                    postId: post.id.toString(),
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
              showVideo: showVideo,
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

            ...poll.options.asMap().entries.map((entry) {
              if (entry.value.text == null || entry.value.text!.isEmpty) {
                return const SizedBox.shrink();
              }
              final optionIndex = entry.key;
              final option = entry.value;

              return GestureDetector(
                onTap: hasUserPolled
                    ? () {
                        navigationPush(
                          context,
                          ThingsResultScreen(
                            username: post.user.username,
                            postId: post.id.toString(),
                          ),
                        );
                      }
                    : (isSingleChoice
                          ? () {
                              _submitSinglePollVote(poll, option.id);
                            }
                          : () {
                              navigationPush(
                                context,
                                HomefeedThingsRanking(
                                  post: post,
                                  user: post.user,
                                  poll: poll,
                                ),
                              ).then((result) {
                                if (result == true) setState(() {});
                              });
                            }),
                child: _buildPollOption(
                  option,
                  context,
                  optionIndex,
                  poll,
                  showPercentage: hasUserPolled,
                ),
              );
            }),
            // if (hasUserPolled)
            //   Row(
            //     mainAxisAlignment: MainAxisAlignment.end,
            //     children: [
            //       GestureDetector(
            //         onTap: () => _showThingsPostVotersBottomSheet(poll),
            //         child: Text(
            //           'View votes',
            //           style: AppTextStyles.subText.copyWith(
            //             color: Theme.of(context).colorScheme.primary,
            //             fontWeight: FontWeight.w700,
            //           ),
            //         ),
            //       ),
            //     ],
            //   ),
          ],
        ),
      ),
    );
  }

  Widget _buildPollOption(
    HomeFeedPollOption option,
    BuildContext context,
    int optionIndex,
    HomeFeedPoll poll, {
    bool showPercentage = false,
  }) {
    final txt = AppTextColors.of(context);
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final double cachedPct = _cachedPercentages[option.id] ?? 0.0;
    final int pctRounded = cachedPct.round();

    final bool alreadyAnimated = _animationDone[option.id] ?? false;
    final double tweenBegin = alreadyAnimated ? cachedPct / 100 : 0.0;
    final int intTweenBegin = alreadyAnimated ? pctRounded : 0;

    final hasUserPolled = widget.post.isPolledByCurrentUser;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      margin: EdgeInsets.only(
        bottom: 10.h,
      ), // padding: const EdgeInsets.symmetric(vertical: 6),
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
            if (hasUserPolled)
              poll.vottingType == 'single_choice'
                  ? Text(
                      _getPercentageText(poll, option),
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    )
                  : Container(
                      height: 28,
                      width: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      child: Center(
                        child: Text(
                          '${optionIndex + 1}',
                          style: AppTextStyles.subText.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
          ],
        ),
      ),
    );
  }
}

class _ExpandableDescriptionWithHashtags extends StatefulWidget {
  final String description;
  final AppTextColors txt;

  const _ExpandableDescriptionWithHashtags({
    required this.description,
    required this.txt,
  });

  @override
  State<_ExpandableDescriptionWithHashtags> createState() =>
      _ExpandableDescriptionWithHashtagsState();
}

class _ExpandableDescriptionWithHashtagsState
    extends State<_ExpandableDescriptionWithHashtags> {
  bool _isExpanded = false;

  @override
  void didUpdateWidget(covariant _ExpandableDescriptionWithHashtags oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.description != widget.description) {
      _isExpanded = false;
    }
  }

  InlineSpan _buildTextSpan(BuildContext context) {
    if (!widget.description.contains('#')) {
      return TextSpan(
        text: widget.description,
        style: AppTextStyles.bodyText.copyWith(
          color: widget.txt.body,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
      );
    }

    final RegExp exp = RegExp(r'(#[a-zA-Z0-9_]+)');
    final List<TextSpan> spans = [];
    bool isFirstHashtag = true;

    widget.description.splitMapJoin(
      exp,
      onMatch: (Match match) {
        if (isFirstHashtag) {
          isFirstHashtag = false;
        }
        spans.add(
          TextSpan(
            text: match.group(0),
            style: AppTextStyles.bodyText.copyWith(
              color: Theme.of(context).colorScheme.onPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
        return '';
      },
      onNonMatch: (String text) {
        if (text.isNotEmpty) {
          String formattedText = text;
          if (isFirstHashtag) {
            if (formattedText.trim().isNotEmpty) {
              if (!formattedText.endsWith('\n')) {
                formattedText = '${formattedText.trimRight()}\n';
              }
            } else {
              formattedText = '';
            }
          }
          if (formattedText.isNotEmpty) {
            spans.add(
              TextSpan(
                text: formattedText,
                style: AppTextStyles.bodyText.copyWith(
                  color: widget.txt.body,
                  fontSize: 14.3,
                  fontWeight: FontWeight.w400,
                ),
              ),
            );
          }
        }
        return '';
      },
    );

    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final textSpan = _buildTextSpan(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final textPainter = TextPainter(
          text: textSpan,
          maxLines: 2,
          textDirection: Directionality.of(context),
        );
        textPainter.layout(maxWidth: constraints.maxWidth);

        final bool exceedsMaxLines = textPainter.didExceedMaxLines;

        if (!exceedsMaxLines) {
          return RichText(text: textSpan);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              child: RichText(
                text: textSpan,
                maxLines: _isExpanded ? null : 2,
                overflow: _isExpanded
                    ? TextOverflow.clip
                    : TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  _isExpanded ? 'Read less' : 'Read more',
                  style: AppTextStyles.bodyText.copyWith(
                    color: Theme.of(context).colorScheme.onPrimary,
                    fontSize: 12.7,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
