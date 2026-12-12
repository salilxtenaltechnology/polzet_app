import 'package:flutter/material.dart';
import 'package:polzet_app/api/api_config.dart';

class HomeFeedResponse {
  final int count;
  final int? page;
  final bool? hasMore;
  final String? snapshot;
  final List<HomeFeedPost> results;

  HomeFeedResponse({
    required this.count,
    this.page,
    this.hasMore,
    this.snapshot,
    required this.results,
  });

  factory HomeFeedResponse.fromJson(Map<String, dynamic> json) {
    return HomeFeedResponse(
      count: json['count'] ?? 0,
      page: json['page'] as int?,
      hasMore: _parseBool(json['has_more']),
      snapshot: json['snapshot']?.toString(),
      results:
          (json['results'] as List<dynamic>?)
              ?.map(
                (item) => HomeFeedPost.fromJson(item as Map<String, dynamic>),
              )
              .toList() ??
          [],
    );
  }

  static bool? _parseBool(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    return false;
  }

  Map<String, dynamic> toJson() {
    return {
      'count': count,
      'page': page,
      'has_more': hasMore,
      'snapshot': snapshot,
      'results': results.map((post) => post.toJson()).toList(),
    };
  }
}

class InspiredByAuthor {
  final String username;
  final String? avatar;

  InspiredByAuthor({
    required this.username,
    this.avatar,
  });

  factory InspiredByAuthor.fromJson(Map<String, dynamic> json) {
    String? avatarUrl = json['avatar']?.toString();
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      if (!avatarUrl.startsWith('http') && !avatarUrl.startsWith('data:image')) {
        if (avatarUrl.startsWith('/')) {
          avatarUrl = '${ApiConfig.baseUrlImage}$avatarUrl';
        } else {
          avatarUrl = '${ApiConfig.baseUrlImage}/$avatarUrl';
        }
      }
    }
    return InspiredByAuthor(
      username: json['username']?.toString() ?? '',
      avatar: avatarUrl,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'avatar': avatar,
    };
  }
}

class InspiredByPost {
  final String id;
  final String publicId;
  final InspiredByAuthor author;
  final String description;
  final bool hasPoll;
  final String? primaryImage;

  InspiredByPost({
    required this.id,
    required this.publicId,
    required this.author,
    required this.description,
    required this.hasPoll,
    this.primaryImage,
  });

  factory InspiredByPost.fromJson(Map<String, dynamic> json) {
    String? imgUrl = json['primary_image']?.toString();
    if (imgUrl != null && imgUrl.isNotEmpty) {
      if (!imgUrl.startsWith('http') && !imgUrl.startsWith('data:image')) {
        if (imgUrl.startsWith('/')) {
          imgUrl = '${ApiConfig.baseUrlImage}$imgUrl';
        } else {
          imgUrl = '${ApiConfig.baseUrlImage}/$imgUrl';
        }
      }
    }

    return InspiredByPost(
      id: json['id']?.toString() ?? '',
      publicId: json['public_id']?.toString() ?? '',
      author: InspiredByAuthor.fromJson(
        json['author'] is Map
            ? Map<String, dynamic>.from(json['author'] as Map)
            : <String, dynamic>{},
      ),
      description: json['description']?.toString() ?? '',
      hasPoll: json['has_poll'] == true,
      primaryImage: imgUrl,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'public_id': publicId,
      'author': author.toJson(),
      'description': description,
      'has_poll': hasPoll,
      'primary_image': primaryImage,
    };
  }
}

class HomeFeedPost {
  final String id;
  final HomeFeedUser user;
  final String description;
  final String createdAt;
  final List<HomeFeedPoll> polls;
  final List<PollOptionImage> images;
  final HomeFeedVideo? video;
  final int likesCount;
  final bool isLikedByCurrentUser;
  final int commentsCount;
  final String followingStatus;
  final int sharesCount;
  bool isPolledByCurrentUser;
  bool isSaved;

  final List<HomeFeedLikeUser> viewLikes;
  final InspiredByPost? inspiredByPost;
  final int inspiredCount;

