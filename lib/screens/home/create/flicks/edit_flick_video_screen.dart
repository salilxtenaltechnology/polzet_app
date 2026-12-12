// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:video_player/video_player.dart';
import 'package:video_trimmer/video_trimmer.dart';

import '../../../../api/services/video/video_editor_service.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_radius.dart';
import '../../../../core/themes/app_text_colors.dart';
import '../../../../core/themes/app_text_styles.dart';
import '../../../../gen/assets.gen.dart';
import '../../../../widgets/button/back_button.dart';
import '../../../../widgets/loader.dart';
import '../../../../widgets/show_toast.dart';
import '../post/video_trimmer_screen.dart';
import '../widgets/create_media_components.dart';

class _EditVideoToolOption {
  final String id;
  final String label;
  final Widget icon;

  const _EditVideoToolOption({
    required this.id,
    required this.label,
    required this.icon,
  });
}

class _RotateOption {
  final String id;
  final String label;
  final IconData icon;

  const _RotateOption({
    required this.id,
    required this.label,
    required this.icon,
  });
}

class _FrameOption {
  final String id;
  final String label;
  final double aspectRatio;
  final double iconWidth;
  final double iconHeight;

  const _FrameOption({
    required this.id,
    required this.label,
    required this.aspectRatio,
    required this.iconWidth,
    required this.iconHeight,
  });
}

class _FilterOption {
  final String id;
  final String label;
  final List<double>? matrix;

  const _FilterOption({
    required this.id,
    required this.label,
    required this.matrix,
  });
}

class _AdjustOption {
  final String id;
  final String label;
  final String assetPath;
  final double iconSize;

  const _AdjustOption({
    required this.id,
    required this.label,
    required this.assetPath,
    this.iconSize = 20,
  });
}

/// UI screen for editing a selected flick video (Trim, Filters, Adjust, Frame, Rotate).
class EditFlickVideoScreen extends StatefulWidget {
  final File videoFile;
  final File? sourceVideoFile;
  final double? initialStartMs;
  final double? initialEndMs;
  final Duration maxDuration;

  const EditFlickVideoScreen({
    super.key,
    required this.videoFile,
    this.sourceVideoFile,
    this.initialStartMs,
    this.initialEndMs,
    this.maxDuration = CreateMediaDefaults.maxVideoDuration,
  });

  @override
  State<EditFlickVideoScreen> createState() => _EditFlickVideoScreenState();
}

class _EditFlickVideoScreenState extends State<EditFlickVideoScreen> {
  final List<_EditVideoToolOption> _tools = [
    _EditVideoToolOption(
      id: 'trim',
      label: 'Trim',
      icon: Image.asset(Assets.images.icTrim.path, width: 20.w, height: 20.h),
    ),
    _EditVideoToolOption(
      id: 'filters',
      label: 'Filters',
      icon: Image.asset(Assets.images.icFilter.path, width: 20.w, height: 20.h),
    ),
    _EditVideoToolOption(
      id: 'adjust',
      label: 'Adjust',
      icon: Image.asset(Assets.images.icAdjust.path, width: 20.w, height: 20.h),
    ),
    _EditVideoToolOption(
      id: 'frame',
      label: 'Frame',
      icon: Image.asset(Assets.images.icFrame.path, width: 20.w, height: 20.h),
    ),
    _EditVideoToolOption(
      id: 'rotate',
      label: 'Rotate',
      icon: Image.asset(Assets.images.icRotate.path, width: 20.w, height: 20.h),
    ),
  ];

  static const List<_RotateOption> _rotateOptions = [
    _RotateOption(
      id: 'left',
      label: 'Rotate left',
      icon: Icons.rotate_left_rounded,
    ),
    _RotateOption(
      id: 'right',
      label: 'Rotate right',
      icon: Icons.rotate_right_rounded,
    ),
    _RotateOption(id: 'reset', label: 'Reset', icon: Icons.refresh_rounded),
  ];

  static const List<_FrameOption> _frameOptions = [
    _FrameOption(
      id: '1:1',
      label: '1:1',
      aspectRatio: 1.0,
      iconWidth: 19,
      iconHeight: 19,
    ),
    _FrameOption(
      id: '9:16',
      label: '9:16',
      aspectRatio: 9 / 16,
      iconWidth: 16,
      iconHeight: 23,
    ),
    _FrameOption(
      id: '4:3',
      label: '4:3',
      aspectRatio: 4 / 3,
      iconWidth: 22,
      iconHeight: 17,
    ),
    _FrameOption(
      id: '3:4',
      label: '3:4',
      aspectRatio: 3 / 4,
      iconWidth: 17,
      iconHeight: 21,
    ),
    _FrameOption(
      id: '16:9',
      label: '16:9',
      aspectRatio: 16 / 9,
      iconWidth: 23,
      iconHeight: 15,
    ),
  ];

