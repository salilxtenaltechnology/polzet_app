// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:polzet_app/core/themes/app_text_styles.dart';
import 'package:polzet_app/widgets/appbar/common_appbar.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../api/api_config.dart';
import '../../../../../api/api_service.dart';
import '../../../../../api/services/link/deeplink_generator_service.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_radius.dart';
import '../../../../../core/themes/app_text_colors.dart';
import '../../../../../core/utils/bottomsheet_util.dart';
import '../../../../../gen/assets.gen.dart';
import '../../../../../provider/user_provider.dart';
import '../../../../../widgets/show_toast.dart';

class SharePollScreen extends StatefulWidget {
  final String? question;
  final List<String>? options;
  final List<dynamic>? images;
  final String? postId;
  final String? shareLink;
  final String? username;
  final String? pollType;

  const SharePollScreen({
    super.key,
    this.question,
    this.options,
    this.images,
    this.postId,
    this.shareLink,
    this.username,
    this.pollType,
  });

  @override
  State<SharePollScreen> createState() => _SharePollScreenState();
}

class _SharePollScreenState extends State<SharePollScreen>
    with SingleTickerProviderStateMixin {
  String? _resolvedPostId;
  String? _resolvedShareLink;
  String? _resolvedQuestion;
  List<dynamic>? _resolvedImages;
  List<String>? _resolvedOptions;
  String? _resolvedPollType;

  late final AnimationController _animController;
  late final Animation<double> _circleScale;
  late final Animation<double> _checkScale;
  late final Animation<double> _ringScale;
  late final Animation<double> _ringFade;
  late final Animation<double> _confettiProgress;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;

  @override
  void initState() {
    super.initState();
    _resolvedPostId = widget.postId;
    _resolvedShareLink = widget.shareLink;
    _resolvedQuestion = widget.question;
    _resolvedImages =
        widget.images != null ? List<dynamic>.from(widget.images!) : null;
    _resolvedOptions =
        widget.options != null ? List<String>.from(widget.options!) : null;
    _resolvedPollType = widget.pollType;

    if (_resolvedPostId == null ||
        _resolvedPostId!.trim().isEmpty ||
        ((widget.pollType == 'image') &&
            (_resolvedImages == null || _resolvedImages!.isEmpty)) ||
        ((widget.pollType == 'battle' ||
                widget.pollType == 'this_or_that' ||
                widget.pollType == 'hot_take' ||
                widget.pollType == 'anonymous') &&
            (_resolvedImages == null || _resolvedImages!.isEmpty) &&
            (_resolvedOptions == null || _resolvedOptions!.isEmpty))) {
      _fetchLatestPostId();
    }

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );

    _circleScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.40, curve: Curves.easeOutBack),
      ),
    );

    _checkScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.20, 0.60, curve: Curves.elasticOut),
      ),
    );

    _ringScale = Tween<double>(begin: 0.7, end: 1.6).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.15, 0.75, curve: Curves.easeOut),
      ),
    );

    _ringFade = Tween<double>(begin: 0.65, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.20, 0.80, curve: Curves.easeOut),
      ),
    );

    _confettiProgress = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.12, 0.95, curve: Curves.easeOutCubic),
    );

    _textFade = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.35, 0.80, curve: Curves.easeOut),
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.35, 0.80, curve: Curves.easeOutBack),
      ),
    );

    // Play once on screen open
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _fetchLatestPostId() async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final username = widget.username ?? userProvider.username ?? '';
    if (username.isNotEmpty) {
      try {
        final res = await ApiService().fetchUserPostsResponse(username, page: 1);
        if (res.results.isNotEmpty && mounted) {
          final latestPost = res.results.first;
          setState(() {
            if (_resolvedPostId == null || _resolvedPostId!.trim().isEmpty) {
              _resolvedPostId = latestPost.id.trim();
              _resolvedShareLink = DeepLinkService.generatePostLink(
                username,
                _resolvedPostId!,
              );
            }
            if (_resolvedPollType == null || _resolvedPollType!.trim().isEmpty) {
              if (latestPost.polls.isNotEmpty &&
                  latestPost.polls.first.pollType.trim().isNotEmpty) {
                _resolvedPollType = latestPost.polls.first.pollType.trim();
              }
            }
            if (_resolvedImages == null || _resolvedImages!.isEmpty) {
              final fetchedImages = <dynamic>[];
              for (var p in latestPost.polls) {
                for (var o in p.options) {
                  if (o.image != null) {
                    fetchedImages.add(o.image);
                  }
                }
              }
              if (fetchedImages.isEmpty && latestPost.images.isNotEmpty) {
                fetchedImages.addAll(latestPost.images);
              }
              if (fetchedImages.isNotEmpty) {
                _resolvedImages = fetchedImages;
              }
            }
            if (_resolvedQuestion == null || _resolvedQuestion!.trim().isEmpty) {
              if (latestPost.polls.isNotEmpty &&
                  latestPost.polls.first.question.trim().isNotEmpty) {
                _resolvedQuestion = latestPost.polls.first.question;
              }
            }
            if (_resolvedOptions == null || _resolvedOptions!.isEmpty) {
              if (latestPost.polls.isNotEmpty) {
                final fetchedOptions = latestPost.polls.first.options
                    .map((o) => o.text ?? '')
                    .where((t) => t.trim().isNotEmpty)
                    .toList();
                if (fetchedOptions.isNotEmpty) {
                  _resolvedOptions = fetchedOptions;
                }
              }
            }
          });
        }
      } catch (e) {
        debugPrint('Error fetching latest post id in SharePollScreen: $e');
      }
    }
  }

  Future<String> _getShareLink() async {
    if (_resolvedShareLink != null && _resolvedShareLink!.trim().isNotEmpty) {
      return _resolvedShareLink!.trim();
    }
    if (widget.shareLink != null && widget.shareLink!.trim().isNotEmpty) {
      return widget.shareLink!.trim();
    }

    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final resolvedUsername = widget.username ?? userProvider.username ?? '';

    String postId = (_resolvedPostId ?? widget.postId ?? '').trim();

    if (postId.isEmpty && resolvedUsername.isNotEmpty) {
      try {
        final res = await ApiService().fetchUserPostsResponse(
          resolvedUsername,
          page: 1,
        );
        if (res.results.isNotEmpty) {
          postId = res.results.first.id.trim();
          _resolvedPostId = postId;
        }
      } catch (e) {
        debugPrint('Error fetching post id in SharePollScreen: $e');
      }
    }

    final link = postId.isNotEmpty
        ? DeepLinkService.generatePostLink(resolvedUsername, postId)
        : (resolvedUsername.isNotEmpty
            ? DeepLinkService.generatePostLink(resolvedUsername, '0')
            : '');

    if (link.isNotEmpty) {
      _resolvedShareLink = link;
    }
    return link;
  }

  Future<void> _shareToWhatsApp() async {
    final shareLink = await _getShareLink();
    if (shareLink.isEmpty) return;
    final text = Uri.encodeComponent(shareLink);

    // Try deep link first (opens WhatsApp directly)
    final whatsappUri = Uri.parse('whatsapp://send?text=$text');
    // Fallback universal link
    final fallbackUri = Uri.parse('https://wa.me/?text=$text');

    try {
      bool launched = await launchUrl(
        whatsappUri,
        mode: LaunchMode.externalNonBrowserApplication,
      );

      if (!launched) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      // Deep link failed, try universal link
      try {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        showToast(message: 'Could not open WhatsApp');
      }
    }
  }

  Future<void> _shareToInstagram() async {
    final shareLink = await _getShareLink();
    if (shareLink.isEmpty) return;
    final url = Uri.parse('instagram://');
    final fallbackUrl = Uri.parse('https://www.instagram.com/');

    try {
      await Clipboard.setData(ClipboardData(text: shareLink));

      bool launched = false;
      try {
        launched = await launchUrl(
          url,
          mode: LaunchMode.externalNonBrowserApplication,
        );
      } catch (_) {
        // Ignored, will try fallback below
      }

      if (!launched) {
        try {
          launched = await launchUrl(
            fallbackUrl,
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {
          launched = false;
        }
      }

      if (!launched) {
        showToast(message: 'Instagram is not installed');
      } else {
        showToast(message: 'Link copied! Paste it in Instagram.');
      }
    } catch (_) {
      showToast(message: 'Instagram is not installed');
    }
  }

  Future<void> _shareToTelegram() async {
    final shareLink = await _getShareLink();
    if (shareLink.isEmpty) return;
    final text = Uri.encodeComponent(shareLink);

    // Try deep link first (opens Telegram directly)
    final telegramUri = Uri.parse('tg://msg_url?url=$text');
    final telegramFallbackDeepLink = Uri.parse('tg://msg?text=$text');
    // Fallback universal link
    final fallbackUri = Uri.parse('https://t.me/share/url?url=$text');

    try {
      bool launched = await launchUrl(
        telegramUri,
        mode: LaunchMode.externalNonBrowserApplication,
      );

      if (!launched) {
        launched = await launchUrl(
          telegramFallbackDeepLink,
          mode: LaunchMode.externalNonBrowserApplication,
        );
      }

      if (!launched) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      // Deep link failed, try universal link
      try {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        showToast(message: 'Could not open Telegram');
      }
    }
  }

  Future<void> _shareToFacebook() async {
    final shareLink = await _getShareLink();
    if (shareLink.isEmpty) return;
    final encodedUrl = Uri.encodeComponent(shareLink);

    // Try deep link first
    final fbAppUri = Uri.parse(
      'fb://facewebmodal/f?href=https://www.facebook.com/sharer/sharer.php?u=$encodedUrl',
    );
    // Fallback universal link
    final fallbackUri = Uri.parse(
      'https://www.facebook.com/sharer/sharer.php?u=$encodedUrl',
    );

    try {
      await Clipboard.setData(ClipboardData(text: shareLink));

      bool launched = false;
      try {
        launched = await launchUrl(
          fbAppUri,
          mode: LaunchMode.externalNonBrowserApplication,
        );
      } catch (_) {
        // Ignored, will try fallback below
      }

      if (!launched) {
        try {
          launched = await launchUrl(
            fallbackUri,
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {
          launched = false;
        }
      }

      if (!launched) {
        showToast(message: 'Could not open Facebook');
      }
    } catch (_) {
      showToast(message: 'Could not open Facebook');
    }
  }

  Future<void> _shareToTwitter() async {
    final shareLink = await _getShareLink();
    if (shareLink.isEmpty) return;
    final text = Uri.encodeComponent(shareLink);

    // Try deep link first (opens Twitter/X app directly)
    final twitterAppUri = Uri.parse('twitter://post?message=$text');
    final twitterTweetUri = Uri.parse('twitter://tweet?text=$text');
    // Fallback universal link
    final fallbackUri = Uri.parse('https://twitter.com/intent/tweet?url=$text');

    try {
      bool launched = await launchUrl(
        twitterAppUri,
        mode: LaunchMode.externalNonBrowserApplication,
      );

      if (!launched) {
        launched = await launchUrl(
          twitterTweetUri,
          mode: LaunchMode.externalNonBrowserApplication,
        );
      }

      if (!launched) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      // Deep link failed, try universal link
      try {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        showToast(message: 'Could not open Twitter');
      }
    }
  }

  Future<void> _handleShareWithFriends() async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final resolvedUsername = widget.username ?? userProvider.username ?? '';
    final postLink = await _getShareLink();
    final postId = (_resolvedPostId ?? widget.postId ?? '').trim();

    if (!mounted) return;

    BottomSheetUtils.showShareBottomSheet(
      context: context,
      shareLink: postLink,
      username: resolvedUsername,
      postId: postId,
      showShareOptions: false,
    );
  }
  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final String pollQuestion =
        _resolvedQuestion != null && _resolvedQuestion!.trim().isNotEmpty
            ? _resolvedQuestion!.trim()
            : (widget.question != null && widget.question!.trim().isNotEmpty
                ? widget.question!.trim()
                : 'What is your opinion on the new policy changes?');
    final List<String> pollOptions =
        _resolvedOptions != null && _resolvedOptions!.isNotEmpty
            ? _resolvedOptions!
            : (widget.options != null && widget.options!.isNotEmpty
                ? widget.options!
                : const ['Yes', 'No']);
    final currentPollType = _resolvedPollType ?? widget.pollType;
    final bool isBattlePoll = currentPollType == 'battle';
    final bool isThisOrThatPoll = currentPollType == 'this_or_that';
    final bool isHotTakePoll = currentPollType == 'hot_take';
    final bool isAnonymousPoll = currentPollType == 'anonymous';
    final bool isComparisonPoll = isBattlePoll || isThisOrThatPoll;
    final String badgeText = isThisOrThatPoll ? 'Or' : 'Vs';

    final List<dynamic> pollImages =
        (_resolvedImages != null && _resolvedImages!.isNotEmpty)
            ? _resolvedImages!
            : (widget.images != null && widget.images!.isNotEmpty
                ? widget.images!
                : const []);
    final bool hasImages = pollImages.isNotEmpty;
    final bool hasExplicitOptions = (widget.options != null &&
            widget.options!.any((o) => o.trim().isNotEmpty)) ||
        (_resolvedOptions != null &&
            _resolvedOptions!.any((o) => o.trim().isNotEmpty));
    final bool isImagePoll = !isComparisonPoll &&
        !isHotTakePoll &&
        !isAnonymousPoll &&
        ((currentPollType == 'image') ||
            (_resolvedImages != null && _resolvedImages!.isNotEmpty) ||
            (widget.images != null && widget.images!.isNotEmpty));

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: CommonAppBar(
        title: 'Polzet',
        onBack: () => Navigator.of(context).pop(true),
      ),
      body: SingleChildScrollView(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Animated green mark with party pop celebration
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  height: 120,
                  width: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // Confetti / party pop burst
                      AnimatedBuilder(
                        animation: _animController,
                        builder: (_, __) => CustomPaint(
                          size: const Size(120, 120),
                          painter: _PartyPopPainter(
                            progress: _confettiProgress.value,
                          ),
                        ),
                      ),

                      // Expanding green pulse ring (radiates once)
                      AnimatedBuilder(
                        animation: _animController,
                        builder: (_, __) {
                          if (_ringFade.value <= 0.01) {
                            return const SizedBox.shrink();
                          }
                          return Transform.scale(
                            scale: _ringScale.value,
                            child: Container(
                              height: 65,
                              width: 65,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFF16C66A)
                                      .withOpacity(_ringFade.value),
                                  width: 2.5,
                                ),
                              ),
                            ),
                          );
                        },
                      ),

                      // Green circular checkmark with spring bounce
                      ScaleTransition(
                        scale: _circleScale,
                        child: Container(
                          height: 65,
                          width: 65,
                          decoration: BoxDecoration(
                            color: const Color(0xFF16C66A),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color:
                                    const Color(0xFF16C66A).withOpacity(0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ScaleTransition(
                            scale: _checkScale,
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 45,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SlideTransition(
                  position: _textSlide,
                  child: FadeTransition(
                    opacity: _textFade,
                    child: Column(
                      children: [
                        Text(
                          'Your poll is live! 🎉',
                          style: AppTextStyles.bodyText.copyWith(
                            color: Theme.of(context).colorScheme.onBackground,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Invite others to vote and share their opinions.',
                          style: AppTextStyles.bodyText.copyWith(
                            color: txt.body,
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 20),
                  padding: const EdgeInsets.all(12),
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
                      Text(
                        pollQuestion,
                        style: AppTextStyles.bodyText.copyWith(
                          color: txt.heading,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (isHotTakePoll)
                        _buildHotTakePollPreview(
                          context,
                          isDarkMode,
                          pollImages,
                        )
                      else if (isComparisonPoll)
                        _buildBattlePollPreview(
                          context,
                          isDarkMode,
                          txt,
                          pollOptions,
                          pollImages,
                          badgeText: badgeText,
                        )
                      else if (isAnonymousPoll) ...[
                        if (hasImages)
                          Container(
                            margin: const EdgeInsets.only(top: 12),
                            height: 160,
                            width: double.infinity,
                            child: _buildImagesStack(pollImages),
                          ),
                        if (hasExplicitOptions || !hasImages)
                          ...pollOptions
                              .where((opt) => opt.trim().isNotEmpty)
                              .map(
                                (option) => Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(top: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6.5,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.card),
                                    border: Border.all(
                                      color:
                                          Theme.of(context).colorScheme.outline,
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    option,
                                    style: AppTextStyles.subText.copyWith(
                                      color: txt.title,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                      ]
                      else if (isImagePoll)
                        Container(
                          margin: const EdgeInsets.only(top: 12),
                          height: 160,
                          width: double.infinity,
                          child: (_resolvedImages != null &&
                                  _resolvedImages!.isNotEmpty)
                              ? _buildImagesStack(_resolvedImages!)
                              : Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ),
                        )
                      else
                        ...pollOptions.map(
                          (option) => Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6.5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.card),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outline,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              option,
                              style: AppTextStyles.subText.copyWith(
                                color: txt.title,
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: _handleShareWithFriends,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(top: 15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F7),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          height: 46,
                          width: 46,
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.onPrimary.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.people_alt_rounded,
                            color: AppColors.primaryColor,
                            size: 25,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Share with Friends',
                                style: AppTextStyles.bodyText.copyWith(
                                  color: txt.title,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                'Send to your Polzet friends or recent chats',
                                style: AppTextStyles.bodyText.copyWith(
                                  fontSize: 12,
                                  color: txt.muted,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Text(
                      'Share social networks',
                      style: AppTextStyles.bodyText.copyWith(
                        color: Theme.of(context).colorScheme.onBackground,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    GestureDetector(
                      onTap: _shareToWhatsApp,
                      child: Container(
                        height: 50,
                        width: 50,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF3F4F7),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: FaIcon(
                            FontAwesomeIcons.whatsapp,
                            color: Color(0xFF25D366),
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _shareToInstagram,
                      child: Container(
                        height: 50,
                        width: 50,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF3F4F7),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: FaIcon(
                            FontAwesomeIcons.instagram,
                            color: Color(0xFFE1306C),
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _shareToTelegram,
                      child: Container(
                        height: 50,
                        width: 50,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF3F4F7),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: FaIcon(
                            FontAwesomeIcons.telegram,
                            color: Color(0xFF0088CC),
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _shareToFacebook,
                      child: Container(
                        height: 50,
                        width: 50,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF3F4F7),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: FaIcon(
                            FontAwesomeIcons.facebook,
                            color: Color(0xFF1877F2),
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _shareToTwitter,
                      child: Container(
                        height: 50,
                        width: 50,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF3F4F7),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: FaIcon(
                            FontAwesomeIcons.xTwitter,
                            color: Colors.black,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context, true);
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    height: 50,
                    margin: const EdgeInsets.only(top: 40),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(255, 243, 243, 249),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Maybe Later',
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: txt.body,
                      ),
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
  Widget _buildHotTakePollPreview(
    BuildContext context,
    bool isDarkMode,
    List<dynamic> images,
  ) {
    final firstImage = images.isNotEmpty ? images.first : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (firstImage != null)
          Container(
            margin: const EdgeInsets.only(top: 12),
            height: 160,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(
                color: Theme.of(context).colorScheme.outline,
                width: 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: _buildSingleImage(firstImage),
            ),
          ),
        Container(
          margin: const EdgeInsets.only(top: 12),
          height: 50,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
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
                  child: Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          Assets.images.icAgree.path,
                          height: 22,
                          width: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Agree',
                          style: AppTextStyles.sectionHeading.copyWith(
                            color: isDarkMode
                                ? const Color(0xFF10B981)
                                : const Color(0xFF059669),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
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
                  child: Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          Assets.images.icDisagree.path,
                          height: 22,
                          width: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Disagree',
                          style: AppTextStyles.sectionHeading.copyWith(
                            color: isDarkMode
                                ? const Color(0xFFE53E3E)
                                : const Color(0xFFC81E1E),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBattlePollPreview(
    BuildContext context,
    bool isDarkMode,
    AppTextColors txt,
    List<String> pollOptions,
    List<dynamic> battleImages, {
    String badgeText = 'Vs',
  }) {
    if (battleImages.isNotEmpty) {
      final firstImage = battleImages[0];
      final secondImage = battleImages.length > 1 ? battleImages[1] : null;
      final option1 = pollOptions.isNotEmpty ? pollOptions[0].trim() : '';
      final option2 = pollOptions.length > 1 ? pollOptions[1].trim() : '';

      return Container(
        margin: const EdgeInsets.only(top: 12),
        height: 160,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.onPrimary.withOpacity(0.10),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _buildSingleImage(firstImage),
                          if (option1.isNotEmpty) ...[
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
                            Positioned(
                              bottom: 5,
                              left: 8,
                              right: 8,
                              child: Text(
                                option1,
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
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.onPrimary.withOpacity(0.10),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (secondImage != null)
                            _buildSingleImage(secondImage)
                          else
                            _buildImagePlaceholder(),
                          if (option2.isNotEmpty) ...[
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
                            Positioned(
                              bottom: 5,
                              left: 8,
                              right: 8,
                              child: Text(
                                option2,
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
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Center(
              child: _buildVsBadge(isDarkMode, text: badgeText),
            ),
          ],
        ),
      );
    } else {
      final option1 =
          pollOptions.isNotEmpty ? pollOptions[0].trim() : 'Option 1';
      final option2 =
          pollOptions.length > 1 ? pollOptions[1].trim() : 'Option 2';

      return Container(
        margin: const EdgeInsets.only(top: 12),
        height: 60,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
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
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: Text(
                      option1,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.sectionHeading.copyWith(
                        color: txt.title,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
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
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: Text(
                      option2,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.sectionHeading.copyWith(
                        color: txt.title,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Center(
              child: _buildVsBadge(isDarkMode, text: badgeText),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildVsBadge(bool isDarkMode, {String text = 'Vs'}) {
    return Container(
      width: 36,
      height: 36,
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
          color: isDarkMode ? const Color(0xFF2E323D) : const Color(0xFFE5E7EB),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(
          color: isDarkMode ? Colors.black : Colors.white,
          fontStyle: FontStyle.italic,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildImagesStack(List<dynamic> images) {
    final displayImages = images.take(4).toList();
    final n = displayImages.length;
    if (n == 0) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        final cardWidth = n == 1
            ? w
            : (n == 2
                ? w * 0.58
                : (n == 3 ? w * 0.54 : w * 0.50));
        final spacing = n > 1 ? (w - cardWidth) / (n - 1) : 0.0;

        return SizedBox(
          height: h,
          width: w,
          child: Stack(
            children: displayImages
                .asMap()
                .entries
                .map<Widget>((entry) {
                  final i = entry.key;
                  final img = entry.value;

                  return Positioned(
                    left: i * spacing,
                    top: 0,
                    bottom: 0,
                    width: cardWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline,
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        child: _buildSingleImage(img),
                      ),
                    ),
                  );
                })
                .toList()
                .reversed
                .toList(),
          ),
        );
      },
    );
  }

  Widget _buildSingleImage(dynamic item) {
    if (item is File) {
      return Image.file(
        item,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
      );
    }
    if (item is String) {
      if (item.startsWith('http://') || item.startsWith('https://')) {
        return Image.network(
          item,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
          loadingBuilder: (_, child, progress) {
            if (progress == null) return child;
            return Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.primary,
                  value: progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded /
                          progress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
        );
      } else {
        return Image.file(
          File(item),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
        );
      }
    }
    try {
      final url =
          (item as dynamic).resolvedUrl(ApiConfig.baseUrlImage).toString();
      if (url.isNotEmpty) {
        return Image.network(
          url,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
          loadingBuilder: (_, child, progress) {
            if (progress == null) return child;
            return Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.primary,
                  value: progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded /
                          progress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
        );
      }
    } catch (_) {}
    return _buildImagePlaceholder();
  }

  Widget _buildImagePlaceholder() {
    return Container(
      color: Colors.grey.withOpacity(0.12),
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
          size: 28,
        ),
      ),
    );
  }
}

class _PartyParticle {
  final double a;
  final double s;
  final int c;
  final int sh; // 0: circle, 1: rectangle, 2: diamond
  final double sz;
  const _PartyParticle({
    required this.a,
    required this.s,
    required this.c,
    required this.sh,
    required this.sz,
  });
}

class _PartyPopPainter extends CustomPainter {
  final double progress;
  const _PartyPopPainter({required this.progress});

  static const _colors = [
    Color(0xFF16C66A), // Emerald green
    Color(0xFFFFD166), // Gold yellow
    Color(0xFFFF4D6D), // Coral pink
    Color(0xFF06D6A0), // Mint
    Color(0xFF4361EE), // Royal blue
    Color(0xFF7209B7), // Violet
    Color(0xFFFB8500), // Orange
    Color(0xFF2EC4B6), // Turquoise
  ];

  static const _particles = [
    _PartyParticle(a: 0.1, s: 1.15, c: 0, sh: 0, sz: 1.1),
    _PartyParticle(a: 0.45, s: 0.95, c: 1, sh: 1, sz: 1.0),
    _PartyParticle(a: 0.8, s: 1.25, c: 2, sh: 2, sz: 0.9),
    _PartyParticle(a: 1.15, s: 1.0, c: 3, sh: 0, sz: 1.2),
    _PartyParticle(a: 1.5, s: 1.2, c: 4, sh: 1, sz: 0.95),
    _PartyParticle(a: 1.85, s: 0.85, c: 5, sh: 2, sz: 1.0),
    _PartyParticle(a: 2.2, s: 1.3, c: 6, sh: 0, sz: 1.1),
    _PartyParticle(a: 2.55, s: 1.05, c: 7, sh: 1, sz: 0.85),
    _PartyParticle(a: 2.9, s: 1.15, c: 0, sh: 2, sz: 1.0),
    _PartyParticle(a: 3.25, s: 0.9, c: 1, sh: 0, sz: 1.15),
    _PartyParticle(a: 3.6, s: 1.2, c: 2, sh: 1, sz: 0.95),
    _PartyParticle(a: 3.95, s: 1.0, c: 3, sh: 2, sz: 1.0),
    _PartyParticle(a: 4.3, s: 1.3, c: 4, sh: 0, sz: 1.2),
    _PartyParticle(a: 4.65, s: 0.85, c: 5, sh: 1, sz: 0.9),
    _PartyParticle(a: 5.0, s: 1.15, c: 6, sh: 2, sz: 1.05),
    _PartyParticle(a: 5.35, s: 1.0, c: 7, sh: 0, sz: 1.1),
    _PartyParticle(a: 5.7, s: 1.25, c: 1, sh: 1, sz: 0.9),
    _PartyParticle(a: 6.05, s: 0.95, c: 2, sh: 2, sz: 1.0),
    // Inner ring for depth
    _PartyParticle(a: 0.6, s: 0.65, c: 0, sh: 0, sz: 0.8),
    _PartyParticle(a: 1.9, s: 0.7, c: 3, sh: 1, sz: 0.85),
    _PartyParticle(a: 3.3, s: 0.6, c: 5, sh: 2, sz: 0.75),
    _PartyParticle(a: 4.8, s: 0.68, c: 6, sh: 0, sz: 0.8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 0.98) return;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final eased = Curves.easeOutCubic.transform(progress);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);

    for (final p in _particles) {
      final dist = (35.0 + eased * 65.0) * p.s;
      final dx = cx + dist * math.cos(p.a);
      final dy = cy + dist * math.sin(p.a) - (eased * 14.0);

      final paint = Paint()
        ..color = _colors[p.c].withOpacity(opacity)
        ..style = PaintingStyle.fill;

      if (p.sh == 0) {
        // Dot
        canvas.drawCircle(
          Offset(dx, dy),
          4.2 * p.sz * (1.0 - eased * 0.3),
          paint,
        );
      } else if (p.sh == 1) {
        // Confetti rectangle ribbon
        final w = 7.5 * p.sz * (1.0 - eased * 0.25);
        final h = 4.2 * p.sz * (1.0 - eased * 0.25);
        final rotation = eased * math.pi * 2.0 * p.s;
        canvas.save();
        canvas.translate(dx, dy);
        canvas.rotate(rotation);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w, height: h),
            const Radius.circular(1.5),
          ),
          paint,
        );
        canvas.restore();
      } else {
        // Diamond / Sparkle
        final s = 4.5 * p.sz * (1.0 - eased * 0.25);
        final rotation = eased * math.pi * 1.5;
        canvas.save();
        canvas.translate(dx, dy);
        canvas.rotate(rotation);
        final path = Path()
          ..moveTo(0, -s)
          ..lineTo(s * 0.7, 0)
          ..lineTo(0, s)
          ..lineTo(-s * 0.7, 0)
          ..close();
        canvas.drawPath(path, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_PartyPopPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
