// models/single_post/single_post_model.dart

import 'package:polzet_app/api/api_config.dart';
import 'package:polzet_app/models/posts/homefeed_posts_model.dart';

class SinglePostModel {
  final String id;
  final String firstName;
  final String lastName;
  final SinglePostUser user;
  final String profileImage;
  final String description;
  final String createdAt;
  final List<SinglePostPoll> polls;
  final List<SinglePostImage> images;
  final HomeFeedVideo? video;
  final List<SinglePostLike> viewLikes;
  final bool isLiked;
  bool isPolledByCurrentUser;
  final bool isSaved;
  final bool isBlocked;
  final String? locationName;
  final int commentsCount;
  final int likesCount;
  final String followingStatus;
  final int sharesCount;
  final SinglePostInspiredByPost? inspiredByPost;
  final int inspiredCount;
  final int repollCount;

  SinglePostModel({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.user,
    required this.profileImage,
    required this.description,
    required this.createdAt,
    required this.polls,
    required this.images,
    this.video,
    required this.viewLikes,
    required this.isLiked,
    required this.isPolledByCurrentUser,
    required this.isSaved,
    this.isBlocked = false,
    this.locationName,
    required this.commentsCount,
    required this.likesCount,
    required this.followingStatus,
    required this.sharesCount,
    this.inspiredByPost,
    this.inspiredCount = 0,
    this.repollCount = 0,
  });