  static const List<_FilterOption> _filterOptions = [
    _FilterOption(id: 'original', label: 'Original', matrix: null),
    _FilterOption(
      id: 'vivid',
      label: 'Vivid',
      matrix: [
        1.517,
        -0.360,
        -0.036,
        0.0,
        -15.0,
        -0.107,
        1.264,
        -0.036,
        0.0,
        -15.0,
        -0.107,
        -0.360,
        1.588,
        0.0,
        -15.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'warm',
      label: 'Warm',
      matrix: [
        1.12,
        0.03,
        -0.02,
        0.0,
        10.0,
        0.02,
        1.04,
        0.0,
        0.0,
        4.0,
        -0.02,
        0.0,
        0.88,
        0.0,
        -8.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'cool',
      label: 'Cool',
      matrix: [
        0.90,
        0.0,
        0.02,
        0.0,
        -6.0,
        0.0,
        1.02,
        0.04,
        0.0,
        2.0,
        0.0,
        0.04,
        1.14,
        0.0,
        14.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'bw',
      label: 'B&W',
      matrix: [
        0.317,
        0.622,
        0.121,
        0.0,
        -7.0,
        0.317,
        0.622,
        0.121,
        0.0,
        -7.0,
        0.317,
        0.622,
        0.121,
        0.0,
        -7.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'noir',
      label: 'Noir',
      matrix: [
        0.413,
        0.810,
        0.157,
        0.0,
        -48.0,
        0.413,
        0.810,
        0.157,
        0.0,
        -48.0,
        0.413,
        0.810,
        0.157,
        0.0,
        -48.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'vintage',
      label: 'Vintage',
      matrix: [
        0.86,
        0.16,
        0.04,
        0.0,
        14.0,
        0.06,
        0.88,
        0.08,
        0.0,
        10.0,
        0.04,
        0.10,
        0.68,
        0.0,
        18.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'dramatic',
      label: 'Dramatic',
      matrix: [
        0.942,
        0.289,
        0.029,
        0.0,
        -33.0,
        0.086,
        0.971,
        0.029,
        0.0,
        -33.0,
        0.086,
        0.289,
        0.886,
        0.0,
        -33.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
    _FilterOption(
      id: 'fade',
      label: 'Fade',
      matrix: [
        0.741,
        0.090,
        0.009,
        0.0,
        22.0,
        0.027,
        0.804,
        0.009,
        0.0,
        22.0,
        0.027,
        0.090,
        0.723,
        0.0,
        26.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ],
    ),
  ];

  List<_AdjustOption> get _adjustOptions => [
    _AdjustOption(
      id: 'brightness',
      label: 'Brightness',
      assetPath: Assets.images.icBrightness.path,
    ),
    _AdjustOption(
      id: 'contrast',
      label: 'Contrast',
      assetPath: Assets.images.icContras.path,
    ),
    _AdjustOption(
      id: 'saturation',
      label: 'Saturation',
      assetPath: Assets.images.icSaturation.path,
    ),
    _AdjustOption(
      id: 'warmth',
      label: 'Warmth',
      assetPath: Assets.images.icWarmth.path,
    ),
    _AdjustOption(
      id: 'highlight',
      label: 'Highlight',
      assetPath: Assets.images.icHighlight.path,
      iconSize: 21,
    ),
  ];

  static const List<int> _presetDurationsSeconds = [10, 15, 20, 25, 30];

  late File _currentVideoFile;
  late File _sourceVideoFile;
  double? _trimStartMs;
  double? _trimEndMs;
  Duration? _trimmedDuration;
  VideoPlayerController? _controller;
  bool _isInitializing = true;
  bool _hasError = false;
  bool _isProcessing = false;
  String? _selectedToolId;
  bool _isRotateMode = false;
  int _appliedRotationQuarterTurns = 0;
  int _pendingRotationQuarterTurns = 0;
  String? _selectedRotateOptionId;
  bool _isFrameMode = false;
  String? _appliedFrameId;
  String? _pendingFrameId;
  bool _isFilterMode = false;
  String _appliedFilterId = 'original';
  String _pendingFilterId = 'original';
  bool _isAdjustMode = false;
  String _selectedAdjustOptionId = 'brightness';
  Map<String, double> _appliedAdjustValues = {};
  Map<String, double> _pendingAdjustValues = {};
  bool _isTrimMode = false;
  bool _isTrimLoading = false;
  bool _trimLoadError = false;
  bool _isTrimPlaying = false;
  Trimmer? _trimmer;
  String? _trimmerLoadedPath;
  double _totalTrimDurationMs = 0.0;
  double _pendingTrimStartMs = 0.0;
  double _pendingTrimEndMs = 0.0;
  int? _selectedPresetSeconds;
  int _trimViewerResetCounter = 0;
  Uint8List? _thumbnailBytes;

  @override
  void initState() {
    super.initState();
    _currentVideoFile = widget.videoFile;
    _sourceVideoFile = widget.sourceVideoFile ?? widget.videoFile;
    _trimStartMs = widget.initialStartMs;
    _trimEndMs = widget.initialEndMs;
    _initVideo(_currentVideoFile);
    _loadVideoThumbnail(_currentVideoFile);
  }

  Future<void> _loadVideoThumbnail(File file) async {
    final bytes = await VideoEditorService.extractVideoThumbnail(file);
    if (!mounted) return;
    if (bytes != null) {
      setState(() {
        _thumbnailBytes = bytes;
      });
    }
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerUpdated);
      controller.dispose();
    }
  }

  Future<void> _initVideo(File file) async {
    _disposeController();
    setState(() {
      _isInitializing = true;
      _hasError = false;
    });

    final controller = VideoPlayerController.file(file);
    controller.addListener(_onControllerUpdated);
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted || _controller != controller) return;
      setState(() {
        _isInitializing = false;
        _trimmedDuration ??= controller.value.duration;
      });
    } catch (e) {
      debugPrint('Error initializing EditFlickVideoScreen video: $e');
      if (!mounted || _controller != controller) return;
      setState(() {
        _isInitializing = false;
        _hasError = true;
      });
    }
  }

  void _onControllerUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _disposeController();
    _trimmer?.dispose();
    _trimmer = null;
    super.dispose();
  }

  Future<void> _togglePlayPause() async {
    if (_isTrimMode) {
      if (_isTrimLoading ||
          _trimLoadError ||
          _isProcessing ||
          _trimmer == null) {
        return;
      }
      final bool playbackState = await _trimmer!.videoPlaybackControl(
        startValue: _pendingTrimStartMs,
        endValue: _pendingTrimEndMs,
      );
      if (mounted) {
        setState(() => _isTrimPlaying = playbackState);
      }
      return;
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  Duration get _effectiveTrimMaxDuration => _selectedPresetSeconds != null
      ? Duration(seconds: _selectedPresetSeconds!)
      : widget.maxDuration;

  List<int> get _visiblePresetDurations {
    if (_totalTrimDurationMs <= 0) return const [];
    return _presetDurationsSeconds
        .where((seconds) => (seconds * 1000) < _totalTrimDurationMs - 400)
        .toList();
  }

  Future<void> _enterTrimMode() async {
    if (_isProcessing || _isInitializing) return;

    if (_controller?.value.isPlaying == true) {
      await _controller?.pause();
    }
    if (!mounted) return;

    final bool needsLoad =
        _trimmer == null || _trimmerLoadedPath != _sourceVideoFile.path;

    setState(() {
      _selectedToolId = 'trim';
      _isTrimMode = true;
      _isRotateMode = false;
      _isFrameMode = false;
      _isFilterMode = false;
      _isAdjustMode = false;
      _isTrimPlaying = false;
      _selectedPresetSeconds = null;
      _isTrimLoading = needsLoad;
      _trimLoadError = false;
    });

    if (needsLoad) {
      _trimmer?.dispose();
      final trimmer = Trimmer();
      _trimmer = trimmer;
      try {
        await trimmer.loadVideo(videoPath: _sourceVideoFile.path);
        if (!mounted || _trimmer != trimmer) return;
        _trimmerLoadedPath = _sourceVideoFile.path;
      } catch (e) {
        debugPrint('Error loading video in EditFlickVideoScreen trim: $e');
        if (!mounted || _trimmer != trimmer) return;
        setState(() {
          _isTrimLoading = false;
          _trimLoadError = true;
        });
        return;
      }
    }

    final double totalMs =
        _trimmer?.videoPlayerController?.value.duration.inMilliseconds
            .toDouble() ??
        0.0;
    final double maxMs = widget.maxDuration.inMilliseconds.toDouble();
    final double start = (_trimStartMs ?? 0.0).clamp(0.0, totalMs);
    final double defaultEnd = math.min(totalMs, start + maxMs);
    final double end = (_trimEndMs ?? defaultEnd).clamp(
      start,
      math.min(totalMs, start + maxMs),
    );

    if (!mounted) return;
    setState(() {
      _totalTrimDurationMs = totalMs;
      _pendingTrimStartMs = start;
      _pendingTrimEndMs = end;
      _isTrimLoading = false;
      _trimLoadError = false;
      _trimViewerResetCounter++;
    });
  }

  Future<void> _selectDurationPreset(int seconds) async {
    if (_isTrimLoading ||
        _trimLoadError ||
        _isProcessing ||
        _totalTrimDurationMs <= 0) {
      return;
    }

    final trimmerController = _trimmer?.videoPlayerController;
    if (trimmerController != null && trimmerController.value.isPlaying) {
      await trimmerController.pause();
    }
    if (!mounted) return;

    final int? nextPreset = _selectedPresetSeconds == seconds ? null : seconds;
    final double nextMaxMs =
        (nextPreset != null
                ? Duration(seconds: nextPreset)
                : widget.maxDuration)
            .inMilliseconds
            .toDouble();

    final double maxPossibleStart = math.max(
      0.0,
      _totalTrimDurationMs - nextMaxMs,
    );
    final double nextStart = _pendingTrimStartMs.clamp(0.0, maxPossibleStart);
    final double nextEnd = math.min(_totalTrimDurationMs, nextStart + nextMaxMs);

    setState(() {
      _isTrimPlaying = false;
      _selectedPresetSeconds = nextPreset;
      _pendingTrimStartMs = nextStart;
      _pendingTrimEndMs = nextEnd;
      _trimViewerResetCounter++;
    });

    await trimmerController?.seekTo(Duration(milliseconds: nextStart.round()));
  }

  Future<void> _saveTrimInEditScreen() async {
    if (_isTrimLoading || _trimLoadError || _isProcessing || _trimmer == null) {
      if (!_isProcessing && _isTrimMode) {
        setState(() {
          _isTrimMode = false;
          _selectedToolId = null;
          _isTrimPlaying = false;
        });
      }
      return;
    }

    final trimmerController = _trimmer?.videoPlayerController;
    if (trimmerController != null && trimmerController.value.isPlaying) {
      await trimmerController.pause();
      if (mounted) {
        setState(() => _isTrimPlaying = false);
      }
    }

    final double maxMs = _effectiveTrimMaxDuration.inMilliseconds.toDouble();
    final double clampedStart = _pendingTrimStartMs.clamp(
      0.0,
      _totalTrimDurationMs,
    );
    final double clampedEnd = _pendingTrimEndMs.clamp(
      clampedStart,
      math.min(_totalTrimDurationMs, clampedStart + maxMs),
    );

    if (clampedEnd - clampedStart < 500) {
      showToast(message: 'Please select at least 1 second of video');
      return;
    }

    final bool unchangedExistingTrim =
        _currentVideoFile.path != _sourceVideoFile.path &&
        (clampedStart - (_trimStartMs ?? 0.0)).abs() < 100 &&
        (clampedEnd - (_trimEndMs ?? _totalTrimDurationMs)).abs() < 100;
    if (unchangedExistingTrim) {
      if (!mounted) return;
      setState(() {
        _isTrimMode = false;
        _selectedToolId = null;
      });
      return;
    }

    final bool isFullClipUntouched =
        clampedStart <= 100 &&
        clampedEnd >= _totalTrimDurationMs - 100 &&
        _totalTrimDurationMs <= maxMs;

    if (isFullClipUntouched) {
      final bool fileChanged = _currentVideoFile.path != _sourceVideoFile.path;
      if (!mounted) return;
      setState(() {
        _currentVideoFile = _sourceVideoFile;
        _trimStartMs = 0.0;
        _trimEndMs = _totalTrimDurationMs;
        _trimmedDuration = Duration(milliseconds: _totalTrimDurationMs.round());
        _isTrimMode = false;
        _selectedToolId = null;
      });
      if (fileChanged) {
        await _initVideo(_sourceVideoFile);
        _loadVideoThumbnail(_sourceVideoFile);
      }
      return;
    }

    setState(() => _isProcessing = true);

    try {
      await _trimmer!.saveTrimmedVideo(
        startValue: clampedStart,
        endValue: clampedEnd,
        storageDir: StorageDir.temporaryDirectory,
        onSave: (String? outputPath) async {
          if (!mounted) return;
          if (outputPath == null || outputPath.isEmpty) {
            setState(() => _isProcessing = false);
            showToast(message: 'Failed to trim video');
            return;
          }

          final trimmedFile = File(outputPath);
          setState(() {
            _currentVideoFile = trimmedFile;
            _trimStartMs = clampedStart;
            _trimEndMs = clampedEnd;
            _trimmedDuration = Duration(
              milliseconds: (clampedEnd - clampedStart).round(),
            );
            _isProcessing = false;
            _isTrimMode = false;
            _selectedToolId = null;
          });
          await _initVideo(trimmedFile);
          _loadVideoThumbnail(trimmedFile);
        },
      );
    } catch (e) {
      debugPrint('Error trimming video in EditFlickVideoScreen: $e');
      if (mounted) {
        setState(() => _isProcessing = false);
        showToast(message: 'Failed to trim video');
      }
    }
  }

  List<double>? _matrixForFilterId(String filterId) {
    for (final option in _filterOptions) {
      if (option.id == filterId) return option.matrix;
    }
    return null;
  }

  List<double> _multiplyColorMatrices(List<double> a, List<double> b) {
    final List<double> out = List<double>.filled(20, 0.0);
    for (int row = 0; row < 4; row++) {
      final int r = row * 5;
      for (int col = 0; col < 4; col++) {
        out[r + col] =
            a[r] * b[col] +
            a[r + 1] * b[5 + col] +
            a[r + 2] * b[10 + col] +
            a[r + 3] * b[15 + col];
      }
      out[r + 4] =
          a[r] * b[4] +
          a[r + 1] * b[9] +
          a[r + 2] * b[14] +
          a[r + 3] * b[19] +
          a[r + 4];
    }
    return out;
  }

  List<double>? _buildEffectiveColorMatrix(
    String filterId,
    Map<String, double> adjustValues,
  ) {
    final List<double>? baseMatrix = _matrixForFilterId(filterId);
    final double brightness = adjustValues['brightness'] ?? 0.0;
    final double contrast = adjustValues['contrast'] ?? 0.0;
    final double saturation = adjustValues['saturation'] ?? 0.0;
    final double warmth = adjustValues['warmth'] ?? 0.0;
    final double highlight = adjustValues['highlight'] ?? 0.0;

    final bool hasAdjust =
        brightness.abs() > 0.001 ||
        contrast.abs() > 0.001 ||
        saturation.abs() > 0.001 ||
        warmth.abs() > 0.001 ||
        highlight.abs() > 0.001;

    if (baseMatrix == null && !hasAdjust) return null;

    List<double> result = List<double>.from(
      baseMatrix ??
          const [
            1.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            1.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            1.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            1.0,
            0.0,
          ],
    );

    if (saturation.abs() > 0.001) {
      final double sat = (1.0 + saturation).clamp(0.0, 2.5);
      final double inv = 1.0 - sat;
      const double rw = 0.2126;
      const double gw = 0.7152;
      const double bw = 0.0722;
      result = _multiplyColorMatrices([
        inv * rw + sat,
        inv * gw,
        inv * bw,
        0.0,
        0.0,
        inv * rw,
        inv * gw + sat,
        inv * bw,
        0.0,
        0.0,
        inv * rw,
        inv * gw,
        inv * bw + sat,
        0.0,
        0.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ], result);
    }

    if (warmth.abs() > 0.001) {
      final double rScale = 1.0 + warmth * 0.16;
      final double bScale = 1.0 - warmth * 0.16;
      result = _multiplyColorMatrices([
        rScale,
        0.0,
        0.0,
        0.0,
        warmth * 14.0,
        0.0,
        1.0,
        0.0,
        0.0,
        warmth * 4.0,
        0.0,
        0.0,
        bScale,
        0.0,
        -warmth * 14.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ], result);
    }

    if (contrast.abs() > 0.001) {
      final double factor = contrast >= 0
          ? (1.0 + contrast * 0.8)
          : (1.0 + contrast * 0.6);
      final double offset = 128.0 * (1.0 - factor);
      result = _multiplyColorMatrices([
        factor,
        0.0,
        0.0,
        0.0,
        offset,
        0.0,
        factor,
        0.0,
        0.0,
        offset,
        0.0,
        0.0,
        factor,
        0.0,
        offset,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ], result);
    }

    if (highlight.abs() > 0.001) {
      final double gain = 1.0 + highlight * 0.28;
      final double offset = -highlight * 16.0;
      result = _multiplyColorMatrices([
        gain,
        0.0,
        0.0,
        0.0,
        offset,
        0.0,
        gain,
        0.0,
        0.0,
        offset,
        0.0,
        0.0,
        gain,
        0.0,
        offset,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ], result);
    }

    if (brightness.abs() > 0.001) {
      final double bOffset = brightness * 75.0;
      result = _multiplyColorMatrices([
        1.0,
        0.0,
        0.0,
        0.0,
        bOffset,
        0.0,
        1.0,
        0.0,
        0.0,
        bOffset,
        0.0,
        0.0,
        1.0,
        0.0,
        bOffset,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
      ], result);
    }

    return result;
  }

  double? _aspectRatioForFrameId(String? frameId) {
    if (frameId == null) return null;
    for (final option in _frameOptions) {
      if (option.id == frameId) return option.aspectRatio;
    }
    return null;
  }

  void _enterRotateMode() {
    if (_isProcessing || _isInitializing) return;
    setState(() {
      _selectedToolId = 'rotate';
      _isRotateMode = true;
      _isFrameMode = false;
      _isFilterMode = false;
      _isAdjustMode = false;
      _pendingRotationQuarterTurns = _appliedRotationQuarterTurns;
      _selectedRotateOptionId = null;
    });
  }

  void _enterFrameMode() {
    if (_isProcessing || _isInitializing) return;
    setState(() {
      _selectedToolId = 'frame';
      _isFrameMode = true;
      _isRotateMode = false;
      _isFilterMode = false;
      _isAdjustMode = false;
      _pendingFrameId = _appliedFrameId;
    });
  }

  void _enterFilterMode() {
    if (_isProcessing || _isInitializing) return;
    setState(() {
      _selectedToolId = 'filters';
      _isFilterMode = true;
      _isRotateMode = false;
      _isFrameMode = false;
      _isAdjustMode = false;
      _pendingFilterId = _appliedFilterId;
    });
    if (_thumbnailBytes == null) {
      _loadVideoThumbnail(_currentVideoFile);
    }
  }

  void _enterAdjustMode() {
    if (_isProcessing || _isInitializing) return;
    setState(() {
      _selectedToolId = 'adjust';
      _isAdjustMode = true;
      _isFilterMode = false;
      _isRotateMode = false;
      _isFrameMode = false;
      _pendingAdjustValues = Map<String, double>.from(_appliedAdjustValues);
    });
  }

  void _resetActiveAdjustValue() {
    setState(() {
      final currentVal = _pendingAdjustValues[_selectedAdjustOptionId] ?? 0.0;
      if (currentVal.abs() > 0.001) {
        _pendingAdjustValues[_selectedAdjustOptionId] = 0.0;
      } else {
        _pendingAdjustValues.clear();
      }
    });
  }

  void _handleRotateOptionTap(String optionId) {
    setState(() {
      _selectedRotateOptionId = optionId;
      if (optionId == 'left') {
        _pendingRotationQuarterTurns = (_pendingRotationQuarterTurns + 3) % 4;
      } else if (optionId == 'right') {
        _pendingRotationQuarterTurns = (_pendingRotationQuarterTurns + 1) % 4;
      } else if (optionId == 'reset') {
        _pendingRotationQuarterTurns = 0;
      }
    });
  }

  Future<void> _onTapBack() async {
    if (_isProcessing) return;
    if (_isTrimMode) {
      final trimmerController = _trimmer?.videoPlayerController;
      if (trimmerController != null && trimmerController.value.isPlaying) {
        await trimmerController.pause();
      }
      if (!mounted) return;
      setState(() {
        _isTrimPlaying = false;
        _isTrimMode = false;
        _selectedPresetSeconds = null;
        _selectedToolId = null;
      });
      return;
    }
    if (_isRotateMode) {
      setState(() {
        _pendingRotationQuarterTurns = _appliedRotationQuarterTurns;
        _isRotateMode = false;
        _selectedRotateOptionId = null;
        _selectedToolId = null;
      });
      return;
    }
    if (_isFrameMode) {
      setState(() {
        _pendingFrameId = _appliedFrameId;
        _isFrameMode = false;
        _selectedToolId = null;
      });
      return;
    }
    if (_isFilterMode) {
      setState(() {
        _pendingFilterId = _appliedFilterId;
        _isFilterMode = false;
        _selectedToolId = null;
      });
      return;
    }
    if (_isAdjustMode) {
      setState(() {
        _pendingAdjustValues = Map<String, double>.from(_appliedAdjustValues);
        _isAdjustMode = false;
        _selectedToolId = null;
      });
      return;
    }
    if (Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _onTapDone() async {
    if (_isProcessing) return;

    if (_isTrimMode) {
      await _saveTrimInEditScreen();
      return;
    }

    if (_isRotateMode) {
      setState(() {
        _appliedRotationQuarterTurns = _pendingRotationQuarterTurns;
        _isRotateMode = false;
        _selectedRotateOptionId = null;
        _selectedToolId = null;
      });
      return;
    }

    if (_isFrameMode) {
      setState(() {
        _appliedFrameId = _pendingFrameId;
        _isFrameMode = false;
        _selectedToolId = null;
      });
      return;
    }

    if (_isFilterMode) {
      setState(() {
        _appliedFilterId = _pendingFilterId;
        _isFilterMode = false;
        _selectedToolId = null;
      });
      return;
    }

    if (_isAdjustMode) {
      setState(() {
        _appliedAdjustValues = Map<String, double>.from(_pendingAdjustValues);
        _isAdjustMode = false;
        _selectedToolId = null;
      });
      return;
    }

    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    if (!mounted) return;

    final double? targetAspectRatio = _aspectRatioForFrameId(_appliedFrameId);
    final List<double>? targetColorMatrix = _buildEffectiveColorMatrix(
      _appliedFilterId,
      _appliedAdjustValues,
    );
    File outputFile = _currentVideoFile;
    File outputSourceFile = _sourceVideoFile;
    if (_appliedRotationQuarterTurns != 0 ||
        targetAspectRatio != null ||
        targetColorMatrix != null) {
      setState(() => _isProcessing = true);
      final processedFile = await VideoEditorService.processVideo(
        _currentVideoFile,
        quarterTurns: _appliedRotationQuarterTurns,
        targetAspectRatio: targetAspectRatio,
        colorMatrix: targetColorMatrix,
      );
      if (!mounted) return;
      if (processedFile == null) {
        setState(() => _isProcessing = false);
        showToast(message: 'Failed to process video');
        return;
      }
      outputFile = processedFile;
      outputSourceFile = processedFile;
      setState(() => _isProcessing = false);
    }

    final Duration fallbackDuration =
        (controller != null && controller.value.isInitialized)
        ? controller.value.duration
        : Duration.zero;
    final Duration finalDuration = _trimmedDuration ?? fallbackDuration;
    final double finalEndMs =
        _trimEndMs ?? finalDuration.inMilliseconds.toDouble();

    Navigator.of(context).pop(
      VideoTrimResult(
        trimmedFile: outputFile,
        sourceFile: outputSourceFile,
        startMs: _trimStartMs ?? 0.0,
        endMs: finalEndMs,
        trimmedDuration: finalDuration,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final VideoPlayerController? controller = _isTrimMode
        ? _trimmer?.videoPlayerController
        : _controller;
    final bool isInitialized =
        controller != null && controller.value.isInitialized;
    final bool isPreviewLoading = _isTrimMode
        ? _isTrimLoading
        : _isInitializing;
    final bool hasPreviewError = _isTrimMode ? _trimLoadError : _hasError;
    final bool isPlaying = _isTrimMode
        ? _isTrimPlaying
        : (isInitialized && controller.value.isPlaying);

    final int activeQuarterTurns = _isRotateMode
        ? _pendingRotationQuarterTurns
        : _appliedRotationQuarterTurns;
    final String? activeFrameId = _isFrameMode
        ? _pendingFrameId
        : _appliedFrameId;
    final double? activeFrameRatio = _aspectRatioForFrameId(activeFrameId);
    final String activeFilterId = _isFilterMode
        ? _pendingFilterId
        : _appliedFilterId;
    final Map<String, double> activeAdjustValues = _isAdjustMode
        ? _pendingAdjustValues
        : _appliedAdjustValues;
    final List<double>? activeFilterMatrix = _buildEffectiveColorMatrix(
      activeFilterId,
      activeAdjustValues,
    );
    final bool isSubMode =
        _isTrimMode ||
        _isRotateMode ||
        _isFrameMode ||
        _isFilterMode ||
        _isAdjustMode;
    final String screenTitle = _isTrimMode
        ? 'Trim'
        : (_isAdjustMode
              ? 'Adjust'
              : (_isFilterMode
                    ? 'Filter'
                    : (_isFrameMode
                          ? 'Framing'
                          : (_isRotateMode ? 'Rotate' : 'Edit Video'))));

    return PopScope(
      canPop: !_isProcessing && !isSubMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isProcessing && isSubMode) {
          _onTapBack();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 0),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4.w,
                          vertical: 4.h,
                        ),
                        child: PrimaryBackButton(onTap: _onTapBack),
                      ),
                    ),
                    Text(
                      screenTitle,
                      style: AppTextStyles.pageTitleTextStyle(
                        context,
                      ).copyWith(fontSize: 17.sp),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _isProcessing
                          ? Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4.w,
                                vertical: 4.h,
                              ),
                              child: Loader(
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _onTapDone,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 4.w,
                                  vertical: 4.h,
                                ),
                                child: Text(
                                  'Done',
                                  style: AppTextStyles.bodyText.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 16.h),
                  child: ClipRRect(
                    child: Container(
                      width: double.infinity,
                      color: Theme.of(context).colorScheme.background,
                      child: isPreviewLoading
                          ? Center(
                              child: Loader(
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : hasPreviewError || !isInitialized
                          ? Center(
                              child: Text(
                                'Unable to load video',
                                style: AppTextStyles.bodyText.copyWith(
                                  color: Colors.white70,
                                  fontSize: 14.sp,
                                ),
                              ),
                            )
                          : GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _togglePlayPause,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Center(
                                    child: Builder(
                                      builder: (context) {
                                        final double rawW =
                                            controller.value.size.width > 0
                                            ? controller.value.size.width
                                            : ((controller.value.aspectRatio > 0
                                                      ? controller
                                                            .value
                                                            .aspectRatio
                                                      : 9 / 16) *
                                                  1000);
                                        final double rawH =
                                            controller.value.size.height > 0
                                            ? controller.value.size.height
                                            : 1000;
                                        final double displayW =
                                            activeQuarterTurns.isOdd
                                            ? rawH
                                            : rawW;
                                        final double displayH =
                                            activeQuarterTurns.isOdd
                                            ? rawW
                                            : rawH;
                                        final double displayRatio =
                                            displayW / displayH;
                                        return ClipRRect(
                                          child: AspectRatio(
                                            aspectRatio:
                                                activeFrameRatio ??
                                                displayRatio,
                                            child: FittedBox(
                                              fit: BoxFit.cover,
                                              clipBehavior: Clip.hardEdge,
                                              child: SizedBox(
                                                width: displayW,
                                                height: displayH,
                                                child: RotatedBox(
                                                  quarterTurns:
                                                      activeQuarterTurns,
                                                  child: ColorFiltered(
                                                    colorFilter:
                                                        activeFilterMatrix !=
                                                            null
                                                        ? ColorFilter.matrix(
                                                            activeFilterMatrix,
                                                          )
                                                        : const ColorFilter.mode(
                                                            Colors.transparent,
                                                            BlendMode.dst,
                                                          ),
                                                    child: VideoPlayer(
                                                      controller,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  if (!isPlaying)
                                    Center(
                                      child: _buildPlaybackButton(
                                        icon: Icons.play_arrow_rounded,
                                        iconSize: 28.sp,
                                        onTap: _togglePlayPause,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              if (_isTrimMode)
                _buildTrimPanel(context, txt, isDarkMode)
              else if (_isAdjustMode)
                _buildAdjustPanel(context, txt, isDarkMode)
              else
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.w),
                  child: SizedBox(
                    height: _isFilterMode ? 84.h : 60.h,
                    child: _isFilterMode
                        ? _buildFilterOptionsRow(context, txt, isDarkMode)
                        : (_isFrameMode
                              ? _buildFrameOptionsRow(context, txt, isDarkMode)
                              : (_isRotateMode
                                    ? _buildRotateOptionsRow(
                                        context,
                                        txt,
                                        isDarkMode,
                                      )
                                    : Row(
                                        children: [
                                          for (
                                            int index = 0;
                                            index < _tools.length;
                                            index++
                                          ) ...[
                                            if (index > 0) SizedBox(width: 8.w),
                                            Expanded(
                                              child: Builder(
                                                builder: (context) {
                                                  final tool = _tools[index];
                                                  final bool isSelected =
                                                      _selectedToolId ==
                                                      tool.id;
                                                  final Color itemColor =
                                                      isSelected
                                                      ? Theme.of(
                                                          context,
                                                        ).colorScheme.onPrimary
                                                      : (isDarkMode
                                                            ? Colors.white
                                                            : txt.heading);
                                                  return GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: () {
                                                      if (tool.id == 'trim') {
                                                        _enterTrimMode();
                                                      } else if (tool.id ==
                                                          'filters') {
                                                        _enterFilterMode();
                                                      } else if (tool.id ==
                                                          'adjust') {
                                                        _enterAdjustMode();
                                                      } else if (tool.id ==
                                                          'frame') {
                                                        _enterFrameMode();
                                                      } else if (tool.id ==
                                                          'rotate') {
                                                        _enterRotateMode();
                                                      } else {
                                                        setState(() {
                                                          _selectedToolId =
                                                              tool.id;
                                                        });
                                                      }
                                                    },
                                                    child: Container(
                                                      height: double.infinity,
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                            horizontal: 4.w,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: isDarkMode
                                                            ? const Color(
                                                                0xFF281F24,
                                                              )
                                                            : const Color(
                                                                0xFFFDF0F4,
                                                              ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              AppRadius.card,
                                                            ),
                                                        border: Border.all(
                                                          color: isSelected
                                                              ? AppColors
                                                                    .primaryColor
                                                              : Colors
                                                                    .transparent,
                                                          width: 1.2,
                                                        ),
                                                      ),
                                                      child: Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          tool.icon,
                                                          const SizedBox(
                                                            height: 5,
                                                          ),
                                                          FittedBox(
                                                            fit: BoxFit
                                                                .scaleDown,
                                                            child: Text(
                                                              tool.label,
                                                              style: AppTextStyles
                                                                  .bodyText
                                                                  .copyWith(
                                                                    color:
                                                                        itemColor,
                                                                    fontSize:
                                                                        9.sp,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w500,
                                                                  ),
                                                              maxLines: 1,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                        ],
                                      ))),
                  ),
                ),
              SizedBox(height: 15.h),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrimPanel(
    BuildContext context,
    AppTextColors txt,
    bool isDarkMode,
  ) {
    if (_isTrimLoading || _trimmer == null) {
      return SizedBox(
        height: 80.h,
        child: Center(
          child: Loader(color: Theme.of(context).colorScheme.onPrimary),
        ),
      );
    }

    if (_trimLoadError) {
      return SizedBox(
        height: 80.h,
        child: Center(
          child: Text(
            'Unable to load trimmer',
            style: AppTextStyles.bodyText.copyWith(
              color: txt.body,
              fontSize: 13.sp,
            ),
          ),
        ),
      );
    }

    final visibleDurations = _visiblePresetDurations;
    final Color selectedBg = Theme.of(context).colorScheme.onPrimary;
    final Color unselectedBg = isDarkMode
        ? const Color(0xFF281F24)
        : Colors.white;
    final Color unselectedText = isDarkMode ? Colors.white : txt.heading;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w),
          child: TrimViewer(
            key: ValueKey('edit_flick_trim_viewer_$_trimViewerResetCounter'),
            trimmer: _trimmer!,
            viewerHeight: 40,
            viewerWidth: MediaQuery.of(context).size.width - 32.w,
            type: ViewerType.auto,
            maxVideoLength: _effectiveTrimMaxDuration,
            minVideoLength: const Duration(seconds: 1),
            initialStartValue: _pendingTrimStartMs,
            initialEndValue: _pendingTrimEndMs,
            showDuration: true,
            durationStyle: DurationStyle.FORMAT_MM_SS,
            durationTextStyle: AppTextStyles.subText.copyWith(
              color: txt.body,
              fontSize: 12.5,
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
              thumbnailQuality: 90,
              borderRadius: 8,
            ),
            onChangeStart: (value) {
              if (mounted) {
                setState(() => _pendingTrimStartMs = value);
              }
            },
            onChangeEnd: (value) {
              if (mounted) {
                setState(() => _pendingTrimEndMs = value);
              }
            },
            onChangePlaybackState: (value) {
              if (mounted && _isTrimPlaying != value) {
                setState(() => _isTrimPlaying = value);
              }
            },
          ),
        ),
        if (visibleDurations.isNotEmpty) ...[
          SizedBox(height: 12.h),
          SingleChildScrollView(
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
                            vertical: 7.h,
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
                              color: isSelected
                                  ? Colors.white
                                  : unselectedText,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAdjustPanel(
    BuildContext context,
    AppTextColors txt,
    bool isDarkMode,
  ) {
    final Color primaryBrand = Theme.of(context).colorScheme.onPrimary;
    final double currentSliderValue =
        (_pendingAdjustValues[_selectedAdjustOptionId] ?? 0.0).clamp(-1.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14.w),
          child: Row(
            children: [
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.5.h,
                    activeTrackColor: primaryBrand,
                    inactiveTrackColor: isDarkMode
                        ? Colors.white24
                        : Colors.grey.shade300,
                    thumbColor: primaryBrand,
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7.r),
                    overlayShape: RoundSliderOverlayShape(overlayRadius: 14.r),
                    trackShape: const RectangularSliderTrackShape(),
                  ),
                  child: Slider(
                    value: currentSliderValue,
                    min: -1.0,
                    max: 1.0,
                    onChanged: (value) {
                      setState(() {
                        _pendingAdjustValues[_selectedAdjustOptionId] = value;
                      });
                    },
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _resetActiveAdjustValue,
                child: Padding(
                  padding: EdgeInsets.all(6.w),
                  child: Icon(
                    Icons.refresh_rounded,
                    color: primaryBrand,
                    size: 22.sp,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 8.h),
        SizedBox(
          height: 60.h,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: 12.w),
            itemCount: _adjustOptions.length,
            separatorBuilder: (_, __) => SizedBox(width: 8.w),
            itemBuilder: (context, index) {
              final option = _adjustOptions[index];
              final bool isSelected = _selectedAdjustOptionId == option.id;
              final Color cardBg = isSelected
                  ? primaryBrand
                  : (isDarkMode ? const Color(0xFF281F24) : Colors.white);
              final Color itemColor = isSelected
                  ? Colors.white
                  : (isDarkMode ? Colors.white : txt.heading);

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    _selectedAdjustOptionId = option.id;
                  });
                },
                child: Container(
                  width: 74.w,
                  padding: EdgeInsets.symmetric(horizontal: 6.w),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(
                      color: isSelected
                          ? primaryBrand
                          : Theme.of(context).colorScheme.outlineVariant
                                .withValues(alpha: isDarkMode ? 0.25 : 0.35),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        option.assetPath,
                        width: option.iconSize.w,
                        height: option.iconSize.h,
                        color: itemColor,
                      ),
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          option.label,
                          style: AppTextStyles.bodyText.copyWith(
                            color: itemColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterOptionsRow(
    BuildContext context,
    AppTextColors txt,
    bool isDarkMode,
  ) {
    final Color primaryBrand = Theme.of(context).colorScheme.onPrimary;
    final Uint8List? thumbBytes = _thumbnailBytes;

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: _filterOptions.length,
      separatorBuilder: (_, __) => SizedBox(width: 10.w),
      itemBuilder: (context, index) {
        final option = _filterOptions[index];
        final bool isSelected = _pendingFilterId == option.id;
        final List<double>? matrix = option.matrix;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() {
              _pendingFilterId = option.id;
            });
          },
          child: SizedBox(
            width: 52.w,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 52.w,
                  height: 52.h,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: isSelected
                          ? primaryBrand
                          : Theme.of(context).colorScheme.outlineVariant
                                .withValues(alpha: isDarkMode ? 0.25 : 0.35),
                      width: isSelected ? 1.7 : 1.0,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8.r),
                    child: ColorFiltered(
                      colorFilter: matrix != null
                          ? ColorFilter.matrix(matrix)
                          : const ColorFilter.mode(
                              Colors.transparent,
                              BlendMode.dst,
                            ),
                      child: thumbBytes != null
                          ? Image.memory(thumbBytes, fit: BoxFit.cover)
                          : Container(
                              color: isDarkMode
                                  ? const Color(0xFF281F24)
                                  : const Color(0xFF2C3E50),
                              child: Center(
                                child: Icon(
                                  Icons.movie_outlined,
                                  size: 20.sp,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                SizedBox(height: 5.h),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    option.label,
                    style: AppTextStyles.bodyText.copyWith(
                      color: isSelected
                          ? primaryBrand
                          : (isDarkMode ? Colors.white : txt.heading),
                      fontSize: 12.5,
                      fontWeight: isSelected
                          ? FontWeight.w500
                          : FontWeight.w400,
                    ),
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFrameOptionsRow(
    BuildContext context,
    AppTextColors txt,
    bool isDarkMode,
  ) {
    final Color primaryBrand = Theme.of(context).colorScheme.onPrimary;
    return Row(
      children: [
        for (int index = 0; index < _frameOptions.length; index++) ...[
          if (index > 0) SizedBox(width: 8.w),
          Expanded(
            child: Builder(
              builder: (context) {
                final option = _frameOptions[index];
                final bool isSelected = _pendingFrameId == option.id;
                final Color cardBg = isSelected
                    ? primaryBrand
                    : (isDarkMode ? const Color(0xFF281F24) : Colors.white);
                final Color itemColor = isSelected
                    ? Colors.white
                    : (isDarkMode ? Colors.white : txt.heading);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() {
                      _pendingFrameId = option.id;
                    });
                  },
                  child: Container(
                    height: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: 4.w),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: isSelected
                            ? primaryBrand
                            : Theme.of(context).colorScheme.outlineVariant
                                  .withValues(alpha: isDarkMode ? 0.25 : 0.35),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 22.h,
                          child: Center(
                            child: Container(
                              width: option.iconWidth.w,
                              height: option.iconHeight.h,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(5.r),
                                border: Border.all(
                                  color: itemColor,
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            option.label,
                            style: AppTextStyles.bodyText.copyWith(
                              color: itemColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRotateOptionsRow(
    BuildContext context,
    AppTextColors txt,
    bool isDarkMode,
  ) {
    final Color primaryBrand = Theme.of(context).colorScheme.onPrimary;
    return Row(
      children: [
        for (int index = 0; index < _rotateOptions.length; index++) ...[
          if (index > 0) SizedBox(width: 10.w),
          Expanded(
            child: Builder(
              builder: (context) {
                final option = _rotateOptions[index];
                final bool isSelected = _selectedRotateOptionId == option.id;
                final Color cardBg = isSelected
                    ? primaryBrand
                    : (isDarkMode ? const Color(0xFF281F24) : Colors.white);
                final Color itemColor = isSelected
                    ? Colors.white
                    : (option.id == 'reset'
                          ? primaryBrand
                          : (isDarkMode ? Colors.white : txt.heading));
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _handleRotateOptionTap(option.id),
                  child: Container(
                    height: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: 6.w),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: isSelected
                            ? primaryBrand
                            : Theme.of(context).colorScheme.outlineVariant
                                  .withValues(alpha: isDarkMode ? 0.25 : 0.35),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(option.icon, size: 21.sp, color: itemColor),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            option.label,
                            style: AppTextStyles.bodyText.copyWith(
                              color: itemColor,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaybackButton({
    required IconData icon,
    required double iconSize,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 44.w,
        height: 44.w,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.48),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(icon, color: Colors.white, size: iconSize),
        ),
      ),
    );
  }
}
