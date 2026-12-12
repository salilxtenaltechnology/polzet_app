// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:video_player/video_player.dart';

import '../../../../api/services/image/image_picker_service.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_radius.dart';
import '../../../../core/themes/app_text_colors.dart';
import '../../../../core/themes/app_text_styles.dart';
import '../../../../gen/assets.gen.dart';
import '../../../../languages/l10n/generated/app_localizations.dart';
import '../../../../widgets/custom_text_styles.dart';
import '../../../../widgets/loader.dart';
import '../../../../widgets/show_toast.dart';
import '../post/video_trimmer_screen.dart';

class HashtagTextEditingController extends TextEditingController {
  HashtagTextEditingController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final bool hasComposing = withComposing && value.isComposingRangeValid;
    if (hasComposing || !text.contains('#')) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final RegExp exp = RegExp(r'(#[a-zA-Z0-9_]+)');
    final List<TextSpan> spans = [];

    text.splitMapJoin(
      exp,
      onMatch: (Match match) {
        spans.add(
          TextSpan(
            text: match.group(0),
            style: (style ?? const TextStyle()).copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
        return '';
      },
      onNonMatch: (String nonMatch) {
        if (nonMatch.isNotEmpty) {
          spans.add(TextSpan(text: nonMatch, style: style));
        }
        return '';
      },
    );

    return TextSpan(style: style, children: spans);
  }
}

class CreateMediaDefaults {
  CreateMediaDefaults._();

  static const Duration maxVideoDuration = Duration(seconds: 30);

  static const List<String> suggestedHashtags = [
    'travel',
    'weekend',
    'explore',
    'polzet',
    'trending',
  ];

  static List<Map<String, dynamic>> buildCategories() => [
    {'name': 'Movies', 'image': Assets.images.icMovie.path},
    {'name': 'Sports', 'image': Assets.images.icSports.path},
    {'name': 'Technology', 'image': Assets.images.icTechnology.path},
    {'name': 'AI & Tech', 'image': Assets.images.icTech.path},
    {'name': 'Gaming', 'image': Assets.images.icGame.path},
    {'name': 'Travel', 'image': Assets.images.icTravel.path},
    {'name': 'Music', 'image': Assets.images.icMusic.path},
    {'name': 'Memes', 'image': Assets.images.icMeme.path},
    {'name': 'Fitness', 'image': Assets.images.icFiteness.path},
    {'name': 'Fashion', 'image': Assets.images.icFashion.path},
    {'name': 'Food', 'image': Assets.images.icFood.path},
    {'name': 'Education', 'image': Assets.images.icBook.path},
    {'name': 'Finance', 'image': Assets.images.icFinance.path},
    {'name': 'Relationships', 'image': Assets.images.icRelationships.path},
    {'name': 'Current Affairs', 'image': Assets.images.icCurrentAffairs.path},
  ];
}

class CreateMediaHelpers {
  CreateMediaHelpers._();

  static Future<File?> pickVideo(
    BuildContext context, {
    Duration maxDuration = CreateMediaDefaults.maxVideoDuration,
    bool allowCamera = true,
  }) {
    return ImagePickerService.pickVideo(
      context: context,
      allowCamera: allowCamera,
      maxDuration: maxDuration,
    );
  }

  static Future<VideoTrimResult?> pickAndTrimVideo(
    BuildContext context, {
    Duration maxDuration = CreateMediaDefaults.maxVideoDuration,
    bool allowCamera = true,
  }) async {
    final File? pickedVideo = await ImagePickerService.pickVideo(
      context: context,
      allowCamera: allowCamera,
      maxDuration: maxDuration,
    );
    if (pickedVideo == null || !context.mounted) return null;

    return Navigator.push<VideoTrimResult>(
      context,
      MaterialPageRoute(
        builder: (_) => VideoTrimmerScreen(
          videoFile: pickedVideo,
          maxDuration: maxDuration,
        ),
      ),
    );
  }

