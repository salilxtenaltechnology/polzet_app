// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:video_trimmer/video_trimmer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_radius.dart';
import '../../../../core/themes/app_text_colors.dart';
import '../../../../core/themes/app_text_styles.dart';
import '../../../../languages/l10n/generated/app_localizations.dart';
import '../../../../widgets/appbar/common_appbar.dart';
import '../../../../widgets/loader.dart';
import '../../../../widgets/show_toast.dart';

class VideoTrimResult {
  final File trimmedFile;
  final File sourceFile;
  final double startMs;
  final double endMs;
  final Duration trimmedDuration;

  const VideoTrimResult({
    required this.trimmedFile,
    required this.sourceFile,
    required this.startMs,
    required this.endMs,
    required this.trimmedDuration,
  });
}

class VideoTrimmerScreen extends StatefulWidget {
  final File videoFile;
  final double? initialStartMs;
  final double? initialEndMs;
  final Duration maxDuration;
  final bool showDurationPresets;

  const VideoTrimmerScreen({
    super.key,
    required this.videoFile,
    this.initialStartMs,
    this.initialEndMs,
    this.maxDuration = const Duration(seconds: 30),
    this.showDurationPresets = false,
  });

  @override
  State<VideoTrimmerScreen> createState() => _VideoTrimmerScreenState();
}

class _VideoTrimmerScreenState extends State<VideoTrimmerScreen> {
  static const List<int> _presetDurationsSeconds = [10, 15, 20, 25, 30];

  final Trimmer _trimmer = Trimmer();

  double _startValue = 0.0;
  double _endValue = 0.0;
  double _totalDurationMs = 0.0;
  bool _isLoadingVideo = true;
  bool _hasLoadError = false;
  bool _isPlaying = false;
  bool _isSaving = false;
  int? _selectedPresetSeconds;
  int _trimViewerResetCounter = 0;

  Duration get _effectiveMaxDuration => _selectedPresetSeconds != null
      ? Duration(seconds: _selectedPresetSeconds!)
      : widget.maxDuration;

  List<int> get _visiblePresetDurations {
    if (!widget.showDurationPresets || _totalDurationMs <= 0) return const [];
    return _presetDurationsSeconds
        .where((seconds) => (seconds * 1000) < _totalDurationMs - 400)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _loadVideo();
  }

  Future<void> _loadVideo() async {
    try {
      await _trimmer.loadVideo(videoPath: widget.videoFile.path);
      if (!mounted) return;

      final controller = _trimmer.videoPlayerController;
      final totalMs =
          controller?.value.duration.inMilliseconds.toDouble() ?? 0.0;
      final maxMs = widget.maxDuration.inMilliseconds.toDouble();

      final double start = (widget.initialStartMs ?? 0.0).clamp(0.0, totalMs);
      final double defaultEnd = math.min(totalMs, start + maxMs);
      final double end = (widget.initialEndMs ?? defaultEnd).clamp(
        start,
        math.min(totalMs, start + maxMs),
      );

      setState(() {
        _totalDurationMs = totalMs;
        _startValue = start;
        _endValue = end;
        _isLoadingVideo = false;
      });
    } catch (e) {
      debugPrint('Error loading video in trimmer: $e');
      if (!mounted) return;
      setState(() {
        _isLoadingVideo = false;
        _hasLoadError = true;
      });
    }
  }

  @override
  void dispose() {
    _trimmer.dispose();
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    if (_isLoadingVideo || _hasLoadError || _isSaving) return;
    final bool playbackState = await _trimmer.videoPlaybackControl(
      startValue: _startValue,
      endValue: _endValue,
    );
    if (mounted) {
      setState(() => _isPlaying = playbackState);
    }
  }

  Future<void> _selectDurationPreset(int seconds) async {
    if (_isLoadingVideo || _hasLoadError || _isSaving || _totalDurationMs <= 0) {
      return;
    }

    final controller = _trimmer.videoPlayerController;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    if (!mounted) return;

    final int? nextPreset = _selectedPresetSeconds == seconds ? null : seconds;
    final double nextMaxMs =
        (nextPreset != null
                ? Duration(seconds: nextPreset)
                : widget.maxDuration)
            .inMilliseconds
            .toDouble();

    final double maxPossibleStart = math.max(0.0, _totalDurationMs - nextMaxMs);
    final double nextStart = _startValue.clamp(0.0, maxPossibleStart);
    final double nextEnd = math.min(_totalDurationMs, nextStart + nextMaxMs);

    setState(() {
      _isPlaying = false;
      _selectedPresetSeconds = nextPreset;
      _startValue = nextStart;
      _endValue = nextEnd;
      _trimViewerResetCounter++;
    });

    await controller?.seekTo(Duration(milliseconds: nextStart.round()));
  }

  Future<void> _saveVideo() async {
    if (_isLoadingVideo || _hasLoadError || _isSaving) return;

    final controller = _trimmer.videoPlayerController;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
      if (mounted) {
        setState(() => _isPlaying = false);
      }
    }

    final maxMs = _effectiveMaxDuration.inMilliseconds.toDouble();
    final double clampedStart = _startValue.clamp(0.0, _totalDurationMs);
    final double clampedEnd = _endValue.clamp(
      clampedStart,
      math.min(_totalDurationMs, clampedStart + maxMs),
    );

    if (clampedEnd - clampedStart < 500) {
      showToast(message: 'Please select at least 1 second of video');
      return;
    }

    // If the whole video is already <= 30s and untouched, return it directly.
    final bool isFullClipUntouched =
        clampedStart <= 100 &&
        clampedEnd >= _totalDurationMs - 100 &&
        _totalDurationMs <= maxMs;

