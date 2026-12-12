// ignore_for_file: non_constant_identifier_names
import 'homefeed_posts_model.dart';
export 'homefeed_posts_model.dart' show InspiredByPost, InspiredByAuthor;

class UserPostResponse {
  final int count;
  final String? next;
  final String? previous;
  final List<UserPostModel> results;

  UserPostResponse({
    required this.count,
    this.next,
    this.previous,
    required this.results,
  });

  factory UserPostResponse.fromJson(Map<String, dynamic> json) {
    final root = json.containsKey('data') && json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final resultsList = (root['results'] ?? root['posts'] ?? json['results'] ?? json['posts']) as List<dynamic>?;

    return UserPostResponse(
      count: _toInt(root['count'] ?? json['count']),
      next: (root['next'] ?? json['next'])?.toString(),
      previous: (root['previous'] ?? json['previous'])?.toString(),
      results: resultsList
              ?.whereType<Map>()
              .map((e) => UserPostModel.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
    );
  }

  bool get hasNext => next != null && next!.isNotEmpty;

  // Filter only posts with images in polls
  List<UserPostModel> get postsWithImages {
    return results.where((post) => post.hasPollImages).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'count': count,
      'next': next,
      'previous': previous,
      'results': results.map((e) => e.toJson()).toList(),
    };
  }
}

class UserPostModel {
  final String id;
  final String user;
  final String? userFirstName;
  final String? userLastName;
  final String? userProfileImage;
  final String? userId;
  final String description;
  final DateTime createdAt;
  final List<PostImage> images;
  final String postType;
  final HomeFeedVideo? video;
  final List<UserPollQuestion> polls;
  final List<Comment> comments;
  final int likesCount;
  final bool isLiked;
  final int commentCount;
  final int sharesCount;
  final String locationName;
  bool is_polled_by_current_user;
  bool isSaved;
  final InspiredByPost? inspiredByPost;
  final int inspiredCount;
  final int repollCount;

  UserPostModel({
    required this.id,
    required this.user,
    this.userFirstName,
    this.userLastName,
    this.userProfileImage,
    this.userId,
    required this.description,
    required this.createdAt,
    required this.images,
    this.postType = '',
    this.video,
    required this.polls,
    required this.comments,
    required this.likesCount,
    required this.isLiked,
    required this.commentCount,
    required this.sharesCount,
    required this.locationName,
    required this.is_polled_by_current_user,
    this.isSaved = false,
    this.inspiredByPost,
    this.inspiredCount = 0,
    this.repollCount = 0,
  });

