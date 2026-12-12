import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../api/api_config.dart';
import '../../models/posts/homefeed_posts_model.dart';
import '../../models/posts/single_post_model.dart';
import '../../screens/home/home feed/rank/result/things/things_result_screen.dart';
import '../../screens/home/search/posts/rank/single_post_things_ranking.dart';
import '../video/fullscreen_video_player_screen.dart';

/// Parses `post['video']` from a shared-post map into a [HomeFeedVideo].
HomeFeedVideo? parseSharedPostVideo(Map<String, dynamic> post) {
  final rawVideo = post['video'];
  if (rawVideo is! Map) return null;
  return HomeFeedVideo.fromJson(Map<String, dynamic>.from(rawVideo));
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _resolveSharedPostFollowingStatus(
  Map<String, dynamic> post,
  Map<String, dynamic> userMap,
) {
  final direct = post['following_status']?.toString().trim() ?? '';
  if (direct.isNotEmpty && direct.toLowerCase() != 'none') {
    return direct;
  }
  final isChasing = userMap['is_chasing'] == true;
  final isFollowing = userMap['is_following'] == true;
  if (isChasing && isFollowing) return 'both';
  if (isChasing) return 'following';
  if (isFollowing) return 'follower';
  return direct.isNotEmpty ? direct : 'none';
}

/// Opens [FullscreenVideoPlayerScreen] for a shared post map containing a video.
Future<void> openFullscreenVideoFromSharedPost(
  BuildContext context, {
  required Map<String, dynamic> post,
  required HomeFeedVideo video,
  VoidCallback? onPostStateUpdated,
}) async {
  final videoUrl = video.resolvedVideoUrl(ApiConfig.baseUrlImage);
  if (videoUrl.isEmpty) return;

  final userMap = post['user'] is Map
      ? Map<String, dynamic>.from(post['user'] as Map)
      : <String, dynamic>{};
  final firstName = userMap['first_name']?.toString().trim() ?? '';
  final lastName = userMap['last_name']?.toString().trim() ?? '';
  final username = userMap['username']?.toString().trim() ?? '';
  final fullName = '$firstName $lastName'.trim();
  final displayName = fullName.isNotEmpty ? fullName : username;

  final userId =
      (userMap['userid'] ?? userMap['uuid'] ?? userMap['id'])
          ?.toString()
          .trim() ??
      '';
  final postId = post['id']?.toString().trim() ?? '';

  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FullscreenVideoPlayerScreen(
        initialVideoUrl: videoUrl,
        thumbnailUrl: video.resolvedThumbnailUrl(ApiConfig.baseUrlImage),
        fallbackDuration: Duration(
          milliseconds: (video.duration * 1000).round(),
        ),
        fallbackAspectRatio: video.aspectRatio,
        initialPostId: postId.isNotEmpty ? postId : null,
        initialUserId: userId.isNotEmpty ? userId : null,
        initialUsername: username.isNotEmpty ? username : null,
        initialDisplayName: displayName.isNotEmpty ? displayName : null,
        initialUserProfileImage:
            userMap['profile_image']?.toString() ??
            post['profile_image']?.toString(),
        initialDescription: post['description']?.toString() ?? '',
        initialFollowingStatus: _resolveSharedPostFollowingStatus(
          post,
          userMap,
        ),
        initialIsLiked:
            (post['is_liked_by_current_user'] ?? post['is_liked']) == true,
        initialLikesCount: _asInt(post['likes_count']),
        initialCommentsCount: _asInt(post['comments_count']),
        initialSharesCount: _asInt(post['shares_count']),
        initialInspiredCount: _asInt(post['inspired_count']),
        initialIsSaved: post['is_saved'] == true,
        onFollowStatusChanged: (newStatus) {
          post['following_status'] = newStatus;
          onPostStateUpdated?.call();
        },
        onLikeChanged: (isLiked, likesCount) {
          post['is_liked_by_current_user'] = isLiked;
          post['is_liked'] = isLiked;
          post['likes_count'] = likesCount;
          onPostStateUpdated?.call();
        },
        onCommentsCountChanged: (commentsCount) {
          post['comments_count'] = commentsCount;
          onPostStateUpdated?.call();
        },
        onSaveChanged: (isSaved) {
          post['is_saved'] = isSaved;
          onPostStateUpdated?.call();
        },
      ),
    ),
  );
}

/// Opens [FullscreenVideoPlayerScreen] for a flicks link given [username] and [postId].
Future<void> openFullscreenFlicksByPostInfo(
  BuildContext context, {
  required String username,
  required String postId,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FullscreenVideoPlayerScreen(
        initialPostId: postId,
        initialUsername: username,
        loadInitialFromPost: true,
      ),
    ),
  );
}

/// Opens [ThingsResultScreen] if already voted or [SinglePostThingsRanking] otherwise.
void openSharedPostThingsPoll(
  BuildContext context, {
  required Map<String, dynamic> post,
  required String username,
  required bool isPolledByCurrentUser,
}) {
  final postId = post['id']?.toString() ?? '';
  if (postId.isEmpty) return;

  if (isPolledByCurrentUser) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ThingsResultScreen(username: username, postId: postId),
      ),
    );
    return;
  }

  try {
    final userMap = post['user'] as Map<String, dynamic>? ?? {};
    final mappedJson = {
      'id': post['id'],
      'first_name': userMap['first_name'],
      'last_name': userMap['last_name'],
      'user': userMap['username'],
      'profile_image': userMap['profile_image'],
      'description': post['description'],
      'created_at': post['created_at'],
      'polls': post['polls'],
      'images': post['images'],
      'video': post['video'],
      'is_liked': post['is_liked_by_current_user'] ?? post['is_liked'],
      'is_polled_by_current_user': post['is_polled_by_current_user'],
      'is_saved': post['is_saved'],
      'location_name': post['location_name'],
      'comments_count': post['comments_count'],
      'likes_count': post['likes_count'],
      'following_status': post['following_status'],
      'shares_count': post['shares_count'],
      'inspired_count': post['inspired_count'],
      'inspired_by_post': post['inspired_by_post'],
    };

    final singlePost = SinglePostModel.fromJson(mappedJson);
    if (singlePost.polls.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SinglePostThingsRanking(
            post: singlePost,
            poll: singlePost.polls.first,
          ),
        ),
      );
    }
  } catch (e) {
    debugPrint('Error parsing shared post for things poll navigation: $e');
  }
}

/// Compact video preview tile for shared video posts inside chat bubbles.
class SharedPostVideoPreview extends StatelessWidget {
  final HomeFeedVideo video;
  final VoidCallback? onTap;

  const SharedPostVideoPreview({super.key, required this.video, this.onTap});

  String _formatDuration(double seconds) {
    final totalSeconds = seconds.round().clamp(0, 86400);
    final minutes = totalSeconds ~/ 60;
    final remSeconds = totalSeconds % 60;
    return '$minutes:${remSeconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final thumbnailUrl = video.resolvedThumbnailUrl(ApiConfig.baseUrlImage);
    final ratio = video.feedAspectRatio();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10.r),
        child: AspectRatio(
          aspectRatio: ratio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: Colors.black),
              if (thumbnailUrl.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: thumbnailUrl,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: Colors.black87),
                  errorWidget: (_, __, ___) => Container(color: Colors.black87),
                ),
              if (video.isProcessing && !video.hasPlayableVideo)
                Container(
                  color: Colors.black45,
                  child: const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                  ),
                )
              else
                Center(
                  child: Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 25.sp,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