  HomeFeedPost({
    required this.id,
    required this.user,
    required this.description,
    required this.createdAt,
    required this.polls,
    this.images = const [],
    this.video,
    required this.likesCount,
    required this.isLikedByCurrentUser,
    required this.commentsCount,
    required this.viewLikes,
    required this.followingStatus,
    required this.sharesCount,
    required this.isPolledByCurrentUser,
    this.isSaved = false,
    this.inspiredByPost,
    this.inspiredCount = 0,
  });

  factory HomeFeedPost.fromJson(Map<String, dynamic> json) {
    try {
      final parsedUser = HomeFeedUser.fromJson(
        json['user'] is Map
            ? Map<String, dynamic>.from(json['user'] as Map)
            : <String, dynamic>{},
      );
      final rawFollowingStatus = _parseToString(json['following_status']);
      final resolvedFollowingStatus =
          (rawFollowingStatus.trim().isNotEmpty &&
              rawFollowingStatus.trim().toLowerCase() != 'none')
          ? rawFollowingStatus.trim()
          : (parsedUser.isChasing && parsedUser.isFollowing
                ? 'both'
                : (parsedUser.isChasing
                      ? 'following'
                      : (parsedUser.isFollowing
                            ? 'follower'
                            : rawFollowingStatus)));

      return HomeFeedPost(
        id: _parseToString(json['id']),
        user: parsedUser,
        description: _parseToString(json['description']),
        createdAt: _parseToString(json['created_at']),
        polls: _parseList<HomeFeedPoll>(
          json['polls'],
          (item) => HomeFeedPoll.fromJson(item),
        ),
        images: _parseList<PollOptionImage>(
          json['images'],
          (item) => PollOptionImage.fromJson(item),
        ),
        video: json['video'] is Map
            ? HomeFeedVideo.fromJson(
                Map<String, dynamic>.from(json['video'] as Map),
              )
            : null,
        likesCount: _parseToInt(json['likes_count']),
        isLikedByCurrentUser: json['is_liked_by_current_user'] == true,
        commentsCount: _parseToInt(json['comments_count']),
        viewLikes: _parseList<HomeFeedLikeUser>(
          json['view_likes'] ?? json['likes'],
          (item) => HomeFeedLikeUser.fromJson(item),
        ),
        followingStatus: resolvedFollowingStatus,
        sharesCount: _parseToInt(json['shares_count']),
        isPolledByCurrentUser: json['is_polled_by_current_user'] == true,
        isSaved: json['is_saved'] == true,
        inspiredByPost: json['inspired_by_post'] is Map
            ? InspiredByPost.fromJson(
                Map<String, dynamic>.from(json['inspired_by_post'] as Map),
              )
            : null,
        inspiredCount: _parseToInt(json['inspired_count']),
      );
    } catch (e) {
      debugPrint('Error parsing HomeFeedPost: $e');
      debugPrint('JSON data: $json');
      rethrow;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user': user.toJson(),
      'description': description,
      'created_at': createdAt,
      'polls': polls.map((poll) => poll.toJson()).toList(),
      'images': images.map((image) => image.toJson()).toList(),
      'video': video?.toJson(),
      'likes_count': likesCount,
      'is_liked_by_current_user': isLikedByCurrentUser,
      'comments_count': commentsCount,
      'view_likes': viewLikes.map((like) => like.toJson()).toList(),
      'following_status': followingStatus,
      'shares_count': sharesCount,
      'is_polled_by_current_user': isPolledByCurrentUser,
      'is_saved': isSaved,
      'inspired_by_post': inspiredByPost?.toJson(),
      'inspired_count': inspiredCount,
    };
  }

  static int _parseToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return int.tryParse(value.toString()) ?? 0;
  }

  static String _parseToString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  static List<T> _parseList<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (value == null) return [];
    if (value is! List) return [];

    List<T> result = [];
    for (var item in value) {
      try {
        if (item is Map) {
          result.add(fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        debugPrint('Error parsing list item: $e');
        continue;
      }
    }
    return result;
  }
}

