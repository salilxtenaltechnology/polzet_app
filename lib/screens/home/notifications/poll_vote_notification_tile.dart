// ignore_for_file: deprecated_member_use
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:polzet_app/screens/home/search/posts/single_post_details.dart';
import '../home feed/rank/result/image/image_result_screen.dart';
import '../home feed/rank/result/things/things_result_screen.dart';
import 'package:provider/provider.dart';
import 'package:polzet_app/gen/assets.gen.dart';

import '../../../api/api_config.dart';
import '../../../api/api_service.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/themes/app_text_colors.dart';
import '../../../core/themes/app_text_styles.dart';
import '../../../mixin/utility_mixins.dart';
import '../../../models/notifications/notification_model.dart';
import '../../../models/posts/single_post_model.dart';
import '../../../provider/user_provider.dart';
import '../../../widgets/loader.dart';

class PollVoteNotificationTile extends StatefulWidget {
  final NotificationItem notification;
  final VoidCallback onTap;
  final String timeAgo;
  final Uint8List? Function(String?) getUserImage;

  const PollVoteNotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
    required this.timeAgo,
    required this.getUserImage,
  });

  @override
  State<PollVoteNotificationTile> createState() =>
      _PollVoteNotificationTileState();
}

class _PollVoteNotificationTileState extends State<PollVoteNotificationTile>
    with UtilityMixin {
  static final Map<dynamic, SinglePostModel> _cache = {};
  static final Set<dynamic> _fetching = {};

  bool _isExpanded = false;
  bool _fetchFailed = false;

  // ── Convenience getters ────────────────────────────────────────────────────
  dynamic get _postId => widget.notification.post?.postId;

  SinglePostModel? get _cachedPost => _postId != null ? _cache[_postId] : null;

  bool get _isFetchingPoll => _postId != null && _fetching.contains(_postId);

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    // Only fetch if not already cached or in-flight
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _cachedPost == null && !_isFetchingPoll) {
        _fetchPollDetails();
      }
    });
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _resolveImageUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    final String base = ApiConfig.baseUrlImage.endsWith('/')
        ? ApiConfig.baseUrlImage.substring(0, ApiConfig.baseUrlImage.length - 1)
        : ApiConfig.baseUrlImage;
    final String path = url.startsWith('/') ? url : '/$url';
    return '$base$path';
  }

  int _totalVotesFromPost(SinglePostModel post) {
    if (post.polls.isEmpty) return 0;
    int total = 0;
    for (final option in post.polls.first.options) {
      total += int.tryParse(option.voteCount) ?? 0;
    }
    return total;
  }

  // ── Fetch ──────────────────────────────────────────────────────────────────

  Future<void> _fetchPollDetails({bool forceRefresh = false}) async {
    final dynamic postId = _postId;
    if (postId == null ||
        postId == 0 ||
        postId == '0' ||
        postId.toString().trim().isEmpty) {
      return;
    }

    // If cached and not forcing refresh, nothing to do
    if (!forceRefresh && _cache.containsKey(postId)) return;

    // If already in-flight, nothing to do
    if (_fetching.contains(postId)) return;

    _fetching.add(postId);

    // Only show spinner inside expanded body — never in header (silent bg fetch)
    if (_isExpanded && mounted) setState(() {});

    try {
      final userProvider = Provider.of<UserProvider>(context, listen: false);
      final username = userProvider.username;
      if (username == null) {
        _fetching.remove(postId);
        return;
      }

      final SinglePostModel post = await ApiService().getSinglePost(
        username,
        postId,
      );

      // Store in static cache
      _cache[postId] = post;

      // if (kDebugMode) {
      //   for (final poll in post.polls) {
      //     debugPrint(
      //       '   poll ${poll.id} "${poll.question}" | options=${poll.options.length}',
      //     );
      //     for (final opt in poll.options) {
      //       debugPrint(
      //         '     opt ${opt.id} votes=${opt.voteCount} pct=${opt.percentage}%',
      //       );
      //     }
      //   }
      // }
    } catch (e, st) {
      if (kDebugMode) debugPrint('❌ [Tile #$postId] fetch failed: $e\n$st');

      // Only surface error if the user has the panel open
      if (mounted && _isExpanded) {
        setState(() => _fetchFailed = true);
      }
    } finally {
      _fetching.remove(postId);
      if (mounted) setState(() {}); // Refresh UI after fetch completes
    }
  }

  void _toggleExpand() {
    setState(() {
      _isExpanded = !_isExpanded;
      // Clear error so retry works cleanly
      if (_isExpanded) _fetchFailed = false;
    });

    // If expanding and no cache yet, trigger fetch (shows spinner in body)
    if (_isExpanded && _cachedPost == null && !_isFetchingPoll) {
      _fetchPollDetails();
    }
  }

  String getInitial(String name) {
    if (name.isEmpty) return '?';
    return name.trim()[0].toUpperCase();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    final SinglePostModel? fetchedPost = _cachedPost;

    final SinglePostPoll? poll =
        (fetchedPost != null && fetchedPost.polls.isNotEmpty)
        ? fetchedPost.polls.first
        : null;

    final bool isTotalVotes =
        widget.notification.type.toUpperCase() == 'TOTAL_VOTES';

    // Before cache loads → show 0 (or meta.count for TOTAL_VOTES); after cache → show real sum
    final int totalVotes = fetchedPost != null
        ? _totalVotesFromPost(fetchedPost)
        : (isTotalVotes ? (widget.notification.meta?.count ?? 0) : 0);

    final String? avatarUrl = widget.notification.actor.avatarUrl;
    final String totalVotesMessage =
        (widget.notification.message != null &&
            widget.notification.message!.trim().isNotEmpty)
        ? widget.notification.message!.trim()
        : (widget.notification.meta?.body?.trim().isNotEmpty == true
              ? widget.notification.meta!.body!.trim()
              : (widget.notification.title.trim().isNotEmpty
                    ? widget.notification.title.trim()
                    : 'Your poll received votes.'));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: _isExpanded
              ? Theme.of(context).colorScheme.onPrimary.withOpacity(0.5)
              : Theme.of(context).colorScheme.outline,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12.r),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ─────────────────────────────────────────────────
            Material(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: InkWell(
                onTap: _toggleExpand,
                child: Padding(
                  padding: EdgeInsets.all(10.w),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      isTotalVotes
                          ? _buildTotalVotesThumbnail(
                              widget.notification.post?.imageUrl,
                            )
                          : _buildLeadingThumbnail(avatarUrl),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RichText(
                              text: isTotalVotes
                                  ? TextSpan(
                                      text: totalVotesMessage,
                                      style: AppTextStyles.bodyText.copyWith(
                                        color: txt.title,
                                        fontWeight: FontWeight.w500,
                                        fontSize: 14.5,
                                      ),
                                    )
                                  : TextSpan(
                                      children: [
                                        TextSpan(
                                          text: widget.notification.actor.name,
                                          style: AppTextStyles.bodyText
                                              .copyWith(
                                                color: txt.title,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14.5,
                                              ),
                                        ),
                                        TextSpan(
                                          text: ' voted on your poll!',
                                          style: AppTextStyles.bodyText
                                              .copyWith(
                                                color: txt.title,
                                                fontWeight: FontWeight.w500,
                                                fontSize: 14.5,
                                              ),
                                        ),
                                      ],
                                    ),
                            ),
                            SizedBox(height: 4.h),
                            Text(
                              '$totalVotes votes • ${widget.notification.timeAgo.isNotEmpty ? widget.notification.timeAgo : widget.timeAgo}',
                              style: AppTextStyles.subText.copyWith(
                                color: txt.title.withOpacity(0.6),
                                fontSize: 10.5.sp,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Icon(
                        _isExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        color: Theme.of(
                          context,
                        ).colorScheme.onBackground.withOpacity(0.6),
                        size: 24.sp,
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Expanded body ──────────────────────────────────────────
            if (_isExpanded) ...[
              Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              if (_isFetchingPoll)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 28.h),
                  child: Loader(color: Theme.of(context).colorScheme.onPrimary),
                )
              else if (_fetchFailed)
                _buildErrorRow(context)
              else if (poll == null)
                Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: 16.h,
                    horizontal: 12.w,
                  ),
                  child: Text(
                    'Poll details not available.',
                    style: AppTextStyles.subText.copyWith(
                      color: txt.muted,
                      fontSize: 13.sp,
                    ),
                  ),
                )
              else
                Padding(
                  padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 0),
                  child: _buildPollContent(context, poll, totalVotes),
                ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Error row ──────────────────────────────────────────────────────────────

  Widget _buildErrorRow(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 12.w),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            size: 16.sp,
            color: Theme.of(context).colorScheme.error,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              'Could not load poll details.',
              style: AppTextStyles.subText.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13.sp,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() => _fetchFailed = false);
              _fetchPollDetails(forceRefresh: true);
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ── Poll content dispatcher ────────────────────────────────────────────────

  Widget _buildPollContent(
    BuildContext context,
    SinglePostPoll poll,
    int totalVotes,
  ) {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final String username = userProvider.username ?? '';

    final String pType = poll.pollType.toLowerCase();
    final bool isBattle = pType == 'battle' || pType == 'battel';
    final bool isThisOrThat =
        pType == 'this_or_that' ||
        pType == 'this or that' ||
        pType == 'this-or-that';

    final bool isHotTake =
        pType == 'hot_take' || pType == 'hot take' || pType == 'hot-take';

    if (isBattle || isThisOrThat) {
      final bool hasImages = poll.options.any((o) => o.image != null);
      if (hasImages) {
        return _buildBattleOrThisOrThatPoll(
          context,
          poll,
          totalVotes,
          username,
          isBattle: isBattle,
        );
      } else {
        return _buildTextPoll(context, poll, totalVotes, username);
      }
    }

    if (isHotTake) {
      return _buildHotTakePoll(context, poll, totalVotes, username);
    }

    final bool hasAnyImage = poll.options.any((o) => o.image != null);
    final bool hasAnyText = poll.options.any(
      (o) => o.text != null && o.text!.isNotEmpty,
    );

    if (hasAnyImage && !hasAnyText) {
      return _buildImagePoll(context, poll, totalVotes, username);
    }
    if (hasAnyText && !hasAnyImage) {
      return _buildTextPoll(context, poll, totalVotes, username);
    }
    if (hasAnyImage) {
      return _buildImagePoll(context, poll, totalVotes, username);
    }
    return Text(
      poll.question.isNotEmpty ? poll.question : 'No poll content.',
      style: AppTextStyles.subText.copyWith(
        color: Theme.of(context).colorScheme.onBackground.withOpacity(0.5),
        fontSize: 13.sp,
      ),
    );
  }

  Widget _buildHotTakePoll(
    BuildContext context,
    SinglePostPoll poll,
    int totalVotes,
    String username,
  ) {
    final firstImage = poll.options.isEmpty
        ? null
        : (poll.options
              .firstWhere((o) => o.image != null, orElse: () => poll.options[0])
              .image);

    return GestureDetector(
      onTap: () {
        final String? postId = widget.notification.meta?.postId?.toString();
        if (postId == null) return;

        final bool isPolled = _cachedPost?.isPolledByCurrentUser == true;
        final String targetUsername = _cachedPost?.user.username ?? username;

        if (isPolled) {
          navigationPush(
            context,
            ThingsResultScreen(username: targetUsername, postId: postId),
          );
        } else {
          navigationPush(
            context,
            SinglePostDetails(username: targetUsername, postId: postId),
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (poll.question.isNotEmpty) ...[
            Text(
              poll.question,
              style: AppTextStyles.cardTitle.copyWith(
                color: Theme.of(context).colorScheme.onBackground,
                fontWeight: FontWeight.w600,
                fontSize: 12.sp,
              ),
            ),
            SizedBox(height: 12.h),
          ],
          if (firstImage != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              height: 150.h,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10.r),
                child: _pollImageBox(
                  firstImage.resolvedUrl(ApiConfig.baseUrlImage),
                  borderRadius: 10.r,
                ),
              ),
            ),
          ],
          ...List.generate(
            poll.options.length,
            (index) => _buildHotTakeOptionRow(
              context,
              poll.options[index],
              totalVotes,
              index: index,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHotTakeOptionRow(
    BuildContext context,
    SinglePostPollOption option,
    int totalVotes, {
    required int index,
  }) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final optionText = option.text?.trim() ?? '';
    final normalized = optionText.toLowerCase();
    final bool isDisagree =
        normalized == 'disagree' || (normalized != 'agree' && index == 1);

    final int voteCount = int.tryParse(option.voteCount) ?? 0;
    double percentage = option.percentage;
    if (percentage == 0.0 && totalVotes > 0 && voteCount > 0) {
      percentage = (voteCount / totalVotes) * 100;
    }
    final double fillFactor = (percentage / 100.0).clamp(0.0, 1.0);

    final Color bgColor = isDisagree
        ? (isDarkMode ? const Color(0xFF201315) : const Color(0xFFFDE5E5))
        : (isDarkMode ? const Color(0xFF101F1B) : const Color(0xFFECFDF5));
    final Color fillColor = isDisagree
        ? (isDarkMode ? const Color(0xFF4C1D24) : const Color(0xFFFECACA))
        : (isDarkMode
              ? const Color(0xFF0F3A2E)
              : const Color(0xFF16A34A).withOpacity(0.2));
    final Color borderColor = isDisagree
        ? (isDarkMode
              ? const Color(0xFFCB5B5B).withOpacity(0.5)
              : Colors.transparent)
        : (isDarkMode ? const Color(0xFF19322A) : Colors.transparent);
    final Color accentColor = isDisagree
        ? (isDarkMode ? const Color(0xFFE53E3E) : const Color(0xFFC81E1E))
        : (isDarkMode ? const Color(0xFF10B981) : const Color(0xFF059669));
    final String iconPath = isDisagree
        ? Assets.images.icDisagree.path
        : Assets.images.icAgree.path;
    final String label = optionText.isNotEmpty
        ? optionText
        : (isDisagree ? 'Disagree' : 'Agree');

    return Container(
      height: 47,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor, width: isDisagree ? 1 : 1.5),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Stack(
          children: [
            if (fillFactor > 0)
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: fillFactor,
                    child: Container(color: fillColor),
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14.w),
                child: Row(
                  children: [
                    Image.asset(iconPath, height: 22, width: 22),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        label,
                        style: AppTextStyles.sectionHeading.copyWith(
                          color: accentColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${percentage.toStringAsFixed(0)}%',
                      style: AppTextStyles.sectionHeading.copyWith(
                        color: accentColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBattleOrThisOrThatPoll(
    BuildContext context,
    SinglePostPoll poll,
    int totalVotes,
    String username, {
    required bool isBattle,
  }) {
    final List<SinglePostPollOption> options = poll.options;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    const bool shouldBlurOption0 = true;
    const bool shouldBlurOption1 = true;

    return GestureDetector(
      onTap: () {
        final String? postId = widget.notification.meta?.postId?.toString();
        if (postId == null) return;

        final bool isPolled = _cachedPost?.isPolledByCurrentUser == true;
        final String targetUsername = _cachedPost?.user.username ?? username;

        final bool hasImages = options.any((o) => o.image != null);

        if (isPolled) {
          if (hasImages) {
            navigationPush(
              context,
              ImageResultScreen(username: targetUsername, postId: postId),
            );
          } else {
            navigationPush(
              context,
              ThingsResultScreen(username: targetUsername, postId: postId),
            );
          }
        } else {
          navigationPush(
            context,
            SinglePostDetails(username: targetUsername, postId: postId),
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (poll.question.isNotEmpty) ...[
            Text(
              poll.question,
              style: AppTextStyles.cardTitle.copyWith(
                color: Theme.of(context).colorScheme.onBackground,
                fontWeight: FontWeight.w600,
                fontSize: 12.sp,
              ),
            ),
            SizedBox(height: 12.h),
          ],
          SizedBox(
            height: 150.h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildBattleOptionCard(
                        context,
                        option: options.isNotEmpty ? options[0] : null,
                        totalVotes: totalVotes,
                        shouldBlur: shouldBlurOption0,
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: _buildBattleOptionCard(
                        context,
                        option: options.length > 1 ? options[1] : null,
                        totalVotes: totalVotes,
                        shouldBlur: shouldBlurOption1,
                      ),
                    ),
                  ],
                ),
                Center(
                  child: Container(
                    width: 36.w,
                    height: 36.w,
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
                      isBattle ? 'Vs' : 'Or',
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
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildBattleOptionCard(
    BuildContext context, {
    required SinglePostPollOption? option,
    required int totalVotes,
    required bool shouldBlur,
  }) {
    final String optionText = option?.text?.trim() ?? '';
    final int voteCount = option != null
        ? (int.tryParse(option.voteCount) ?? 0)
        : 0;
    double percentage = option?.percentage ?? 0.0;
    if (percentage == 0.0 && totalVotes > 0 && voteCount > 0) {
      percentage = (voteCount / totalVotes) * 100;
    }
    final bool showPercentage = percentage.toStringAsFixed(0) != '0';

    return ClipRRect(
      borderRadius: BorderRadius.circular(10.r),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (option != null && option.image != null)
            _pollImageBox(
              option.image!.resolvedUrl(ApiConfig.baseUrlImage),
              borderRadius: 10.r,
              shouldBlur: shouldBlur,
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
          Container(color: Colors.black.withOpacity(0.35)),
          if (option != null && (optionText.isNotEmpty || showPercentage))
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10.w),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (optionText.isNotEmpty)
                      Text(
                        optionText,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    if (optionText.isNotEmpty && showPercentage)
                      SizedBox(height: 2.h),
                    if (showPercentage)
                      Text(
                        '${percentage.toStringAsFixed(0)}%',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Leading thumbnail ──────────────────────────────────────────────────────

  Widget _buildTotalVotesThumbnail(String? postImageUrl) {
    Widget fallbackIcon() {
      return Container(
        width: 33.w,
        height: 33.w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.button),
          color: Theme.of(context).colorScheme.onPrimary.withOpacity(0.15),
        ),
        alignment: Alignment.center,
        child: Image.asset(
          Assets.images.icVote.path,
          width: 18.w,
          height: 18.w,
          color: Theme.of(context).colorScheme.onPrimary,
        ),
      );
    }

    if (postImageUrl == null || postImageUrl.trim().isEmpty) {
      return fallbackIcon();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Image.network(
        _resolveImageUrl(postImageUrl.trim()),
        width: 33.w,
        height: 33.w,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallbackIcon(),
      ),
    );
  }

  Widget _buildLeadingThumbnail(String? avatarUrl) {
    final bool hasNetworkAvatar =
        avatarUrl != null &&
        avatarUrl.isNotEmpty &&
        avatarUrl.startsWith('http');
    final bool hasBase64Avatar =
        avatarUrl != null && avatarUrl.startsWith('data:image');
    final Uint8List? base64Bytes = hasBase64Avatar
        ? widget.getUserImage(avatarUrl)
        : null;

    // ── Check if any real image is available ──
    final bool hasAnyImage =
        hasNetworkAvatar || (hasBase64Avatar && base64Bytes != null);

    // ── Fallback: default avatar asset ──
    if (!hasAnyImage) {
      return Container(
        width: 33.w,
        height: 33.w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.button),
          color: Colors.grey.withOpacity(0.2),
          image: DecorationImage(
            image: AssetImage(Assets.images.icAvatarSquare.path),
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    DecorationImage? decorationImage;
    if (hasNetworkAvatar) {
      decorationImage = DecorationImage(
        image: NetworkImage(avatarUrl),
        fit: BoxFit.cover,
      );
    }

    return Container(
      width: 33.w,
      height: 33.w,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.button),
        color: Colors.grey.withOpacity(0.2),
        image: decorationImage,
      ),
      child: (hasBase64Avatar && base64Bytes != null)
          ? ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: Image.memory(
                base64Bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(),
              ),
            )
          : null,
    );
  }

  // ── Text Poll ──────────────────────────────────────────────────────────────

  Widget _buildTextPoll(
    BuildContext context,
    SinglePostPoll poll,

    int totalVotes,
    String username,
  ) {
    final double maxPercentage = poll.options
        .map((o) => o.percentage)
        .reduce((a, b) => a > b ? a : b);

    return GestureDetector(
      onTap: () {
        final String? postId = widget.notification.meta?.postId?.toString();
        if (postId == null) return;

        final bool isPolled = _cachedPost?.isPolledByCurrentUser == true;
        final String targetUsername = _cachedPost?.user.username ?? username;

        if (isPolled) {
          navigationPush(
            context,
            ThingsResultScreen(username: targetUsername, postId: postId),
          );
        } else {
          navigationPush(
            context,
            SinglePostDetails(username: targetUsername, postId: postId),
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (poll.question.isNotEmpty) ...[
            Text(
              poll.question,
              style: AppTextStyles.cardTitle.copyWith(
                color: Theme.of(context).colorScheme.onBackground,
                fontWeight: FontWeight.w600,
                fontSize: 12.sp,
              ),
            ),
            SizedBox(height: 12.h),
          ],
          ...poll.options.map(
            (o) => _buildTextOptionRow(
              context,
              o,
              totalVotes,
              o.percentage == maxPercentage,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextOptionRow(
    BuildContext context,
    SinglePostPollOption option,
    int totalVotes,
    bool isHighest,
  ) {
    final txt = AppTextColors.of(context);
    final int voteCount = int.tryParse(option.voteCount) ?? 0;
    double percentage = option.percentage;
    if (percentage == 0.0 && totalVotes > 0 && voteCount > 0) {
      percentage = (voteCount / totalVotes) * 100;
    }
    // final double fillValue = (percentage / 100.0).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  option.text ?? 'Option',

                  style: AppTextStyles.bodyText.copyWith(
                    color: txt.body,
                    fontWeight: FontWeight.w400,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 47,
                child: Text(
                  '${percentage.toStringAsFixed(0)}%',
                  textAlign: TextAlign.left,
                  style: AppTextStyles.bodyText.copyWith(
                    color: isHighest
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onBackground,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          //  SizedBox(height: 8.h),
          // Row(
          //   crossAxisAlignment: CrossAxisAlignment.center,
          //   children: [
          //     Expanded(
          //       child: ClipRRect(
          //         borderRadius: BorderRadius.circular(10.r),
          //         child: LinearProgressIndicator(
          //           value: fillValue,
          //           minHeight: 7.h,
          //           backgroundColor: Theme.of(
          //             context,
          //           ).colorScheme.outline.withOpacity(0.2),
          //           valueColor: AlwaysStoppedAnimation<Color>(
          //             Theme.of(context).colorScheme.primary,
          //           ),
          //         ),
          //       ),
          //     ),
          //     SizedBox(width: 10.w),
          //     SizedBox(
          //       width: 60.w,
          //       child: Text(
          //         '$voteCount votes',
          //         textAlign: TextAlign.right,
          //         style: AppTextStyles.subText.copyWith(
          //           color: Theme.of(
          //             context,
          //           ).colorScheme.onBackground.withOpacity(0.5),
          //           fontSize: 11.sp,
          //         ),
          //       ),
          //     ),
          //   ],
          // ),
        ],
      ),
    );
  }

  // ── Image Poll ─────────────────────────────────────────────────────────────

  Widget _buildImagePoll(
    BuildContext context,
    SinglePostPoll poll,
    int totalVotes,
    String username,
  ) {
    final List<SinglePostPollOption> options = poll.options;

    final List<String> allVoterPics = [];
    for (final option in options) {
      for (final voter in option.voters) {
        final String? pic = voter.profilePictureUrl;
        if (pic != null && pic.isNotEmpty && !allVoterPics.contains(pic)) {
          allVoterPics.add(pic);
        }
      }
    }

    final List<MapEntry<String, ImageProvider?>> entries = [];
    for (final String pic in allVoterPics.where(
      (p) => p.startsWith('data:image'),
    )) {
      final Uint8List? bytes = widget.getUserImage(pic);
      if (bytes != null) entries.add(MapEntry(pic, MemoryImage(bytes)));
    }
    for (final String pic in allVoterPics.where(
      (p) => p.startsWith('http://') || p.startsWith('https://'),
    )) {
      entries.add(MapEntry(pic, NetworkImage(_resolveImageUrl(pic))));
    }

    // final List<MapEntry<String, ImageProvider?>> displayVoters = entries
    //     .take(3)
    //     .toList();
    // final int extra = entries.length > 3 ? entries.length - 3 : 0;

    final List<SinglePostPollOption> imageOptions =
        options.where((o) => o.image != null).toList();

    double optionPercentage(SinglePostPollOption option) {
      final int voteCount = int.tryParse(option.voteCount) ?? 0;
      double pct = option.percentage;
      if (pct == 0.0 && totalVotes > 0 && voteCount > 0) {
        pct = (voteCount / totalVotes) * 100;
      }
      return pct;
    }

    int highestIdx = 0;
    double highestPct =
        imageOptions.isNotEmpty ? optionPercentage(imageOptions[0]) : 0.0;
    for (int i = 1; i < imageOptions.length; i++) {
      final pct = optionPercentage(imageOptions[i]);
      if (pct > highestPct) {
        highestPct = pct;
        highestIdx = i;
      }
    }

    final SinglePostPollOption? firstOption =
        imageOptions.isNotEmpty ? imageOptions[highestIdx] : null;
    final List<SinglePostPollOption> remainingOptions = [
      for (int i = 0; i < imageOptions.length; i++)
        if (i != highestIdx) imageOptions[i],
    ];
    final int extraCount =
        imageOptions.length > 2 ? imageOptions.length - 2 : 0;

    return GestureDetector(
      onTap: () {
        final String? postId = widget.notification.meta?.postId?.toString();
        if (postId == null) return;

        final bool isPolled = _cachedPost?.isPolledByCurrentUser == true;
        final String targetUsername = _cachedPost?.user.username ?? username;

        if (isPolled) {
          navigationPush(
            context,
            ImageResultScreen(username: targetUsername, postId: postId),
          );
        } else {
          navigationPush(
            context,
            SinglePostDetails(username: targetUsername, postId: postId),
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (poll.question.isNotEmpty) ...[
            Text(
              poll.question,
              style: AppTextStyles.cardTitle.copyWith(
                color: Theme.of(context).colorScheme.onBackground,
                fontWeight: FontWeight.w600,
                fontSize: 12.sp,
              ),
            ),
            SizedBox(height: 12.h),
          ],
          if (firstOption != null)
            SizedBox(
              height: 160.h,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _buildImagePollOptionCard(
                      context,
                      option: firstOption,
                      percentage: highestPct,
                      shouldBlur: false,
                    ),
                  ),
                  if (remainingOptions.isNotEmpty) ...[
                    SizedBox(width: 8.w),
                    Expanded(
                      child: _buildImagePollOptionCard(
                        context,
                        option: remainingOptions[0],
                        percentage: optionPercentage(remainingOptions[0]),
                        shouldBlur: true,
                        extraCount: extraCount,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildImagePollOptionCard(
    BuildContext context, {
    required SinglePostPollOption option,
    required double percentage,
    required bool shouldBlur,
    int extraCount = 0,
  }) {
    final String optionText = option.text?.trim() ?? '';
    final bool showPercentage = percentage.toStringAsFixed(0) != '0';

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withOpacity(0.5),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10.r),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _pollImageBox(
              option.image!.resolvedUrl(ApiConfig.baseUrlImage),
              borderRadius: 10.r,
              shouldBlur: shouldBlur,
            ),
            Container(
              color: Colors.black.withOpacity(extraCount > 0 ? 0.35 : 0.25),
            ),
            if (extraCount > 0)
              Center(
                child: Text(
                  '+$extraCount more',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyText.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              )
            else if (optionText.isNotEmpty || showPercentage)
              Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10.w),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (optionText.isNotEmpty)
                        Text(
                          optionText,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyText.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      if (optionText.isNotEmpty && showPercentage)
                        SizedBox(height: 2.h),
                      if (showPercentage)
                        Text(
                          '${percentage.toStringAsFixed(0)}%',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyText.copyWith(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Poll image box helper ──────────────────────────────────────────────────

  Widget _pollImageBox(
    String url, {
    required double borderRadius,
    bool shouldBlur = false,
  }) {
    final Widget imageWidget = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        color: Colors.grey.withOpacity(0.15),
        image: DecorationImage(
          image: NetworkImage(url),
          fit: BoxFit.cover,
          onError: (_, __) {},
        ),
      ),
    );

    if (!shouldBlur) return imageWidget;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          imageWidget,

          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
            child: Container(color: Colors.transparent),
          ),
        ],
      ),
    );
  }
}