  factory SinglePostModel.fromJson(Map<String, dynamic> json) {
    return SinglePostModel(
      id: (json['uuid'] ?? json['id'] ?? '').toString(),
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      user: json['user'] is Map
          ? SinglePostUser.fromJson(Map<String, dynamic>.from(json['user'] as Map))
          : SinglePostUser(
              uuid: (json['uuid'] ?? json['userid'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
              username: (json['user'] ?? '').toString(),
              profileImage: '',
            ),
      profileImage: (() {
        String profileImg = (json['profile_image'] ??
                json['profile_picture'] ??
                json['profile_picture_url'] ??
                json['avatar'] ??
                json['avatar_url'])
            ?.toString() ??
            '';
        if (profileImg.isNotEmpty && profileImg != 'null') {
          if (!profileImg.startsWith('http') &&
              !profileImg.startsWith('data:image') &&
              !profileImg.startsWith('assets/')) {
            if (profileImg.startsWith('/')) {
              profileImg = '${ApiConfig.baseUrlImage}$profileImg';
            } else {
              profileImg = '${ApiConfig.baseUrlImage}/$profileImg';
            }
          }
        } else {
          profileImg = '';
        }
        return profileImg;
      })(),
      description: json['description'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      polls:
          (json['polls'] as List<dynamic>?)
              ?.map((e) => SinglePostPoll.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      images:
          (json['images'] as List<dynamic>?)
              ?.map((e) => SinglePostImage.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      video: json['video'] is Map
          ? HomeFeedVideo.fromJson(
              Map<String, dynamic>.from(json['video'] as Map),
            )
          : null,
      viewLikes:
          (json['view_likes'] as List<dynamic>?)
              ?.map((e) => SinglePostLike.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      isLiked: json['is_liked'] == true ||
          json['is_liked'] == 1 ||
          json['is_liked'].toString().toLowerCase() == 'true',
      isPolledByCurrentUser: json['is_polled_by_current_user'] == true ||
          json['is_polled_by_current_user'] == 1 ||
          json['is_polled_by_current_user'].toString().toLowerCase() == 'true',
      isSaved: json['is_saved'] == true ||
          json['is_saved'] == 1 ||
          json['is_saved_by_current_user'] == true ||
          json['saved'] == true ||
          json['is_saved'].toString().toLowerCase() == 'true' ||
          json['is_saved_by_current_user'].toString().toLowerCase() == 'true' ||
          json['saved'].toString().toLowerCase() == 'true',
      isBlocked: json['is_blocked'] == true ||
          json['is_blocked'] == 1 ||
          json['is_blocked'].toString() == '1' ||
          json['is_blocked'].toString().toLowerCase() == 'true',
      locationName: json['location_name'] as String?,
      commentsCount: json['comments_count'] as int? ?? 0,
      likesCount: json['likes_count'] as int? ?? 0,
      followingStatus: json['following_status'] as String? ?? 'none',
      sharesCount: json['shares_count'] as int? ?? 0,
      inspiredByPost: json['inspired_by_post'] is Map
          ? SinglePostInspiredByPost.fromJson(
              Map<String, dynamic>.from(json['inspired_by_post'] as Map),
            )
          : null,
      inspiredCount: _toInt(json['inspired_count']),
      repollCount: _toInt(json['repoll_count']),
    );
  }

  static int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? (double.tryParse(value)?.toInt() ?? 0);
    return int.tryParse(value.toString()) ?? 0;
  }

  SinglePostModel copyWith({
    String? id,
    String? firstName,
    String? lastName,
    SinglePostUser? user,
    String? profileImage,
    String? description,
    String? createdAt,
    List<SinglePostPoll>? polls,
    List<SinglePostImage>? images,
    HomeFeedVideo? video,
    List<SinglePostLike>? viewLikes,
    bool? isLiked,
    bool? isPolledByCurrentUser,
    bool? isSaved,
    bool? isBlocked,
    String? locationName,
    int? commentsCount,
    int? likesCount,
    String? followingStatus,
    int? sharesCount,
    SinglePostInspiredByPost? inspiredByPost,
    int? inspiredCount,
    int? repollCount,
  }) {
    return SinglePostModel(
      id: id ?? this.id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      user: user ?? this.user,
      profileImage: profileImage ?? this.profileImage,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      polls: polls ?? this.polls,
      images: images ?? this.images,
      video: video ?? this.video,
      viewLikes: viewLikes ?? this.viewLikes,
      isLiked: isLiked ?? this.isLiked,
      isPolledByCurrentUser:
          isPolledByCurrentUser ?? this.isPolledByCurrentUser,
      isSaved: isSaved ?? this.isSaved,
      isBlocked: isBlocked ?? this.isBlocked,
      locationName: locationName ?? this.locationName,
      commentsCount: commentsCount ?? this.commentsCount,
      likesCount: likesCount ?? this.likesCount,
      followingStatus: followingStatus ?? this.followingStatus,
      sharesCount: sharesCount ?? this.sharesCount,
      inspiredByPost: inspiredByPost ?? this.inspiredByPost,
      inspiredCount: inspiredCount ?? this.inspiredCount,
      repollCount: repollCount ?? this.repollCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'first_name': firstName,
    'last_name': lastName,
    'user': user.toJson(),
    'profile_image': profileImage,
    'description': description,
    'created_at': createdAt,
    'polls': polls.map((e) => e.toJson()).toList(),
    'images': images.map((e) => e.toJson()).toList(),
    'video': video?.toJson(),
    'view_likes': viewLikes.map((e) => e.toJson()).toList(),
    'is_liked': isLiked,
    'is_polled_by_current_user': isPolledByCurrentUser,
    'is_saved': isSaved,
    'is_blocked': isBlocked,
    'location_name': locationName,
    'comments_count': commentsCount,
    'likes_count': likesCount,
    'following_status': followingStatus,
    'shares_count': sharesCount,
    'inspired_by_post': inspiredByPost?.toJson(),
    'inspired_count': inspiredCount,
    'repoll_count': repollCount,
  };

  bool get isImagePoll =>
      polls.isNotEmpty &&
      polls.every((p) => p.options.every((o) => o.image != null));

  bool get isTextPoll =>
      polls.isNotEmpty &&
      polls.every((p) => p.options.every((o) => o.text != null && o.image == null));
}

class SinglePostInspiredByPost {
  final String id;
  final String? publicId;
  final String username;
  final String? avatar;
  final String description;
  final int inspiredCount;
  final bool hasPoll;
  final String? primaryImage;

  SinglePostInspiredByPost({
    required this.id,
    this.publicId,
    required this.username,
    this.avatar,
    required this.description,
    this.inspiredCount = 0,
    this.hasPoll = false,
    this.primaryImage,
  });

  factory SinglePostInspiredByPost.fromJson(Map<String, dynamic> json) {
    String extractedUsername = '';
    String? extractedAvatar;

    if (json['author'] is Map) {
      final author = json['author'] as Map;
      extractedUsername = author['username']?.toString() ?? '';
      extractedAvatar =
          author['avatar']?.toString() ?? author['profile_image']?.toString();
    } else if (json['user'] is Map) {
      final user = json['user'] as Map;
      extractedUsername = user['username']?.toString() ?? '';
      extractedAvatar =
          user['avatar']?.toString() ?? user['profile_image']?.toString();
    }

    if (extractedUsername.isEmpty) {
      extractedUsername = json['username']?.toString() ?? '';
    }

    if (extractedAvatar == null || extractedAvatar.isEmpty) {
      extractedAvatar =
          json['avatar']?.toString() ?? json['profile_image']?.toString();
    }

    if (extractedAvatar != null && extractedAvatar.isNotEmpty) {
      if (!extractedAvatar.startsWith('http') &&
          !extractedAvatar.startsWith('data:image')) {
        if (extractedAvatar.startsWith('/')) {
          extractedAvatar = '${ApiConfig.baseUrlImage}$extractedAvatar';
        } else {
          extractedAvatar = '${ApiConfig.baseUrlImage}/$extractedAvatar';
        }
      }
    }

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

    return SinglePostInspiredByPost(
      id: json['id']?.toString() ?? '',
      publicId: json['public_id']?.toString(),
      username: extractedUsername,
      avatar: extractedAvatar,
      description: json['description']?.toString() ?? '',
      inspiredCount: json['inspired_count'] is int
          ? json['inspired_count'] as int
          : int.tryParse(json['inspired_count']?.toString() ?? '0') ?? 0,
      hasPoll: json['has_poll'] == true,
      primaryImage: imgUrl,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'public_id': publicId,
    'username': username,
    'avatar': avatar,
    'description': description,
    'inspired_count': inspiredCount,
    'has_poll': hasPoll,
    'primary_image': primaryImage,
  };
}


class SinglePostPoll {
  final String id;
  final String type;
  final String pollType;
  final String votingType;
  final bool isAnonymous;
  final Map<String, dynamic> settings;
  final String question;
  final int maxOptions;
  final List<SinglePostPollOption> options;
  String totalVotes;
  final int? userVote;

  SinglePostPoll({
    required this.id,
    required this.type,
    required this.pollType,
    required this.votingType,
    required this.isAnonymous,
    required this.settings,
    required this.question,
    required this.maxOptions,
    required this.options,
    required this.totalVotes,
    this.userVote,
  });

  factory SinglePostPoll.fromJson(Map<String, dynamic> json) {
    final String totalVotesVal = json['total_votes']?.toString() ?? '0';
    final List<SinglePostPollOption> optionsVal =
        (json['options'] as List<dynamic>?)
            ?.map(
              (e) => SinglePostPollOption.fromJson(e as Map<String, dynamic>),
            )
            .toList() ??
        [];
    return SinglePostPoll(
      id: json['id']?.toString() ?? '',
      type: json['type'] as String? ?? 'text',
      pollType: json['poll_type'] as String? ?? '',
      votingType:
          (json['voting_type'] ?? json['vote_type']) as String? ??
          'single_choice',
      isAnonymous: json['is_anonymous'] as bool? ?? false,
      settings: json['settings'] is Map
          ? Map<String, dynamic>.from(json['settings'] as Map)
          : {},
      question: json['question'] as String? ?? '',
      maxOptions: json['max_options'] as int? ?? 1,
      options: optionsVal,
      totalVotes: totalVotesVal,
      userVote: json['user_vote'] != null
          ? SinglePostModel._toInt(json['user_vote'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'poll_type': pollType,
    'voting_type': votingType,
    'is_anonymous': isAnonymous,
    'settings': settings,
    'question': question,
    'max_options': maxOptions,
    'options': options.map((e) => e.toJson()).toList(),
    'total_votes': totalVotes,
    'user_vote': userVote,
  };

  bool get hasVoted => userVote != null;
}


class SinglePostPollOption {
  final dynamic id;
  final String? text;
  final SinglePostPollImage? image;
  String voteCount;
  double percentage;
  final double score;
  final Map<String, dynamic> rankDistribution;
  final List<SinglePostVoter> voters;

  SinglePostPollOption({
    required this.id,
    this.text,
    this.image,
    required this.voteCount,
    required this.percentage,
    required this.score,
    required this.rankDistribution,
    required this.voters,
  });

  factory SinglePostPollOption.fromJson(Map<String, dynamic> json) {
    return SinglePostPollOption(
      id: json['id'],
      text: json['text'] as String?,
      image: json['image'] != null
          ? SinglePostPollImage.fromJson(json['image'] as Map<String, dynamic>)
          : null,
      voteCount: json['vote_count']?.toString() ?? '0',
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0.0,
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      rankDistribution: json['rank_distribution'] is Map
          ? Map<String, dynamic>.from(json['rank_distribution'] as Map)
          : {},
      voters:
          (json['voters'] as List<dynamic>?)
              ?.map((e) => SinglePostVoter.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'image': image?.toJson(),
    'vote_count': voteCount,
    'percentage': percentage,
    'score': score,
    'rank_distribution': rankDistribution,
    'voters': voters.map((e) => e.toJson()).toList(),
  };
}


class SinglePostPollImage {
  final dynamic id;
  final int order;
  final String url;
  final String thumbnailUrl;

  const SinglePostPollImage({
    required this.id,
    required this.order,
    required this.url,
    required this.thumbnailUrl,
  });

  factory SinglePostPollImage.fromJson(Map<String, dynamic> json) {
    return SinglePostPollImage(
      id: json['id'],
      order: json['order'] as int? ?? 0,
      url: json['url'] as String? ?? '',
      thumbnailUrl: json['thumbnail_url'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'order': order,
    'url': url,
    'thumbnail_url': thumbnailUrl,
  };

  String resolvedUrl(String baseUrl) {
    if (url.startsWith('http')) return url;
    return '$baseUrl$url';
  }

  String resolvedThumbnailUrl(String baseUrl) {
    if (thumbnailUrl.startsWith('http')) return thumbnailUrl;
    return '$baseUrl$thumbnailUrl';
  }
}


class SinglePostImage {
  final dynamic id;
  final int order;
  final String url;
  final String thumbnailUrl;

  const SinglePostImage({
    required this.id,
    required this.order,
    required this.url,
    required this.thumbnailUrl,
  });

  factory SinglePostImage.fromJson(Map<String, dynamic> json) {
    return SinglePostImage(
      id: json['id'],
      order: json['order'] as int? ?? 0,
      url: json['url'] as String? ?? '',
      thumbnailUrl: json['thumbnail_url'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'order': order,
    'url': url,
    'thumbnail_url': thumbnailUrl,
  };

  String resolvedUrl(String baseUrl) {
    if (url.startsWith('http')) return url;
    return '$baseUrl$url';
  }

  String resolvedThumbnailUrl(String baseUrl) {
    if (thumbnailUrl.startsWith('http')) return thumbnailUrl;
    return '$baseUrl$thumbnailUrl';
  }
}


class SinglePostVoter {
  final dynamic id;
  final String username;
  final String firstName;
  final String lastName;
  final String? profilePictureUrl;

  const SinglePostVoter({
    required this.id,
    required this.username,
    required this.firstName,
    required this.lastName,
    this.profilePictureUrl,
  });

  factory SinglePostVoter.fromJson(Map<String, dynamic> json) {
    return SinglePostVoter(
      id: json['id'],
      username: json['username'] as String? ?? '',
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      profilePictureUrl: json['profile_picture_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'first_name': firstName,
    'last_name': lastName,
    'profile_picture_url': profilePictureUrl,
  };

  String get displayName {
    final full = '$firstName $lastName'.trim();
    return full.isNotEmpty ? full : username;
  }

  String get initials {
    if (firstName.isNotEmpty && lastName.isNotEmpty) {
      return '${firstName[0]}${lastName[0]}'.toUpperCase();
    }
    return username.isNotEmpty ? username[0].toUpperCase() : '?';
  }
}


class SinglePostLike {
  final dynamic id;
  final String username;
  final String firstName;
  final String lastName;
  final String? profilePictureUrl;

  const SinglePostLike({
    required this.id,
    required this.username,
    required this.firstName,
    required this.lastName,
    this.profilePictureUrl,
  });

  factory SinglePostLike.fromJson(Map<String, dynamic> json) {
    return SinglePostLike(
      id: json['id'],
      username: json['username']?.toString() ?? '',
      firstName: json['first_name']?.toString() ?? '',
      lastName: json['last_name']?.toString() ?? '',
      profilePictureUrl: json['profile_picture_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'first_name': firstName,
    'last_name': lastName,
    'profile_picture_url': profilePictureUrl,
  };

  String get displayName {
    final full = '$firstName $lastName'.trim();
    return full.isNotEmpty ? full : username;
  }
}


class SinglePostUser {
  final String uuid;
  final String username;
  final String profileImage;

  const SinglePostUser({
    required this.uuid,
    required this.username,
    required this.profileImage,
  });

  factory SinglePostUser.fromJson(Map<String, dynamic> json) {
    String profileImg = (json['profile_image'] ??
            json['profile_picture'] ??
            json['profile_picture_url'] ??
            json['avatar'] ??
            json['avatar_url'])
        ?.toString() ??
        '';
    if (profileImg.isNotEmpty && profileImg != 'null') {
      if (!profileImg.startsWith('http') &&
          !profileImg.startsWith('data:image') &&
          !profileImg.startsWith('assets/')) {
        if (profileImg.startsWith('/')) {
          profileImg = '${ApiConfig.baseUrlImage}$profileImg';
        } else {
          profileImg = '${ApiConfig.baseUrlImage}/$profileImg';
        }
      }
    } else {
      profileImg = '';
    }
    return SinglePostUser(
      uuid: (json['uuid'] ?? json['userid'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
      username: json['username']?.toString() ?? '',
      profileImage: profileImg,
    );
  }

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'username': username,
    'profile_image': profileImage,
  };
}