class HomeFeedVideo {
  final String videoUrl;
  final String thumbnailUrl;
  final String processingStatus;
  final int processingProgress;
  final double duration;
  final int fileSize;
  final int originalFileSize;
  final int width;
  final int height;
  final double fps;

  HomeFeedVideo({
    required this.videoUrl,
    required this.thumbnailUrl,
    this.processingStatus = '',
    this.processingProgress = 0,
    this.duration = 0.0,
    this.fileSize = 0,
    this.originalFileSize = 0,
    this.width = 0,
    this.height = 0,
    this.fps = 0.0,
  });

  bool get hasPlayableVideo => videoUrl.trim().isNotEmpty;

  bool get isProcessing {
    if (hasPlayableVideo) return false;
    final status = processingStatus.trim().toLowerCase();
    if (status == 'failed' || status == 'error') return false;
    if (status.isNotEmpty && status != 'completed') return true;
    return thumbnailUrl.trim().isEmpty;
  }

  bool get hasVideoContent =>
      hasPlayableVideo || thumbnailUrl.trim().isNotEmpty || isProcessing;

  bool get hasResolution => width > 0 && height > 0;

  bool get isHorizontal => !hasResolution || width >= height;

  bool get isVertical => hasResolution && height > width;

  double get aspectRatio {
    if (width > 0 && height > 0) {
      return width / height;
    }
    return 16 / 9;
  }

  double feedAspectRatio({
    double minVerticalAspectRatio = 0.8,
    double maxHorizontalAspectRatio = 1.91,
  }) {
    final ratio = aspectRatio;
    if (ratio < 1.0) {
      return ratio.clamp(minVerticalAspectRatio, 1.0);
    }
    return ratio.clamp(1.0, maxHorizontalAspectRatio);
  }

  String resolvedVideoUrl(String baseUrl) {
    final trimmed = videoUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http')) return trimmed;
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/$trimmed';
  }

  String resolvedThumbnailUrl(String baseUrl) {
    final trimmed = thumbnailUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http') || trimmed.startsWith('data:image')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/$trimmed';
  }

  factory HomeFeedVideo.fromJson(Map<String, dynamic> json) {
    return HomeFeedVideo(
      videoUrl: _parseToString(json['video_url'] ?? json['url']),
      thumbnailUrl: _parseToString(json['thumbnail_url'] ?? json['thumbnail']),
      processingStatus: _parseToString(json['processing_status']),
      processingProgress: _parseToInt(json['processing_progress']),
      duration: _parseToDouble(json['duration']),
      fileSize: _parseToInt(json['file_size']),
      originalFileSize: _parseToInt(json['original_file_size']),
      width: _parseToInt(json['width']),
      height: _parseToInt(json['height']),
      fps: _parseToDouble(json['fps']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'video_url': videoUrl,
      'thumbnail_url': thumbnailUrl,
      'processing_status': processingStatus,
      'processing_progress': processingProgress,
      'duration': duration,
      'file_size': fileSize,
      'original_file_size': originalFileSize,
      'width': width,
      'height': height,
      'fps': fps,
    };
  }

  static int _parseToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return int.tryParse(value.toString()) ?? 0;
  }

  static double _parseToDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static String _parseToString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }
}

class HomeFeedLikeUser {
  final int id;
  final String username;
  final String? profileImage;

  HomeFeedLikeUser({
    required this.id,
    required this.username,
    this.profileImage,
  });

  String get firstLetter {
    return username.isNotEmpty ? username[0].toUpperCase() : '?';
  }

  factory HomeFeedLikeUser.fromJson(Map<String, dynamic> json) {
    String? profileImg =
        json['profile_picture_url']?.toString() ??
        json['profile_image']?.toString() ??
        json['avatar_url']?.toString();
    if (profileImg != null && profileImg.isNotEmpty) {
      if (!profileImg.startsWith('http') &&
          !profileImg.startsWith('data:image')) {
        if (profileImg.startsWith('/')) {
          profileImg = '${ApiConfig.baseUrlImage}$profileImg';
        } else {
          profileImg = '${ApiConfig.baseUrlImage}/$profileImg';
        }
      }
    }
    return HomeFeedLikeUser(
      id: _parseToInt(json['id'] ?? json['user_id']),
      username: _parseToString(json['username'] ?? json['name']),
      profileImage: profileImg,
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'username': username, 'profile_image': profileImage};
  }

