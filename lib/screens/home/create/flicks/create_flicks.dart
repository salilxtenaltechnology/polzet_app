// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../../../api/api_service.dart';
import '../../../../core/constants/app_radius.dart';
import '../../../../core/constants/feather_icons_compat.dart';
import '../../../../core/themes/app_text_colors.dart';
import '../../../../core/themes/app_text_styles.dart';
import '../../../../gen/assets.gen.dart';
import '../../../../mixin/utility_mixins.dart';
import '../../../../provider/user_provider.dart';
import '../../../../widgets/appbar/common_appbar.dart';
import '../../../../widgets/dotted_border/dotted_border.dart';
import '../../../../widgets/show_toast.dart';
import '../../dashboard/dashboard_import.dart';
import '../add_poll_post.dart';
import '../post/preview_post.dart';
import '../post/video_trimmer_screen.dart';
import '../widgets/create_media_components.dart';
import 'edit_flick_video_screen.dart';

class CreateFlicks extends StatefulWidget {
  const CreateFlicks({super.key});

  @override
  State<CreateFlicks> createState() => _CreateFlicksState();
}

class _CreateFlicksState extends State<CreateFlicks>
    with UtilityMixin, WidgetsBindingObserver {
  final TextEditingController _captionController =
      HashtagTextEditingController();
  final FocusNode _captionFocusNode = FocusNode();
  final ApiService _apiService = ApiService();

  File? _selectedVideo;
  File? _sourceVideo;
  double? _videoTrimStartMs;
  double? _videoTrimEndMs;
  Duration? _selectedVideoDuration;
  VideoPlayerController? _videoPreviewController;
  bool _isVideoInitializing = false;
  bool _isLoading = false;
  bool _wasKeyboardVisible = false;

  String? _selectedCategory;
  AddPollPostResult? _pollData;
  final List<Map<String, dynamic>> _categories =
      CreateMediaDefaults.buildCategories();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _captionController.addListener(_onCaptionChanged);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();

    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;

    final isKeyboardVisible = views.first.viewInsets.bottom > 0;

    if (_wasKeyboardVisible && !isKeyboardVisible) {
      _captionFocusNode.unfocus();
    }

    _wasKeyboardVisible = isKeyboardVisible;
  }

  void _onCaptionChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _captionController.removeListener(_onCaptionChanged);
    _captionController.dispose();
    _captionFocusNode.dispose();
    _disposeVideoPreviewController();

    super.dispose();
  }

  void _disposeVideoPreviewController() {
    final controller = _videoPreviewController;
    _videoPreviewController = null;
    if (controller != null) {
      controller.removeListener(_onVideoControllerUpdated);
      controller.dispose();
    }
  }

  void _onVideoControllerUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _initializeVideoPreview(File videoFile) async {
    _disposeVideoPreviewController();
    setState(() {
      _isVideoInitializing = true;
    });

    final controller = VideoPlayerController.file(videoFile);
    controller.addListener(_onVideoControllerUpdated);
    _videoPreviewController = controller;

    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted || _videoPreviewController != controller) return;
      setState(() {
        _isVideoInitializing = false;
        _selectedVideoDuration ??= controller.value.duration;
      });
    } catch (e) {
      debugPrint('Error initializing selected flick preview: $e');
      if (!mounted || _videoPreviewController != controller) return;
      setState(() {
        _isVideoInitializing = false;
      });
    }
  }

  bool get _canOpenPreview =>
      _captionController.text.trim().isNotEmpty && _selectedVideo != null;

  Future<void> _onTapPreview() async {
    if (_captionController.text.trim().isEmpty) {
      showToast(message: 'Please enter a caption');
      return;
    }
    if (_selectedVideo == null) {
      showToast(message: 'Please select a video');
      return;
    }
    final result = await navigationPush(
      context,
      PreviewPost(
        caption: _captionController.text.trim(),
        selectedImages: const [],
        selectedVideo: _selectedVideo,
        category: _selectedCategory,
        question: _pollData?.question,
        pollOptions: _pollData?.pollOptions,
        pollType: _pollData != null ? 'text' : null,
        votingType: _pollData?.votingType,
        isAnonymous: _pollData != null ? false : null,
        isFlicks: true,
      ),
    );
    if (result != null && mounted) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _publishFlicks() async {
    if (_isLoading) return;

    final caption = _captionController.text.trim();
    if (caption.isEmpty) {
      showToast(message: 'Please enter a caption');
      return;
    }
    if (_selectedVideo == null) {
      showToast(message: 'Please select a video');
      return;
    }

    if (_videoPreviewController?.value.isPlaying == true) {
      await _videoPreviewController?.pause();
    }

    setState(() => _isLoading = true);

    try {
      final response = await _apiService.createSocialPost(
        description: caption,
        images: const [],
        videoFile: _selectedVideo,
        category: _selectedCategory,
        question: _pollData?.question,
        pollOptions: _pollData?.pollOptions,
        pollType: _pollData != null ? 'text' : null,
        votingType: _pollData?.votingType,
        isAnonymous: _pollData != null ? false : null,
      );

      if (!mounted) return;

      showToast(message: 'Flick created!');
      Provider.of<UserProvider>(context, listen: false).clearUserPostsCache();
      Provider.of<UserProvider>(
        context,
        listen: false,
      ).loadUserDataSilently(force: true);
      DashboardState.triggerRefresh();

      Navigator.of(context).pop(response);
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e.toString().replaceAll('Exception: ', '').trim();
      showToast(
        message: errorMsg.isNotEmpty ? errorMsg : 'Failed to create flick',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _applyVideoEditResult(VideoTrimResult result) async {
    setState(() {
      _selectedVideo = result.trimmedFile;
      _sourceVideo = result.sourceFile;
      _videoTrimStartMs = result.startMs;
      _videoTrimEndMs = result.endMs;
      _selectedVideoDuration = result.trimmedDuration;
    });
    await _initializeVideoPreview(result.trimmedFile);
  }

  Future<void> _pickVideo() async {
    try {
      final pickedVideo = await CreateMediaHelpers.pickVideo(context);
      if (pickedVideo == null || !mounted) return;

      final editResult = await Navigator.push<VideoTrimResult>(
        context,
        MaterialPageRoute(
          builder: (_) => EditFlickVideoScreen(videoFile: pickedVideo),
        ),
      );
      if (editResult != null && mounted) {
        await _applyVideoEditResult(editResult);
      }
    } catch (e) {
      showToast(message: 'Error picking video: ${e.toString()}');
    }
  }

  Future<void> _openEditVideoScreen() async {
    final targetVideo = _selectedVideo;
    if (targetVideo == null) return;

    if (_videoPreviewController?.value.isPlaying == true) {
      await _videoPreviewController?.pause();
    }
    if (!mounted) return;

    final editResult = await Navigator.push<VideoTrimResult>(
      context,
      MaterialPageRoute(
        builder: (_) => EditFlickVideoScreen(
          videoFile: targetVideo,
          sourceVideoFile: _sourceVideo ?? targetVideo,
          initialStartMs: _videoTrimStartMs,
          initialEndMs: _videoTrimEndMs,
        ),
      ),
    );
    if (editResult != null && mounted) {
      await _applyVideoEditResult(editResult);
    }
  }

  void _removeVideo() {
    _disposeVideoPreviewController();
    setState(() {
      _selectedVideo = null;
      _sourceVideo = null;
      _videoTrimStartMs = null;
      _videoTrimEndMs = null;
      _selectedVideoDuration = null;
      _isVideoInitializing = false;
    });
  }

  void _onTapEditVideo() {
    CreateMediaHelpers.showEditVideoBottomSheet(
      context,
      onEditVideo: _openEditVideoScreen,
      onReplace: _pickVideo,
      onRemove: _removeVideo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: const CommonAppBar(title: 'Create Flicks', showBackButton: true),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 12.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 10.h, vertical: 5),
                child: Text(
                  'Create and share short videos with your community',
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 14,
                    color: txt.body,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              _selectedVideo != null
                  ? SelectedVideoPreviewCard(
                      controller: _videoPreviewController,
                      isInitializing: _isVideoInitializing,
                      duration: _selectedVideoDuration,
                      onEditTap: _onTapEditVideo,
                    )
                  : _buildEmptyVideoPicker(context),
              const SizedBox(height: 20),
              CreateCaptionSection(
                controller: _captionController,
                focusNode: _captionFocusNode,
              ),
              const SizedBox(height: 20),
              CreateCategorySection(
                categories: _categories,
                selectedCategory: _selectedCategory,
                onCategoryChanged: (category) {
                  setState(() {
                    _selectedCategory = category;
                  });
                },
              ),
              const SizedBox(height: 20),
              if (_selectedVideo != null) ...[
                _addPoll(context),
                const SizedBox(height: 20),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: CreateBottomActionBar(
        canOpenPreview: _canOpenPreview,
        isLoading: _isLoading,
        onPreviewTap: _onTapPreview,
        onPublishTap: _publishFlicks,
        publishLabel: 'Publish Flicks',
      ),
    );
  }

  Widget _buildEmptyVideoPicker(BuildContext context) {
    final txt = AppTextColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _pickVideo,
      child: SizedBox(
        width: double.infinity,
        height: 180.h,
        child: CustomPaint(
          painter: DottedBorderPainter(
            color: Theme.of(context).colorScheme.onPrimary.withOpacity(0.5),
            strokeWidth: 1.5,
            gap: 5,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Assets.images.icFlicks.image(
                  height: 28.sp,
                  width: 28.sp,
                  color: Theme.of(
                    context,
                  ).colorScheme.onBackground.withOpacity(0.28),
                ),
                SizedBox(height: 8.h),
                Text(
                  'Select a video',
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 13,
                    color: txt.muted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _addPoll(BuildContext context) {
    final txt = AppTextColors.of(context);
    final pollData = _pollData;
    final hasPoll = pollData != null;

    return GestureDetector(
      onTap: () async {
        final result = await Navigator.of(context).push<AddPollPostResult>(
          PageTransition<AddPollPostResult>(
            type: PageTransitionType.topToBottom,
            duration: const Duration(microseconds: 200),
            child: AddPollPost(
              initialQuestion: pollData?.question,
              initialOptions: pollData?.pollOptions,
              initialVotingType: pollData?.votingType,
            ),
          ),
        );
        if (result != null && mounted) {
          setState(() {
            _pollData = result;
          });
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0XFFFAF1F2),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            Image.asset(
              Assets.images.icPoll.path,
              height: 30,
              width: 30,
              color: Theme.of(
                context,
              ).colorScheme.onBackground.withOpacity(0.9),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasPoll ? pollData.question : 'Add a Poll',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle.copyWith(
                      fontSize: 14.5,
                      color: txt.title,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    hasPoll
                        ? '${pollData.pollOptions.length} options • ${pollData.votingType == 'ranking' ? 'Rank options' : 'Choose one'}'
                        : 'Engage your audience with a poll',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle.copyWith(
                      fontSize: 12.5,
                      color: txt.muted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (hasPoll) ...[
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(FeatherIcons.edit2, size: 23, color: txt.body),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    _pollData = null;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: Image.asset(
                    Assets.images.icDelete.path,
                    height: 20,
                    width: 20,
                  ),
                ),
              ),
            ],
            if (!hasPoll)
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 15.5,
                color: Color(0XFF595959),
              ),
          ],
        ),
      ),
    );
  }
}