  factory UserPostModel.fromJson(Map<String, dynamic> json) {
    final userMap =
        json['user'] is Map ? Map<String, dynamic>.from(json['user'] as Map) : null;
    return UserPostModel(
      id: (json['uuid'] ?? json['id'] ?? '').toString(),
      user: userMap != null
          ? (userMap['username'] ?? '').toString()
          : (json['user'] ?? '').toString(),
      userFirstName: userMap != null
          ? userMap['first_name']?.toString()
          : json['first_name']?.toString(),
      userLastName: userMap != null
          ? userMap['last_name']?.toString()
          : json['last_name']?.toString(),
      userProfileImage: userMap != null
          ? (userMap['profile_image'] ??
                  userMap['avatar_url'] ??
                  userMap['profile_picture'] ??
                  userMap['profile_picture_url'] ??
                  userMap['profile_pic'])
              ?.toString()
          : (json['profile_image'] ??
                  json['avatar_url'] ??
                  json['profile_picture'] ??
                  json['profile_picture_url'] ??
                  json['profile_pic'])
              ?.toString(),
      userId: userMap != null
          ? (userMap['uuid'] ?? userMap['userid'] ?? userMap['id'] ?? '').toString()
          : (json['user_id'] ?? json['userid'] ?? '').toString(),
      description: json['description']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      images:
          (json['images'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => PostImage.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
      postType: (json['post_type'] ?? '').toString(),
      video: json['video'] is Map
          ? HomeFeedVideo.fromJson(
              Map<String, dynamic>.from(json['video'] as Map),
            )
          : null,
      polls:
          (json['polls'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => UserPollQuestion.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
      comments:
          (json['comments'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Comment.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
      likesCount: _toInt(json['likes_count']),
      isLiked: _parseBool(json['is_liked'] ?? json['is_liked_by_current_user']),
      commentCount: _toInt(json['comments_count'] ?? json['comment_count']),
      sharesCount: _toInt(json['shares_count']),
      is_polled_by_current_user: _parseBool(json['is_polled_by_current_user']),
      isSaved: _parseBool(json['is_saved'] ?? json['is_saved_by_current_user']),
      locationName: json['location_name']?.toString() ?? '',
      inspiredByPost: json['inspired_by_post'] is Map
          ? InspiredByPost.fromJson(
              Map<String, dynamic>.from(json['inspired_by_post'] as Map),
            )
          : null,
      inspiredCount: _toInt(json['inspired_count']),
      repollCount: _toInt(json['repoll_count']),
    );
  }

  static bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    return false;
  }

  int get commentsCount => comments.isNotEmpty ? comments.length : commentCount;

  bool get hasVideo => video != null && video!.hasVideoContent;

  bool get hasPostContent =>
      images.isNotEmpty || hasVideo || description.trim().isNotEmpty;

  bool get hasPollImages {
    final isPolzetAi = user.trim().toLowerCase() == 'polzet_ai';
    return (isPolzetAi && images.isNotEmpty) ||
        images.isNotEmpty ||
        polls.any(
          (poll) => poll.options.any((option) => option.image != null),
        );
  }

  bool get isImagePoll {
    final isPolzetAi = user.trim().toLowerCase() == 'polzet_ai';
    return (isPolzetAi && images.isNotEmpty) ||
        images.isNotEmpty ||
        (polls.isNotEmpty &&
            polls.any((p) => p.options.any((o) => o.image != null)));
  }

  bool get isTextPoll {
    final isPolzetAi = user.trim().toLowerCase() == 'polzet_ai';
    if (isPolzetAi && images.isNotEmpty) return false;
    if (images.isNotEmpty) return false;
    return polls.isNotEmpty &&
        polls.every((p) => p.options.every((o) => o.text != null && o.image == null));
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user': user,
      'description': description,
      'created_at': createdAt.toIso8601String(),
      'images': images.map((e) => e.toJson()).toList(),
      'post_type': postType,
      if (video != null) 'video': video!.toJson(),
      'polls': polls.map((e) => e.toJson()).toList(),
      'comments': comments.map((e) => e.toJson()).toList(),
      'likes_count': likesCount,
      'comments_count': commentCount,
      'shares_count': sharesCount,
      'is_liked': isLiked,
      'is_saved': isSaved,
      'location_name': locationName,
      if (inspiredByPost != null) 'inspired_by_post': inspiredByPost!.toJson(),
      'inspired_count': inspiredCount,
      'repoll_count': repollCount,
    };
  }

  UserPostModel copyWith({
    String? id,
    String? user,
    String? userFirstName,
    String? userLastName,
    String? userProfileImage,
    String? userId,
    String? description,
    DateTime? createdAt,
    List<PostImage>? images,
    String? postType,
    HomeFeedVideo? video,
    List<UserPollQuestion>? polls,
    List<Comment>? comments,
    int? likesCount,
    int? commentCount,
    int? sharesCount,
    bool? isLiked,
    bool? is_polled_by_current_user,
    bool? isSaved,
    String? locationName,
    InspiredByPost? inspiredByPost,
    int? inspiredCount,
    int? repollCount,
  }) {
    return UserPostModel(
      id: id ?? this.id,
      user: user ?? this.user,
      userFirstName: userFirstName ?? this.userFirstName,
      userLastName: userLastName ?? this.userLastName,
      userProfileImage: userProfileImage ?? this.userProfileImage,
      userId: userId ?? this.userId,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      images: images ?? this.images,
      postType: postType ?? this.postType,
      video: video ?? this.video,
      polls: polls ?? this.polls,
      comments: comments ?? this.comments,
      likesCount: likesCount ?? this.likesCount,
      commentCount: commentCount ?? this.commentCount,
      sharesCount: sharesCount ?? this.sharesCount,
      isLiked: isLiked ?? this.isLiked,
      is_polled_by_current_user:
          is_polled_by_current_user ?? this.is_polled_by_current_user,
      isSaved: isSaved ?? this.isSaved,
      locationName: locationName ?? this.locationName,
      inspiredByPost: inspiredByPost ?? this.inspiredByPost,
      inspiredCount: inspiredCount ?? this.inspiredCount,
      repollCount: repollCount ?? this.repollCount,
    );
  }
}

class PostImage {
  final int id;
  final String url;
  final String thumbnailUrl;
  final int order;
  final int voteCount;

  PostImage({
    required this.id,
    required this.url,
    required this.thumbnailUrl,
    required this.order,
    required this.voteCount,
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

  factory PostImage.fromJson(Map<String, dynamic> json) {
    return PostImage(
      id: _toInt(json['id']),
      url: (json['url'] ?? '').toString(),
      thumbnailUrl: (json['thumbnail_url'] ?? '').toString(),
      order: _toInt(json['order']),
      voteCount: _toInt(json['vote_count']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'thumbnail_url': thumbnailUrl,
      'order': order,
      'vote_count': voteCount,
    };
  }
}

class UserPollQuestion {
  final String id;
  final String question;
  final String type;
  final String pollType;
  final String vottingType;
  final int maxOptions;
  final List<UserPollOption> options;
  String totalVotes;
  final int? userVote;

  UserPollQuestion({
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

  factory UserPollQuestion.fromJson(Map<String, dynamic> json) {
    final List<UserPollOption> optionsVal = (json['options'] as List<dynamic>?)
            ?.whereType<Map>()
            .map((e) => UserPollOption.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        [];

    String totalVotesVal = json['total_votes']?.toString() ?? '0';
    if (totalVotesVal == '0' || totalVotesVal.isEmpty) {
      int sum = 0;
      for (var option in optionsVal) {
        sum += int.tryParse(option.voteCount) ?? 0;
      }
      if (sum > 0) {
        totalVotesVal = sum.toString();
      }
    }

    for (var option in optionsVal) {
      option.voteCount = totalVotesVal;
    }

    return UserPollQuestion(
      id: (json['id'] ?? '').toString(),
      question: (json['question'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      pollType: (json['poll_type'] ?? '').toString(),
      vottingType: (json['voting_type'] ??
              json['votting_type'] ??
              json['vote_type'] ??
              '')
          .toString(),
      maxOptions: _toInt(json['max_options']),
      options: optionsVal,
      totalVotes: totalVotesVal,
      userVote: _toIntNullable(json['user_vote']),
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
      'options': options.map((e) => e.toJson()).toList(),
      'total_votes': totalVotes,
      'user_vote': userVote,
    };
  }
}

class UserPollOption {
  final int id;
  final String? text;
  final PollOptionImage? image;
  String voteCount;
  double percentage;
  final List<dynamic> voters;

  UserPollOption({
    required this.id,
    this.text,
    this.image,
    required this.voteCount,
    required this.percentage,
    required this.voters,
  });

  factory UserPollOption.fromJson(Map<String, dynamic> json) {
    final imageVal = (json['image'] is Map)
        ? PollOptionImage.fromJson(Map<String, dynamic>.from(json['image'] as Map))
        : null;
    return UserPollOption(
      id: _toInt(json['id']),
      text: json['text']?.toString(),
      image: imageVal,
      voteCount: json['vote_count']?.toString() ?? '0',
      percentage: (json['percentage'] is num)
          ? (json['percentage'] as num).toDouble()
          : (double.tryParse(json['percentage']?.toString() ?? '0') ?? 0.0),
      voters: json['voters'] as List<dynamic>? ?? [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'image': image?.toJson(),
      'vote_count': voteCount,
      'percentage': percentage,
      'voters': voters,
    };
  }
}

class PollOptionImage {
  final int id;
  final int order;
  final String url;
  final String thumbnailUrl;

  PollOptionImage({
    required this.id,
    required this.order,
    required this.url,
    required this.thumbnailUrl,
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
      id: _toInt(json['id']),
      order: _toInt(json['order']),
      url: (json['url'] ?? '').toString(),
      thumbnailUrl: (json['thumbnail_url'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order': order,
      'url': url,
      'thumbnail_url': thumbnailUrl,
    };
  }
}

class Comment {
  final int? id;
  final String? user;
  final String? text;
  final DateTime? createdAt;

  Comment({this.id, this.user, this.text, this.createdAt});

  factory Comment.fromJson(Map<String, dynamic> json) {
    String? userStr;
    final userVal = json['user'];
    if (userVal is Map) {
      userStr = userVal['username']?.toString() ??
          userVal['name']?.toString() ??
          userVal['id']?.toString() ??
          userVal['uuid']?.toString();
    } else if (userVal != null) {
      userStr = userVal.toString();
    }
    return Comment(
      id: _toIntNullable(json['id']),
      user: userStr,
      text: json['text']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user': user,
      'text': text,
      'created_at': createdAt?.toIso8601String(),
    };
  }
}

int? _toIntNullable(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is String) return int.tryParse(value);
  return int.tryParse(value.toString());
}

int _toInt(dynamic value, {int defaultValue = 0}) {
  if (value == null) return defaultValue;
  if (value is int) return value;
  if (value is String) return int.tryParse(value) ?? defaultValue;
  return int.tryParse(value.toString()) ?? defaultValue;
}