  static int _parseToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return int.tryParse(value.toString()) ?? 0;
  }

  static String _parseToString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }
}

class HomeFeedUser {
  final String userid;
  final String? firstName;
  final String? lastName;
  final String username;
  final String? profileImage;
  final String? location;
  final bool isChasing;
  final bool isFollowing;

  HomeFeedUser({
    required this.userid,
    required this.username,
    required this.firstName,
    required this.lastName,
    this.profileImage,
    this.location,
    this.isChasing = false,
    this.isFollowing = false,
  });

  String get firstLetter {
    if (username.isEmpty) return 'P';
    return username[0].toUpperCase();
  }

  factory HomeFeedUser.fromJson(Map<String, dynamic> json) {
    String? profileImg = json['profile_image']?.toString() ??
        json['avatar_url']?.toString() ??
        json['profile_picture']?.toString() ??
        json['profile_picture_url']?.toString() ??
        json['profile_pic']?.toString();
    if (profileImg != null && profileImg.isNotEmpty) {
      if (!profileImg.startsWith('http') &&
          !profileImg.startsWith('data:image')) {
        if (profileImg.startsWith('/')) {
          profileImg = '${ApiConfig.baseUrlImage}$profileImg';
        } else {
          profileImg = '${ApiConfig.baseUrlImage}/$profileImg';
        }
      }
    }
    return HomeFeedUser(
      userid: _parseToString(json['userid'] ?? json['id'] ?? json['user_id']),
      firstName: _parseToString(json['first_name']),
      lastName: _parseToString(json['last_name']),
      username: _parseToString(json['username']),
      profileImage: profileImg,
      location: json['location']?.toString(),
      isChasing: json['is_chasing'] == true,
      isFollowing: json['is_following'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userid': userid,
      'first_name': firstName,
      'last_name': lastName,
      'username': username,
      'profile_image': profileImage,
      'location': location,
      'is_chasing': isChasing,
      'is_following': isFollowing,
    };
  }

  static String _parseToString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }
}

class HomeFeedPoll {
  final String id;
  final String question;
  final String type;
  final String pollType;
  final String vottingType;
  final int maxOptions;
  final List<HomeFeedPollOption> options;
  int totalVotes;
  final int? userVote;

  HomeFeedPoll({
    required this.id,
    required this.question,
    required this.type,
    required this.pollType,
    required this.vottingType,
    required this.maxOptions,
    required this.options,
    required this.totalVotes,
    this.userVote,
  });