  static Future<VideoTrimResult?> retrimVideo(
    BuildContext context, {
    required File targetVideo,
    VideoPlayerController? activeController,
    double? initialStartMs,
    double? initialEndMs,
    Duration maxDuration = CreateMediaDefaults.maxVideoDuration,
    bool showDurationPresets = false,
  }) async {
    if (activeController?.value.isPlaying == true) {
      await activeController?.pause();
    }
    if (!context.mounted) return null;

    return Navigator.push<VideoTrimResult>(
      context,
      MaterialPageRoute(
        builder: (_) => VideoTrimmerScreen(
          videoFile: targetVideo,
          initialStartMs: initialStartMs,
          initialEndMs: initialEndMs,
          maxDuration: maxDuration,
          showDurationPresets: showDurationPresets,
        ),
      ),
    );
  }

  static void showEditVideoBottomSheet(
    BuildContext context, {
    VoidCallback? onTrim,
    VoidCallback? onEditVideo,
    required VoidCallback onReplace,
    required VoidCallback onRemove,
  }) {
    final txt = AppTextColors.of(context);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.modal),
        ),
      ),
      builder: (sheetContext) => SafeArea(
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
                    'Edit video',
                    style: AppTextStyles.sectionHeading.copyWith(
                      color: txt.title,
                      fontSize: 14.sp,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              Divider(
                color: Theme.of(sheetContext).colorScheme.outlineVariant,
                height: 1,
                endIndent: 12,
                indent: 12,
              ),
              SizedBox(height: 5.h),
              if (onEditVideo != null)
                GestureDetector(
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onEditVideo();
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 10,
                    ),
                    child: Text(
                      'Edit video',
                      style: AppTextStyles.bodyText.copyWith(
                        color: txt.body,
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              if (onTrim != null)
                GestureDetector(
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onTrim();
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 10,
                    ),
                    child: Text(
                      'Trim video',
                      style: AppTextStyles.bodyText.copyWith(
                        color: txt.body,
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              GestureDetector(
                onTap: () {
                  Navigator.pop(sheetContext);
                  onReplace();
                },
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10),
                  child: Text(
                    'Replace video',
                    style: AppTextStyles.bodyText.copyWith(
                      color: txt.body,
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  Navigator.pop(sheetContext);
                  onRemove();
                },
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10),
                  child: Text(
                    AppLocalizations.of(sheetContext)!.remove,
                    style: AppTextStyles.bodyText.copyWith(
                      color: Theme.of(sheetContext).colorScheme.error,
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 10.h),
            ],
          ),
        ),
      ),
    );
  }

  static String formatVideoDuration(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(0, 86400);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

class SelectedVideoPreviewCard extends StatelessWidget {
  final VideoPlayerController? controller;
  final bool isInitializing;
  final Duration? duration;
  final VoidCallback onEditTap;

  const SelectedVideoPreviewCard({
    super.key,
    required this.controller,
    required this.isInitializing,
    required this.duration,
    required this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeController = controller;
    final bool isInitialized =
        activeController != null && activeController.value.isInitialized;
    final bool isPlaying = isInitialized && activeController.value.isPlaying;
    final Duration displayDuration =
        duration ??
        (isInitialized ? activeController.value.duration : Duration.zero);

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          GestureDetector(
            onTap: () async {
              if (!isInitialized) return;
              if (isPlaying) {
                await activeController.pause();
              } else {
                await activeController.play();
              }
            },
            child: Container(
              width: double.infinity,
              height: 200.h,
              color: Theme.of(context).colorScheme.background,
              child: isInitialized
                  ? Center(
                      child: AspectRatio(
                        aspectRatio: activeController.value.aspectRatio > 0
                            ? activeController.value.aspectRatio
                            : 16 / 9,
                        child: VideoPlayer(activeController),
                      ),
                    )
                  : isInitializing
                  ? Center(child: Loader(color: Colors.white))
                  : const Center(
                      child: Icon(
                        Icons.videocam_outlined,
                        color: Colors.white54,
                        size: 36,
                      ),
                    ),
            ),
          ),
          if (isInitialized && !isPlaying)
            IgnorePointer(
              child: Container(
                width: 48.w,
                height: 48.w,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
          if (displayDuration > Duration.zero)
            Positioned(
              left: 10.w,
              bottom: 10.h,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.65),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  CreateMediaHelpers.formatVideoDuration(displayDuration),
                  style: AppTextStyles.subText.copyWith(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 8.h,
            right: 8.w,
            child: GestureDetector(
              onTap: onEditTap,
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
    );
  }
}

class CreateCaptionSection extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final List<String> suggestedHashtags;

  const CreateCaptionSection({
    super.key,
    required this.controller,
    required this.focusNode,
    this.suggestedHashtags = CreateMediaDefaults.suggestedHashtags,
  });

  bool _isHashtagInCaption(String tag) {
    final pattern = RegExp(
      r'(?:^|\s)#' + RegExp.escape(tag) + r'(?:\s|$)',
      caseSensitive: false,
    );
    return pattern.hasMatch(controller.text);
  }

  void _onHashtagTapped(String tag) {
    final cleanTag = tag.replaceAll('#', '').trim();
    if (cleanTag.isEmpty) return;

    final String hashtag = '#$cleanTag';
    final String currentText = controller.text;

    if (_isHashtagInCaption(cleanTag)) {
      final String newText = _removeHashtag(currentText, cleanTag);
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    } else {
      String newText;
      if (currentText.trim().isEmpty) {
        newText = hashtag;
      } else {
        final trimmed = currentText.trimRight();
        final bool endsWithHashtag = RegExp(
          r'#[a-zA-Z0-9_]+$',
        ).hasMatch(trimmed);
        if (endsWithHashtag) {
          newText = '$trimmed $hashtag';
        } else {
          newText = '$trimmed\n$hashtag';
        }
      }

      if (newText.length > 1000) {
        showToast(message: 'Caption cannot exceed 1000 characters');
        return;
      }

      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    }
  }

  String _removeHashtag(String text, String tag) {
    final escaped = RegExp.escape(tag);

    final midPattern = RegExp(' #$escaped ', caseSensitive: false);
    if (midPattern.hasMatch(text)) {
      return text.replaceFirst(midPattern, ' ');
    }
    final startOfLineWithNext = RegExp(
      r'(^|\n)#' + escaped + ' ',
      caseSensitive: false,
    );
    if (startOfLineWithNext.hasMatch(text)) {
      return text.replaceFirstMapped(
        startOfLineWithNext,
        (m) => m.group(1) ?? '',
      );
    }
    final endOfLinePattern = RegExp(
      r' #' + escaped + r'(?=\n|$)',
      caseSensitive: false,
    );
    if (endOfLinePattern.hasMatch(text)) {
      return text.replaceFirst(endOfLinePattern, '');
    }
    final aloneOnNewLine = RegExp(
      r'\n#' + escaped + r'(?=\n|$)',
      caseSensitive: false,
    );
    if (aloneOnNewLine.hasMatch(text)) {
      return text.replaceFirst(aloneOnNewLine, '');
    }
    final aloneAtStart = RegExp(
      r'^#' + escaped + r'(?:\n|$)',
      caseSensitive: false,
    );
    if (aloneAtStart.hasMatch(text)) {
      return text.replaceFirst(aloneAtStart, '');
    }
    return text
        .replaceAll(
          RegExp(r'#' + escaped + r'(?=\s|$)', caseSensitive: false),
          '',
        )
        .trimRight();
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.caption,
          style: CustomTextStyles.lblPrimaryText(context),
        ),
        const SizedBox(height: 10),
        TextField(
          readOnly: false,
          autofocus: false,
          focusNode: focusNode,
          controller: controller,
          keyboardType: TextInputType.multiline,
          maxLines: 7,
          minLines: 3,
          maxLength: 1000,
          style: AppTextStyles.subText.copyWith(
            fontSize: 15,
            color: Theme.of(context).colorScheme.onBackground,
            fontWeight: FontWeight.w400,
          ),
          buildCounter:
              (
                context, {
                required currentLength,
                required isFocused,
                required maxLength,
              }) {
                return Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$currentLength/$maxLength',
                    style: AppTextStyles.subText.copyWith(
                      fontSize: 12,
                      color: const Color(0XFF898989),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                );
              },
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context)!.whatsonyourmind,
            hintStyle: AppTextStyles.subText.copyWith(
              fontSize: 14,
              color: const Color(0XFF898989),
              fontWeight: FontWeight.w400,
            ),
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.outline,
                width: 1.5,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDarkMode
                    ? Colors.white.withValues(alpha: 0.3)
                    : Theme.of(context).colorScheme.primary,
                width: 1,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: suggestedHashtags.map((tag) {
              final cleanTag = tag.replaceAll('#', '').trim();
              final isSelected = _isHashtagInCaption(cleanTag);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _onHashtagTapped(cleanTag),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(
                            context,
                          ).colorScheme.onPrimary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '#$cleanTag',
                    style: AppTextStyles.bodyText.copyWith(
                      color: isSelected
                          ? Colors.white
                          : Theme.of(context).colorScheme.primary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class CreateCategorySection extends StatelessWidget {
  final List<Map<String, dynamic>> categories;
  final String? selectedCategory;
  final ValueChanged<String?> onCategoryChanged;

  const CreateCategorySection({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onCategoryChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final midpoint = (categories.length / 2).ceil();
    final firstLayer = categories.sublist(0, midpoint);
    final secondLayer = categories.sublist(midpoint);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.category,
          style: CustomTextStyles.lblPrimaryText(context),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.background,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: isDarkMode
                  ? const Color(0xFF222222)
                  : const Color(0xFFDDDDDD),
              width: isDarkMode ? 1.3 : 1,
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: firstLayer
                      .map((cat) => _buildChip(context, cat, isDarkMode))
                      .toList(),
                ),
                SizedBox(height: 8.h),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: secondLayer
                      .map((cat) => _buildChip(context, cat, isDarkMode))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChip(
    BuildContext context,
    Map<String, dynamic> cat,
    bool isDarkMode,
  ) {
    final isSelected = selectedCategory == cat['name'];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        onCategoryChanged(
          selectedCategory == cat['name'] ? null : cat['name'] as String,
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryColor : Colors.transparent,
          border: Border.all(
            color: isSelected
                ? AppColors.primaryColor
                : (isDarkMode
                      ? Colors.white.withOpacity(0.12)
                      : const Color(0xFFDDDDDD)),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              cat['image'] as String,
              width: 18,
              height: 18,
              color: isSelected
                  ? Colors.white
                  : Theme.of(context).colorScheme.onBackground.withOpacity(0.8),
            ),
            SizedBox(width: 6.w),
            Text(
              cat['name'] as String,
              style: AppTextStyles.bodyText.copyWith(
                color: isSelected
                    ? Colors.white
                    : Theme.of(context).colorScheme.onBackground,
                fontSize: 12.7,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CreateBottomActionBar extends StatelessWidget {
  final bool canOpenPreview;
  final bool isLoading;
  final VoidCallback onPreviewTap;
  final VoidCallback onPublishTap;
  final String? publishLabel;

  const CreateBottomActionBar({
    super.key,
    required this.canOpenPreview,
    required this.isLoading,
    required this.onPreviewTap,
    required this.onPublishTap,
    this.publishLabel,
  });

  @override
  Widget build(BuildContext context) {
    return BottomAppBar(
      padding: const EdgeInsets.only(bottom: 20, left: 16, right: 16),
      height: 70.h,
      color: Theme.of(context).colorScheme.background,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: isLoading ? null : onPreviewTap,
              child: Container(
                padding: const EdgeInsets.only(left: 15, top: 12),
                height: 50,
                color: Colors.transparent,
                child: Text(
                  AppLocalizations.of(context)!.preview,
                  style: AppTextStyles.bodyText.copyWith(
                    color: canOpenPreview && !isLoading
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(
                            context,
                          ).colorScheme.onPrimary.withOpacity(0.4),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: isLoading ? null : onPublishTap,
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: isLoading
                      ? AppColors.primaryColor.withOpacity(0.6)
                      : AppColors.primaryColor,
                  borderRadius: AppRadius.buttonRadius,
                ),
                child: Center(
                  child: isLoading
                      ? Loader(color: Colors.white)
                      : Text(
                          publishLabel ??
                              AppLocalizations.of(context)!.publishpoll,
                          style: AppTextStyles.bodyText.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
