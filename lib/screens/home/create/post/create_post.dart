// ignore_for_file: prefer_interpolation_to_compose_strings, deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../../../api/api_service.dart';
import '../../../../api/services/image/image_picker_service.dart';
import '../../../../api/services/image/image_preview_crop_screen.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_radius.dart';
import '../../../../core/themes/app_text_colors.dart';
import '../../../../core/themes/app_text_styles.dart';
import '../../../../gen/assets.gen.dart';
import '../../../../languages/l10n/generated/app_localizations.dart';
import '../../../../mixin/utility_mixins.dart';
import '../../../../provider/user_provider.dart';
import '../../../../widgets/appbar/common_appbar.dart';
import '../../../../widgets/dotted_border/dotted_border.dart';
import '../../../../widgets/show_toast.dart';
import '../../dashboard/dashboard_import.dart';
import '../flicks/edit_flick_video_screen.dart';
import '../widgets/create_media_components.dart';
import 'preview_post.dart';
import 'reorder_image.dart';
import 'video_trimmer_screen.dart';

export '../widgets/create_media_components.dart'
    show HashtagTextEditingController;

class CreatePost extends StatefulWidget {
  const CreatePost({super.key});

  @override
  State<CreatePost> createState() => _CreatePostState();
}

class _CreatePostState extends State<CreatePost>
    with UtilityMixin, WidgetsBindingObserver {
  static const int maxImages = 10;
  final TextEditingController _captionController =
      HashtagTextEditingController();
  final FocusNode _captionFocusNode = FocusNode();
  final ApiService _apiService = ApiService();
  List<File> _selectedImages = [];
  int _selectedPreviewIndex = 0;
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
      debugPrint('Error initializing selected video preview: $e');
      if (!mounted || _videoPreviewController != controller) return;
      setState(() {
        _isVideoInitializing = false;
      });
    }
  }

  bool get _canOpenPreview =>
      _captionController.text.trim().isNotEmpty &&
      (_selectedImages.isNotEmpty || _selectedVideo != null);

  Future<void> _onTapPreview() async {
    if (_captionController.text.trim().isEmpty) {
      showToast(message: 'Please enter a caption');
      return;
    }
    if (_selectedImages.isEmpty && _selectedVideo == null) {
      showToast(message: 'Please select an image or video');
      return;
    }
    final result = await navigationPush(
      context,
      PreviewPost(
        caption: _captionController.text.trim(),
        selectedImages: _selectedImages,
        selectedVideo: _selectedVideo,
        category: _selectedCategory,
      ),
    );
    if (result != null && mounted) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _publishPost() async {
    if (_isLoading) return;

    final caption = _captionController.text.trim();
    if (caption.isEmpty) {
      showToast(message: 'Please enter a caption');
      return;
    }
    if (_selectedImages.isEmpty && _selectedVideo == null) {
      showToast(message: 'Please select an image or video');
      return;
    }

    if (_selectedVideo != null &&
        _videoPreviewController?.value.isPlaying == true) {
      await _videoPreviewController?.pause();
    }

    setState(() => _isLoading = true);

    try {
      final response = await _apiService.createSocialPost(
        description: caption,
        images: _selectedVideo != null ? const [] : _selectedImages,
        videoFile: _selectedVideo,
        category: _selectedCategory,
      );

      if (!mounted) return;

      showToast(message: 'Post created!');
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
        message: errorMsg.isNotEmpty ? errorMsg : 'Failed to create post',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _pickMedia() async {
    final mediaType = await ImagePickerService.showMediaTypeDialog(context);
    if (!mounted || mediaType == null) return;

    if (mediaType == 'image') {
      await _pickImages();
    } else if (mediaType == 'video') {
      await _pickVideo();
    }
  }

  Future<void> _pickImages() async {
    try {
      final int remaining = maxImages - _selectedImages.length;
      if (remaining <= 0) return;

      final List<File>? pickedFiles = await ImagePickerService.pickMultiImages(
        context: context,
        maxImages: remaining,
        allowCamera: true,
      );

      if (pickedFiles != null && pickedFiles.isNotEmpty && mounted) {
        _disposeVideoPreviewController();
        setState(() {
          _selectedVideo = null;
          _sourceVideo = null;
          _videoTrimStartMs = null;
          _videoTrimEndMs = null;
          _selectedVideoDuration = null;
          _selectedImages.addAll(pickedFiles);
          if (_selectedImages.length > maxImages) {
            _selectedImages = _selectedImages.sublist(0, maxImages);
          }
          _selectedPreviewIndex = _selectedImages.length - 1;
        });
      }
    } catch (e) {
      showToast(message: 'Error picking images: ${e.toString()}');
    }
  }

  Future<void> _applyVideoEditResult(VideoTrimResult result) async {
    setState(() {
      _selectedImages.clear();
      _selectedPreviewIndex = 0;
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
      if (_videoPreviewController?.value.isPlaying == true) {
        await _videoPreviewController?.pause();
      }
      if (!mounted) return;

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

  Future<void> _openPreviewCropScreen([int startIndex = 0]) async {
    if (_selectedImages.isEmpty) return;

    final List<File>? finalFiles = await Navigator.push<List<File>>(
      context,
      MaterialPageRoute(
        builder: (_) => ImagePreviewCropScreen(
          initialImages: _selectedImages,
          initialIndex: startIndex,
          maxImages: maxImages,
        ),
      ),
    );

    if (finalFiles != null && finalFiles.isNotEmpty && mounted) {
      setState(() {
        _selectedImages = List<File>.from(finalFiles);
        if (_selectedPreviewIndex >= _selectedImages.length) {
          _selectedPreviewIndex = _selectedImages.isEmpty
              ? 0
              : _selectedImages.length - 1;
        }
      });
    }
  }

  void _onTapEditImage(int index) {
    final txt = AppTextColors.of(context);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.modal),
        ),
      ),
      builder: (context) => SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 12.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    AppLocalizations.of(context)!.editimage,
                    style: AppTextStyles.sectionHeading.copyWith(
                      color: txt.title,
                      fontSize: 14.sp,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              Divider(
                color: Theme.of(context).colorScheme.outlineVariant,
                height: 1,
                endIndent: 12,
                indent: 12,
              ),
              SizedBox(height: 5.h),
              GestureDetector(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10),
                  child: Text(
                    AppLocalizations.of(context)!.cropimage,
                    style: AppTextStyles.bodyText.copyWith(
                      color: txt.body,
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _cropSingleImage(index);
                },
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10),
                child: GestureDetector(
                  child: Text(
                    AppLocalizations.of(context)!.replaceimage,
                    style: AppTextStyles.bodyText.copyWith(
                      color: txt.body,
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _replaceSingleImage(index);
                  },
                ),
              ),
              if (_selectedImages.length > 1)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10),
                  child: GestureDetector(
                    child: Text(
                      AppLocalizations.of(context)!.reorder,
                      style: AppTextStyles.bodyText.copyWith(
                        color: txt.body,
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(context);
                      final result = await navigationPush(
                        context,
                        ReorderImage(images: _selectedImages),
                      );
                      if (result != null && result is List<File> && mounted) {
                        setState(() {
                          _selectedImages = List<File>.from(result);
                          if (_selectedPreviewIndex >= _selectedImages.length) {
                            _selectedPreviewIndex = _selectedImages.isEmpty
                                ? 0
                                : _selectedImages.length - 1;
                          }
                        });
                      }
                    },
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10),
                child: GestureDetector(
                  child: Text(
                    AppLocalizations.of(context)!.remove,
                    style: AppTextStyles.bodyText.copyWith(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _removeImage(index);
                  },
                ),
              ),
              SizedBox(height: 10.h),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _cropSingleImage(int index) async {
    if (index < 0 || index >= _selectedImages.length) return;

    final croppedFile = await ImagePickerService.cropImage(
      _selectedImages[index],
    );
    if (croppedFile != null && mounted) {
      setState(() {
        _selectedImages[index] = croppedFile;
      });
    }
  }

  Future<void> _replaceSingleImage(int index) async {
    try {
      final List<File>? pickedFiles = await ImagePickerService.pickMultiImages(
        context: context,
        maxImages: 1,
        allowCamera: true,
      );

      if (pickedFiles != null && pickedFiles.isNotEmpty && mounted) {
        setState(() {
          _selectedImages[index] = pickedFiles[0];
        });
      }
    } catch (e) {
      showToast(message: 'Error replacing image: ${e.toString()}');
    }
  }

  void _removeImage(int index) {
    if (index >= 0 && index < _selectedImages.length) {
      setState(() {
        _selectedImages.removeAt(index);
        if (_selectedPreviewIndex >= _selectedImages.length) {
          _selectedPreviewIndex = _selectedImages.isEmpty
              ? 0
              : _selectedImages.length - 1;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: CommonAppBar(
        title: AppLocalizations.of(context)!.createpost,
        showBackButton: true,
      ),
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
                  AppLocalizations.of(
                    context,
                  )!.sharedphotosandthoughtswithyourscommunity,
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
                  : _selectedImages.isEmpty
                  ? _buildEmptyImagePicker(context)
                  : _buildSelectedImagesPreview(context),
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
            ],
          ),
        ),
      ),
      bottomNavigationBar: CreateBottomActionBar(
        canOpenPreview: _canOpenPreview,
        isLoading: _isLoading,
        onPreviewTap: _onTapPreview,
        onPublishTap: _publishPost,
      ),
    );
  }

  Widget _buildEmptyImagePicker(BuildContext context) {
    return GestureDetector(
      onTap: _pickMedia,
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
            child: Assets.images.addImage.image(
              height: 25.sp,
              width: 25.sp,
              color: Theme.of(
                context,
              ).colorScheme.onBackground.withOpacity(0.2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedImagesPreview(BuildContext context) {
    if (_selectedPreviewIndex >= _selectedImages.length) {
      _selectedPreviewIndex = _selectedImages.isEmpty
          ? 0
          : _selectedImages.length - 1;
    }
    final activeImage = _selectedImages[_selectedPreviewIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Main Image Preview
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              GestureDetector(
                onTap: () => _openPreviewCropScreen(_selectedPreviewIndex),
                child: SizedBox(
                  width: double.infinity,
                  height: 200.h,
                  child: Image.file(
                    activeImage,
                    fit: BoxFit.cover,
                    key: ValueKey('${activeImage.path}_$_selectedPreviewIndex'),
                  ),
                ),
              ),
              Positioned(
                top: 8.h,
                right: 8.w,
                child: GestureDetector(
                  onTap: () => _onTapEditImage(_selectedPreviewIndex),
                  child: Container(
                    width: 24.w,
                    height: 24.h,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(Icons.edit, color: Colors.white, size: 13.sp),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 12.h),

        // Thumbnails + Dotted '+' Add Button Row
        SizedBox(
          height: 70,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount:
                _selectedImages.length +
                (_selectedImages.length < maxImages ? 1 : 0),
            separatorBuilder: (_, __) => SizedBox(width: 10.w),
            itemBuilder: (context, index) {
              if (index < _selectedImages.length) {
                final isSelected = index == _selectedPreviewIndex;
                final file = _selectedImages[index];

                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedPreviewIndex = index;
                    });
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 65,
                        height: 70,
                        padding: isSelected ? const EdgeInsets.all(1) : null,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          border: isSelected
                              ? Border.all(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                  width: 1.2,
                                )
                              : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.file(
                            file,
                            fit: BoxFit.cover,
                            width: 64.w,
                            height: 64.w,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 3.w,
                        right: 5.w,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _removeImage(index),
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.85),
                              shape: BoxShape.circle,
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 2,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.close,
                                size: 11.5,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              } else {
                // Add more images button
                return GestureDetector(
                  onTap: _pickImages,
                  child: SizedBox(
                    width: 65,
                    height: 70,
                    child: CustomPaint(
                      painter: DottedBorderPainter(
                        color: Theme.of(
                          context,
                        ).colorScheme.onPrimary.withOpacity(0.8),
                        strokeWidth: 1.5,
                        gap: 4,
                        borderRadius: 7,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.add,
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimary.withOpacity(0.9),
                          size: 25,
                        ),
                      ),
                    ),
                  ),
                );
              }
            },
          ),
        ),
      ],
    );
  }
}