  factory HomeFeedPoll.fromJson(Map<String, dynamic> json) {
    return HomeFeedPoll(
      id: _parseToString(json['id']),
      question: _parseToString(json['question']),
      type: _parseToString(json['type']),
      pollType: _parseToString(json['poll_type']),
      vottingType: _parseToString(json['voting_type'] ?? json['vote_type']),
      maxOptions: _parseToInt(json['max_options']),
      options: _parseList<HomeFeedPollOption>(
        json['options'],
        (item) => HomeFeedPollOption.fromJson(item),
      ),
      totalVotes: _parseToInt(json['total_votes']),
      userVote: json['user_vote'] != null
          ? _parseToInt(json['user_vote'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'question': question,
      'type': type,
      'poll_type': pollType,
      'voting_type': vottingType,
      'max_options': maxOptions,
      'options': options.map((option) => option.toJson()).toList(),
      'total_votes': totalVotes,
      'user_vote': userVote,
    };
  }

  static int _parseToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return int.tryParse(value.toString()) ?? 0;
  }

  static String _parseToString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  static List<T> _parseList<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (value == null) return [];
    if (value is! List) return [];

    List<T> result = [];
    for (var item in value) {
      try {
        if (item is Map) {
          result.add(fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        debugPrint('Error parsing list item: $e');
        continue;
      }
    }
    return result;
  }
}

class HomeFeedPollOption {
  final int id;
  final String? text;
  final PollOptionImage? image;
  int voteCount;
  final int originalVoteCount;
  final int score;
  double percentage;
  int rank1Count;
  int? rankPosition;
  final List<HomeFeedLikeUser> userList;

  HomeFeedPollOption({
    required this.id,
    this.text,
    this.image,
    required this.voteCount,
    required this.originalVoteCount,
    required this.score,
    required this.percentage,
    this.rank1Count = 0,
    this.rankPosition,
    required this.userList,
  });

  factory HomeFeedPollOption.fromJson(Map<String, dynamic> json) {
    final parsedVoteCount = _parseToInt(json['vote_count']);
    return HomeFeedPollOption(
      id: _parseToInt(json['id']),
      text: json['text']?.toString(),
      image: json['image'] is Map
          ? PollOptionImage.fromJson(
              Map<String, dynamic>.from(json['image'] as Map),
            )
          : null,
      voteCount: parsedVoteCount,
      originalVoteCount: parsedVoteCount,
      score: _parseToInt(json['score']),
      percentage: _parseToDouble(json['percentage']),
      userList: _parseList<HomeFeedLikeUser>(
        json['voters'] ?? json['user_list'],
        (item) => HomeFeedLikeUser.fromJson(item),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'image': image?.toJson(),
      'vote_count': voteCount,
      'score': score,
      'percentage': percentage,
      'user_list': userList.map((user) => user.toJson()).toList(),
    };
  }

  static double _parseToDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static int _parseToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return int.tryParse(value.toString()) ?? 0;
  }

  static List<T> _parseList<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (value == null) return [];
    if (value is! List) return [];

    List<T> result = [];
    for (var item in value) {
      try {
        if (item is Map) {
          result.add(fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        debugPrint('Error parsing list item: $e');
        continue;
      }
    }
    return result;
  }
}

class PollOptionImage {
  final int id;
  final String url;
  final String thumbnailUrl;
  final int order;
  final int voteCount;
  final List<HomeFeedLikeUser> userList;

  PollOptionImage({
    required this.id,
    required this.url,
    required this.thumbnailUrl,
    required this.order,
    required this.voteCount,
    required this.userList,
  });

  String resolvedUrl(String baseUrl) {
    if (url.isEmpty) return '';
    if (url.startsWith('http') || url.startsWith('data:image')) return url;
    if (url.startsWith('/')) return '$baseUrl$url';
    return '$baseUrl/$url';
  }

  String resolvedThumbnailUrl(String baseUrl) {
    if (thumbnailUrl.isEmpty) return '';
    if (thumbnailUrl.startsWith('http') ||
        thumbnailUrl.startsWith('data:image')) {
      return thumbnailUrl;
    }
    if (thumbnailUrl.startsWith('/')) return '$baseUrl$thumbnailUrl';
    return '$baseUrl/$thumbnailUrl';
  }

  factory PollOptionImage.fromJson(Map<String, dynamic> json) {
    return PollOptionImage(
      id: _parseToInt(json['id']),
      url: _parseToString(json['url']),
      thumbnailUrl: _parseToString(json['thumbnail_url']),
      order: _parseToInt(json['order']),
      voteCount: _parseToInt(json['vote_count']),
      userList: _parseList<HomeFeedLikeUser>(
        json['user_list'],
        (item) => HomeFeedLikeUser.fromJson(item),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'thumbnail_url': thumbnailUrl,
      'order': order,
      'vote_count': voteCount,
      'user_list': userList.map((user) => user.toJson()).toList(),
    };
  }

  static int _parseToInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return int.tryParse(value.toString()) ?? 0;
  }

  static String _parseToString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  static List<T> _parseList<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (value == null) return [];
    if (value is! List) return [];

    List<T> result = [];
    for (var item in value) {
      try {
        if (item is Map) {
          result.add(fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        debugPrint('Error parsing list item: $e');
        continue;
      }
    }
    return result;
  }
}