    if (isFullClipUntouched) {
      if (!mounted) return;
      Navigator.pop(
        context,
        VideoTrimResult(
          trimmedFile: widget.videoFile,
          sourceFile: widget.videoFile,
          startMs: 0.0,
          endMs: _totalDurationMs,
          trimmedDuration: Duration(milliseconds: _totalDurationMs.round()),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _trimmer.saveTrimmedVideo(
        startValue: clampedStart,
        endValue: clampedEnd,
        storageDir: StorageDir.temporaryDirectory,
        onSave: (String? outputPath) {
          if (!mounted) return;
          if (outputPath == null || outputPath.isEmpty) {
            setState(() => _isSaving = false);
            showToast(message: 'Failed to trim video');
            return;
          }

          Navigator.pop(
            context,
            VideoTrimResult(
              trimmedFile: File(outputPath),
              sourceFile: widget.videoFile,
              startMs: clampedStart,
              endMs: clampedEnd,
              trimmedDuration: Duration(
                milliseconds: (clampedEnd - clampedStart).round(),
              ),
            ),
          );
        },
      );
    } catch (e) {
      debugPrint('Error trimming video: $e');
      if (mounted) {
        setState(() => _isSaving = false);
        showToast(message: 'Failed to trim video');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);


    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.background,
        appBar: CommonAppBar(
          title: 'Trim Video',
          actions: [
            if (_isSaving)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Loader(
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
              )
            else
              GestureDetector(
                onTap: _saveVideo,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    AppLocalizations.of(context)!.done,
                    style: AppTextStyles.bodyText.copyWith(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: _isLoadingVideo
              ? Center(
                  child: Loader(color: Theme.of(context).colorScheme.onPrimary),
                )
              : _hasLoadError
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24.w),
                    child: Text(
                      'Unable to load this video for trimming.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyText.copyWith(
                        color: txt.body,
                        fontSize: 14.sp,
                      ),
                    ),
                  ),
                )
              : Column(
                  children: [
                    // Video Preview Player
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 8.h),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: double.infinity,
                            color: Theme.of(context).colorScheme.background,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _togglePlayback,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  VideoViewer(trimmer: _trimmer,
                                  ),
                                  AnimatedOpacity(
                                    opacity: _isPlaying ? 0.0 : 1.0,
                                    duration: const Duration(milliseconds: 180),
                                    child: Container(
                                      width: 50,
                                      height: 50,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.55),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 34,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Trimmer Timeline Strip
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.w),
                      child: Column(
                        children: [
                          TrimViewer(
                            key: ValueKey(
                              'trim_viewer_$_trimViewerResetCounter',
                            ),
                            trimmer: _trimmer,
                            viewerHeight: 40,
                            viewerWidth:
                                MediaQuery.of(context).size.width - 32.w,
                            type: ViewerType.auto,
                            maxVideoLength: _effectiveMaxDuration,
                            minVideoLength: const Duration(seconds: 1),
                            initialStartValue: _startValue,
                            initialEndValue: _endValue,
                            showDuration: true,
                            durationStyle: DurationStyle.FORMAT_MM_SS,
                            durationTextStyle: AppTextStyles.subText.copyWith(
                              color: txt.body,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w500,
                            ),
                            editorProperties: const TrimEditorProperties(
                              borderPaintColor: AppColors.primaryColor,
                              circlePaintColor: AppColors.primaryColor,
                              scrubberPaintColor: Colors.white,
                              borderWidth: 3,
                              borderRadius: 8,
                              circleSize: 6,
                              circleSizeOnDrag: 8,
                            ),
                            areaProperties: TrimAreaProperties.edgeBlur(
                              thumbnailFit: BoxFit.cover,
                              thumbnailQuality: 50,
                              borderRadius: 8,
                            ),
                            onChangeStart: (value) {
                              if (mounted) {
                                setState(() => _startValue = value);
                              }
                            },
                            onChangeEnd: (value) {
                              if (mounted) {
                                setState(() => _endValue = value);
                              }
                            },
                            onChangePlaybackState: (value) {
                              if (mounted && _isPlaying != value) {
                                setState(() => _isPlaying = value);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    if (_visiblePresetDurations.isNotEmpty) ...[
                      SizedBox(height: 14.h),
                      _buildDurationPresetBar(context, txt),
                    ],
                    SizedBox(height: 20.h),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDurationPresetBar(BuildContext context, AppTextColors txt) {
    final visibleDurations = _visiblePresetDurations;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final Color selectedBg = Theme.of(context).colorScheme.onPrimary;
    final Color unselectedBg =
        isDarkMode ? const Color(0xFF281F24) : Colors.white;
    final Color unselectedText = isDarkMode ? Colors.white : txt.heading;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Row(
        children: [
          for (int i = 0; i < visibleDurations.length; i++) ...[
            if (i > 0) SizedBox(width: 8.w),
            Builder(
              builder: (context) {
                final seconds = visibleDurations[i];
                final bool isSelected = _selectedPresetSeconds == seconds;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _selectDurationPreset(seconds),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 14.w,
                      vertical: 5.h,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? selectedBg : unselectedBg,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: isSelected
                            ? selectedBg
                            : Theme.of(
                                context,
                              ).colorScheme.outlineVariant.withValues(
                                alpha: isDarkMode ? 0.25 : 0.35,
                              ),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$seconds sec',
                      style: AppTextStyles.bodyText.copyWith(
                        color: isSelected ? Colors.white : unselectedText,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
