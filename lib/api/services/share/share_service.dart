// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/utils/bottomsheet_util.dart';
import '../../../models/posts/homefeed_posts_model.dart';
import '../../../models/posts/single_post_model.dart';
import '../../../models/posts/user_post_model.dart';
import '../../../models/search/hashtag/hashtag_posts_list_model.dart';
import '../../../widgets/show_toast.dart';
import '../link/deeplink_generator_service.dart';

class ShareService {
  static String _resolveUsername(dynamic post, String? usernameOverride) {
    final override = usernameOverride?.trim() ?? '';
    if (override.isNotEmpty) return override;
    if (post is HomeFeedPost) {
      final u = post.user.username.trim();
      if (u.isNotEmpty) return u;
    } else if (post is SinglePostModel) {
      final u = post.user.username.trim();
      if (u.isNotEmpty) return u;
    } else if (post is UserPostModel) {
      final u = post.user.trim();
      if (u.isNotEmpty) return u;
    } else if (post is HashtagPostModel) {
      final u = post.user.username.trim();
      if (u.isNotEmpty) return u;
    } else if (post is Map) {
      final userMap = post['user'];
      if (userMap is Map && userMap['username'] != null) {
        final u = userMap['username'].toString().trim();
        if (u.isNotEmpty) return u;
      }
      final u = post['user']?.toString().trim() ?? '';
      if (u.isNotEmpty) return u;
    }
    try {
      final u = post?.user?.username?.toString().trim() ?? '';
      if (u.isNotEmpty) return u;
    } catch (_) {}
    return 'user';
  }

  static String _resolvePostId(dynamic post) {
    if (post is Map) {
      final id = (post['id'] ?? post['uuid'] ?? '').toString().trim();
      if (id.isNotEmpty) return id;
    }
    try {
      final id = post?.id?.toString().trim() ?? '';
      if (id.isNotEmpty) return id;
    } catch (_) {}
    return '0';
  }

  static bool _isVideoPost(dynamic post, {bool isVideo = false}) {
    if (isVideo) return true;
    if (post == null) return false;
    if (post is HomeFeedPost) {
      return post.video?.hasVideoContent ?? false;
    }
    if (post is SinglePostModel) {
      return post.video?.hasVideoContent ?? false;
    }
    if (post is UserPostModel) {
      return (post.video?.hasVideoContent ?? false) ||
          post.postType.trim().toLowerCase() == 'video';
    }
    if (post is Map) {
      final rawVideo = post['video'];
      if (rawVideo is Map) {
        return HomeFeedVideo.fromJson(
          Map<String, dynamic>.from(rawVideo),
        ).hasVideoContent;
      }
      final postType = post['post_type']?.toString().trim().toLowerCase();
      return postType == 'video';
    }
    return false;
  }

  static String _buildPostShareLink(
    String username,
    String postId, {
    required bool isVideoPost,
  }) {
    return isVideoPost
        ? DeepLinkService.generateFlicksLink(username, postId)
        : DeepLinkService.generatePostLink(username, postId);
  }

  /// Share a post with deep link
  ///
  /// [post] - Post object to share
  /// [context] - BuildContext for showing snackbar on error
  static Future<void> sharePost(
    dynamic post, {
    required BuildContext context,
    String? usernameOverride,
    Function(int)? onShareSuccess,
    bool isVideo = false,
  }) async {
    try {
      final username = _resolveUsername(post, usernameOverride);
      final postId = _resolvePostId(post);
      final link = _buildPostShareLink(
        username,
        postId,
        isVideoPost: _isVideoPost(post, isVideo: isVideo),
      );
      BottomSheetUtils.showShareBottomSheet(
        context: context,
        shareLink: link,
        username: username,
        postId: postId,
        onShareSuccess: onShareSuccess,
      );
    } catch (e) {
      debugPrint('Error sharing post: $e');
      if (context.mounted) {
        showToast(message: 'Failed to share post');
      }
    }
  }

  /// Share a profile with deep link
  ///
  /// [username] - Username of the profile to share
  /// [context] - BuildContext for showing bottom sheet
  static Future<void> shareProfile({
    required String username,
    required BuildContext context,
    String profileId = '',
  }) async {
    try {
      final link = DeepLinkService.generateProfileLink(username);
      BottomSheetUtils.showShareBottomSheet(
        context: context,
        shareLink: link,
        username: username,
        postId: '',
        profileId: profileId.isNotEmpty ? profileId : username,
      );
    } catch (e) {
      debugPrint('Error sharing profile: $e');
      if (context.mounted) {
        showToast(message: 'Failed to share profile');
      }
    }
  }

  /// Share a group with deep link
  ///
  /// [slug] - Slug of the group chat
  /// [groupName] - Name of the group chat
  /// [context] - BuildContext for showing bottom sheet
  static Future<void> shareGroup({
    required String slug,
    required BuildContext context,
    String groupName = '',
    String groupId = '',
  }) async {
    try {
      final link = DeepLinkService.generateGroupLink(slug);
      BottomSheetUtils.showShareBottomSheet(
        context: context,
        shareLink: link,
        username: groupName,
        postId: '',
        groupId: groupId.isNotEmpty ? groupId : slug,
      );
    } catch (e) {
      debugPrint('Error sharing group: $e');
      if (context.mounted) {
        showToast(message: 'Failed to share group');
      }
    }
  }

  /// Share text content
  ///
  /// [text] - Text to share
  /// [subject] - Optional subject line
  /// [context] - BuildContext for positioning (iOS)
  static Future<void> shareText(
    String text, {
    String? subject,
    BuildContext? context,
  }) async {
    try {
      final box = context?.findRenderObject() as RenderBox?;

      await Share.share(
        text,
        subject: subject,
        sharePositionOrigin: box != null
            ? box.localToGlobal(Offset.zero) & box.size
            : null,
      );
    } catch (e) {
      debugPrint('Error sharing text: $e');
    }
  }

  /// Share with custom message
  /// [post] - Post object
  /// [customMessage] - Custom message to prepend
  /// [context] - BuildContext
  static Future<void> sharePostWithMessage(
    dynamic post, {
    required String customMessage,
    required BuildContext context,
    String? usernameOverride,
    bool isVideo = false,
  }) async {
    try {
      final username = _resolveUsername(post, usernameOverride);
      final postId = _resolvePostId(post);
      final link = _buildPostShareLink(
        username,
        postId,
        isVideoPost: _isVideoPost(post, isVideo: isVideo),
      );

      final shareText =
          '''
$customMessage

$link
''';

      final box = context.findRenderObject() as RenderBox?;

      await Share.share(
        shareText,
        subject: 'Polzet Post',
        sharePositionOrigin: box != null
            ? box.localToGlobal(Offset.zero) & box.size
            : null,
      );
    } catch (e) {
      debugPrint('Error sharing post with message: $e');

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to share post'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
