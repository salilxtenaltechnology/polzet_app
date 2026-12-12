// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
// ignore: depend_on_referenced_packages
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as path;
import 'package:polzet_app/core/constants/feather_icons_compat.dart';
import 'package:provider/provider.dart';

import '../../../../../api/api_service.dart';
import '../../../../../api/app_api.dart';
import '../../../../../api/services/image/image_picker_service.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_radius.dart';
import '../../../../../core/themes/app_text_colors.dart';
import '../../../../../core/themes/app_text_styles.dart';
import '../../../../../data/token/shared_preferences.dart';
import '../../../../../gen/assets.gen.dart';
import '../../../../../languages/l10n/generated/app_localizations.dart';
import '../../../../../models/poll/inspired_poll_data.dart';
import '../../../../../provider/user_provider.dart';
import '../../../../../widgets/appbar/common_appbar.dart';
import '../../../../../widgets/banner/ai_generation_limit_banner.dart';
import '../../../../../widgets/button/generate_question_button.dart';
import '../../../../../widgets/button/generate_option_button.dart';
import '../../../../../widgets/button/generate_description_button.dart';
import '../../../../../widgets/custom_text_styles.dart';
import '../../../../../widgets/dotted_border/dotted_border.dart';
import '../../../../../widgets/loader.dart';
import '../../../../../widgets/show_toast.dart';
import '../../../../../widgets/text_field/secondry_textfield.dart';
import '../../../../../mixin/utility_mixins.dart';
import '../share/share_poll_screen.dart';
import '../widgets/inspired_poll_card.dart';
import '../widgets/poll_keyboard_dismiss_wrapper.dart';

class NewAnonymousPoll extends StatefulWidget {
  final String? initialQuestion;
  final String? initialDescription;
  final List<String>? initialOptions;
  final String? initialVotingType;
  final InspiredPollData? inspiredData;
  final String? inspiredPostId;

  const NewAnonymousPoll({
    super.key,
    this.initialQuestion,
    this.initialDescription,
    this.initialOptions,
    this.initialVotingType,
    this.inspiredData,
    this.inspiredPostId,
  });

  @override
  State<NewAnonymousPoll> createState() => _NewAnonymousPollState();
}

class _NewAnonymousPollState extends State<NewAnonymousPoll> with UtilityMixin {
  int _currentStep = 0;
  final ScrollController _scrollController = ScrollController();
  final ApiService service = ApiService();
  final TextEditingController questionController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  final FocusNode questionFocusNode = FocusNode();

  final List<TextEditingController> optionControllers = [];
  final List<File?> _images = [];
  final List<String> optionErrorTexts = [];
  static const int minOptions = 2;
  static const int maxOptions = 4;

  // API loading & validation state
  bool _isLoading = false;
  String questionErrorText = '';
  String optionsErrorText = '';
  String categoryErrorText = '';

  bool _isGeneratingQuestion = false;
  bool _hasGeneratedQuestion = false;
  bool _isGeneratingOptions = false;
  bool _hasGeneratedOptions = false;
  bool _isGeneratingDescription = false;
  bool _hasGeneratedDescription = false;
  bool _isMultiChoice = false;
  String? _selectedCategory;

  final List<Map<String, dynamic>> _categories = [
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

  int _remainingGenerations = 8;
  int _dailyLimit = 8;

  Future<void> _loadSavedAiLimit() async {
    final limitData = await SharedPrefService.getAiLimitData();
    if (mounted) {
      setState(() {
        _remainingGenerations = limitData['remaining'] ?? 8;
        _dailyLimit = limitData['daily_limit'] ?? 8;
      });
    }
  }

  void _updateAiLimitFromResponse(Map<String, dynamic>? response) {
    if (response == null) return;
    final rawRemaining =
        response['remaining'] ?? response['data']?['remaining'];
    final rawLimit =
        response['daily_limit'] ?? response['data']?['daily_limit'];

    if (rawRemaining != null) {
      final parsedRemaining = int.tryParse(rawRemaining.toString());
      if (parsedRemaining != null && mounted) {
        setState(() {
          _remainingGenerations = parsedRemaining;
        });
      }
    } else {
      if (mounted && _remainingGenerations > 0) {
        setState(() {
          _remainingGenerations -= 1;
        });
      }
    }

    if (rawLimit != null) {
      final parsedLimit = int.tryParse(rawLimit.toString());
      if (parsedLimit != null && mounted) {
        setState(() {
          _dailyLimit = parsedLimit;
        });
      }
    }

    SharedPrefService.saveAiLimitData(
      remaining: _remainingGenerations,
      dailyLimit: _dailyLimit,
    );
  }

  // Hint animation state
  int _currentHintIndex = 0;
  Timer? _hintTimer;
  List<String> get _hintTexts => [
    AppLocalizations.of(context)!.pleaseenteraquestion,
    AppLocalizations.of(context)!.pleaseenteratopic,
  ];

  final _dio = Dio();

  @override
  void initState() {
    super.initState();
    if (widget.initialQuestion != null &&
        widget.initialQuestion!.trim().isNotEmpty) {
      questionController.text = widget.initialQuestion!;
    }
    if (widget.initialDescription != null &&
        widget.initialDescription!.trim().isNotEmpty) {
      descriptionController.text = widget.initialDescription!;
    }
    if (widget.initialVotingType != null &&
        widget.initialVotingType!.trim().isNotEmpty) {
      final v = widget.initialVotingType!.trim().toLowerCase();
      _isMultiChoice = v.contains('rank') || v.contains('multi');
    }
    _loadSavedAiLimit();
    questionController.addListener(_onQuestionChanged);
    _initializeOptionFields();
    _startHintAnimation();

    final hasAutoFilled =
        (widget.initialQuestion != null &&
            widget.initialQuestion!.trim().isNotEmpty) ||
        (widget.initialOptions != null && widget.initialOptions!.isNotEmpty) ||
        (widget.initialVotingType != null &&
            widget.initialVotingType!.trim().isNotEmpty);
    if (hasAutoFilled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        showToast(message: 'Poll auto-filled! Review & publish');
      });
    }
  }

  void _startHintAnimation() {
    _hintTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (mounted) {
        setState(() {
          _currentHintIndex = (_currentHintIndex + 1) % _hintTexts.length;
        });
      }
    });
  }

  Future<void> generateQuestion() async {
    if (_remainingGenerations <= 0) {
      showToast(
        message:
            'No AI generations left today. Your credits will reset tomorrow.',
      );
      return;
    }

    final query = questionController.text.trim();

    if (query.isEmpty) {
      setState(() {
        questionErrorText = AppLocalizations.of(context)!.pleaseenteratopic;
      });
      return;
    }

    setState(() {
      _isGeneratingQuestion = true;
    });

    try {
      final response = await service.generateQuestion(input: query);
      debugPrint('generateQuestion response: $response');
      _updateAiLimitFromResponse(response);

      final questionText = response['question']?.toString();
      if (questionText != null && questionText.trim().isNotEmpty) {
        setState(() {
          questionController.text = questionText;
          // Move cursor to the end
          questionController.selection = TextSelection.fromPosition(
            TextPosition(offset: questionController.text.length),
          );
          _hasGeneratedQuestion = true;
        });
        questionFocusNode.requestFocus();
        _onQuestionChanged();
        showToast(message: 'Question generated!');
      } else {
        showToast(
          message:
              response['message']?.toString() ?? 'Failed to generate question',
        );
      }
    } catch (e) {
      debugPrint('generateQuestion error: $e');
      showToast(message: e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingQuestion = false;
        });
      }
    }
  }

  Future<void> generateOptions() async {
    if (_remainingGenerations <= 0) {
      showToast(
        message:
            'No AI generations left today. Your credits will reset tomorrow.',
      );
      return;
    }

    final question = questionController.text.trim();

    if (question.isEmpty) {
      setState(() {
        questionErrorText = AppLocalizations.of(
          context,
        )!.pleaseenteraquestionortopic;
      });
      return;
    }

    setState(() {
      _isGeneratingOptions = true;
    });

    try {
      final response = await service.generateOptions(input: question);
      debugPrint('generateOptions response: $response');
      _updateAiLimitFromResponse(response);

      final List<dynamic>? optionsList = response['options'];
      if (optionsList != null && optionsList.isNotEmpty) {
        setState(() {
          final count = optionsList.length.clamp(minOptions, maxOptions);

          // Ensure we have enough controllers and match arrays
          while (optionControllers.length < count) {
            _images.add(null);
            final controller = TextEditingController();
            controller.addListener(_clearOptionsError);
            optionControllers.add(controller);
            optionErrorTexts.add('');
          }

          // Dispose excess controllers and match arrays
          while (optionControllers.length > count) {
            _images.removeLast();
            final controller = optionControllers.removeLast();
            controller.removeListener(_clearOptionsError);
            controller.dispose();
            optionErrorTexts.removeLast();
          }

          // Populate options
          for (int i = 0; i < count; i++) {
            optionControllers[i].text = optionsList[i].toString();
          }

          _hasGeneratedOptions = true;
        });
        _onOptionChanged();
        showToast(message: 'Options generated!');
      } else {
        showToast(
          message:
              response['message']?.toString() ?? 'Failed to generate options',
        );
      }
    } catch (e) {
      debugPrint('generateOptions error: $e');
      showToast(message: e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingOptions = false;
        });
      }
    }
  }

  Future<void> generateDescription() async {
    if (_remainingGenerations <= 0) {
      showToast(
        message:
            'No AI generations left today. Your credits will reset tomorrow.',
      );
      return;
    }

    final question = questionController.text.trim();
    final options = optionControllers
        .where((controller) => controller.text.trim().isNotEmpty)
        .map((controller) => controller.text.trim())
        .toList();

    if (question.isEmpty) {
      setState(() {
        questionErrorText = AppLocalizations.of(context)!.pleaseenteraquestion;
      });
      return;
    }

    setState(() {
      _isGeneratingDescription = true;
    });

    try {
      final descResponse = await service.generateDescription(
        question: question,
        options: options,
      );
      debugPrint('generateDescription response: $descResponse');
      _updateAiLimitFromResponse(descResponse);

      final String descriptionText =
          (descResponse["description"] ?? descResponse["data"]?["description"])
              ?.toString()
              .trim() ??
          '';

      // Automatically generate hashtags after generating description
      Map<String, dynamic>? hashtagResponse;
      try {
        hashtagResponse = await service.generateHashtags(
          question: question,
          description: descriptionText,
        );
        debugPrint('generateHashtags response: $hashtagResponse');
        if (hashtagResponse['remaining'] != null ||
            hashtagResponse['data']?['remaining'] != null) {
          _updateAiLimitFromResponse(hashtagResponse);
        }
      } catch (e) {
        debugPrint('generateHashtags error: $e');
      }

      final dynamic rawHashtags =
          hashtagResponse?['hashtags'] ??
          hashtagResponse?['data']?['hashtags'] ??
          hashtagResponse?['tags'] ??
          hashtagResponse?['data']?['tags'] ??
          descResponse['hashtags'] ??
          descResponse['data']?['hashtags'];
      List<String> hashtagsList = [];
      if (rawHashtags is List) {
        for (final item in rawHashtags) {
          if (item is Map) {
            final val = (item['name'] ?? item['hashtag'] ?? item['tag'])
                ?.toString()
                .trim();
            if (val != null && val.isNotEmpty) hashtagsList.add(val);
          } else if (item != null) {
            final val = item.toString().trim();
            if (val.isNotEmpty) hashtagsList.add(val);
          }
        }
      } else if (rawHashtags is String) {
        hashtagsList = rawHashtags
            .split(RegExp(r'[\s,]+'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }

      String fullText = descriptionText;
      if (hashtagsList.isNotEmpty) {
        final formattedHashtags = hashtagsList
            .map((h) => h.startsWith('#') ? h : '#$h')
            .join(' ');
        if (fullText.isNotEmpty) {
          fullText = '$fullText\n\n$formattedHashtags';
        } else {
          fullText = formattedHashtags;
        }
      }

      if (fullText.isNotEmpty) {
        setState(() {
          descriptionController.text = fullText;
          descriptionController.selection = TextSelection.fromPosition(
            TextPosition(offset: descriptionController.text.length),
          );
          _hasGeneratedDescription = true;
        });
        showToast(message: 'Description generated!');
      } else {
        showToast(
          message:
              descResponse['message']?.toString() ??
              'Failed to generate description',
        );
      }
    } catch (e) {
      debugPrint('generateDescription error: $e');
      showToast(message: e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingDescription = false;
        });
      }
    }
  }

  void _initializeOptionFields() {
    final options =
        widget.initialOptions?.where((o) => o.trim().isNotEmpty).toList() ?? [];
    final count = options.isNotEmpty
        ? options.length.clamp(minOptions, maxOptions)
        : minOptions;
    for (int i = 0; i < count; i++) {
      _images.add(null);
      final text = i < options.length ? options[i] : '';
      final controller = TextEditingController(text: text);
      controller.addListener(_onOptionChanged);
      optionControllers.add(controller);
      optionErrorTexts.add('');
    }
  }

  void addOptionField() {
    if (optionControllers.length < maxOptions) {
      setState(() {
        _images.add(null);
        final newController = TextEditingController();
        newController.addListener(_onOptionChanged);
        optionControllers.add(newController);
        optionErrorTexts.add('');
      });
    }
  }

  void removeOptionField(int index) {
    if (optionControllers.length > minOptions) {
      setState(() {
        _images.removeAt(index);
        optionControllers[index].removeListener(_onOptionChanged);
        optionControllers[index].dispose();
        optionControllers.removeAt(index);
        optionErrorTexts.removeAt(index);
      });
      _onOptionChanged();
    }
  }

  Future<void> _pickImage(int index) async {
    try {
      int otherSelectedCount = 0;
      for (int i = 0; i < _images.length; i++) {
        if (i != index && _images[i] != null) {
          otherSelectedCount++;
        }
      }
      final int allowedMaxImages = (maxOptions - otherSelectedCount).clamp(
        1,
        maxOptions,
      );

      final List<File>? pickedFiles = await ImagePickerService.pickMultiImages(
        context: context,
        maxImages: allowedMaxImages,
        allowCamera: true,
      );

      if (pickedFiles != null && pickedFiles.isNotEmpty && mounted) {
        setState(() {
          int currentAssignIndex = index;
          for (int k = 0; k < pickedFiles.length; k++) {
            while (currentAssignIndex >= optionControllers.length &&
                optionControllers.length < maxOptions) {
              _images.add(null);
              final newController = TextEditingController();
              newController.addListener(_onOptionChanged);
              optionControllers.add(newController);
              optionErrorTexts.add('');
            }
            if (currentAssignIndex < optionControllers.length) {
              _images[currentAssignIndex] = pickedFiles[k];
              currentAssignIndex++;
            }
          }
          _clearOptionsError();
        });
      }
    } catch (e) {
      showToast(message: 'Error picking image: ${e.toString()}');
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
                    removeImage(index);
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
    if (index < 0 || index >= _images.length || _images[index] == null) return;

    final croppedFile = await ImagePickerService.cropImage(_images[index]!);
    if (croppedFile != null && mounted) {
      setState(() {
        _images[index] = croppedFile;
        _clearOptionsError();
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
          _images[index] = pickedFiles[0];
          _clearOptionsError();
        });
      }
    } catch (e) {
      showToast(message: 'Error replacing image: ${e.toString()}');
    }
  }

  void removeImage(int index) {
    setState(() {
      _images[index] = null;
      _clearOptionsError();
    });
  }

  String _getOptionText(BuildContext context, int index) {
    switch (index) {
      case 0:
        return AppLocalizations.of(context)!.option1;
      case 1:
        return AppLocalizations.of(context)!.option2;
      case 2:
        return AppLocalizations.of(context)!.option3;
      case 3:
        return AppLocalizations.of(context)!.option4;
      default:
        return 'Option ${index + 1}';
    }
  }

  bool _validateStep1() {
    bool isValid = true;

    // Validate question
    if (questionController.text.trim().isEmpty) {
      setState(() {
        questionErrorText = AppLocalizations.of(context)!.pleaseenteraquestion;
      });
      isValid = false;
    }

    // Reset option errors
    setState(() {
      optionsErrorText = '';
      for (int i = 0; i < optionErrorTexts.length; i++) {
        optionErrorTexts[i] = '';
      }
    });

    // Validate options
    final List<int> filledIndices = [];
    int textOnlyCount = 0;
    int imageOnlyCount = 0;
    int imageWithTextCount = 0;

    for (int i = 0; i < optionControllers.length; i++) {
      final text = optionControllers[i].text.trim();
      final hasImage = _images[i] != null;
      if (text.isNotEmpty || hasImage) {
        filledIndices.add(i);
        if (text.isNotEmpty && !hasImage) {
          textOnlyCount++;
        } else if (text.isEmpty && hasImage) {
          imageOnlyCount++;
        } else if (text.isNotEmpty && hasImage) {
          imageWithTextCount++;
        }
      }
    }

    if (filledIndices.length < minOptions) {
      setState(() {
        optionsErrorText = AppLocalizations.of(
          context,
        )!.pleaseenteratleasttwooptions;
      });
      isValid = false;
      return isValid;
    }

    final hasTextOnly = textOnlyCount > 0;
    final hasImageOnly = imageOnlyCount > 0;
    final hasImageWithText = imageWithTextCount > 0;

    // We can't mix text-only options with image-based options (either image-only or image-with-text)
    if (hasTextOnly && (hasImageOnly || hasImageWithText)) {
      setState(() {
        optionsErrorText =
            AppLocalizations.of(context)!.mismatchoptionsdonotmixtextonlyandimageoptions;
      });
      isValid = false;
    }
    // We can't mix image-only options with image-with-text options (i.e. if one image has a label, all images must have a label)
    else if (hasImageOnly && hasImageWithText) {
      setState(() {
        for (int i = 0; i < optionControllers.length; i++) {
          final text = optionControllers[i].text.trim();
          final hasImage = _images[i] != null;
          if (hasImage && text.isEmpty) {
            optionErrorTexts[i] = AppLocalizations.of(context)!.pleaseenterlabel;
          }
        }
      });
      isValid = false;
    }

    return isValid;
  }

  void _onNextStep() {
    if (_validateStep1()) {
      setState(() {
        _currentStep = 1;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
      }
    }
  }

  void _onQuestionChanged() {
    if (questionErrorText.isNotEmpty &&
        questionController.text.trim().isNotEmpty) {
      questionErrorText = '';
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _onOptionChanged() {
    _clearOptionsError();
    if (mounted) {
      setState(() {});
    }
  }

  void _clearOptionsError() {
    // Clear the error for any option if the user typed text or removed the image
    setState(() {
      for (int i = 0; i < optionControllers.length; i++) {
        final text = optionControllers[i].text.trim();
        final hasImage = _images[i] != null;
        if (text.isNotEmpty || !hasImage) {
          optionErrorTexts[i] = '';
        }
      }
    });

    if (optionsErrorText.isNotEmpty) {
      final List<int> filledIndices = [];
      int textOnlyCount = 0;
      int imageOnlyCount = 0;
      int imageWithTextCount = 0;

      for (int i = 0; i < optionControllers.length; i++) {
        final text = optionControllers[i].text.trim();
        final hasImage = _images[i] != null;
        if (text.isNotEmpty || hasImage) {
          filledIndices.add(i);
          if (text.isNotEmpty && !hasImage) {
            textOnlyCount++;
          } else if (text.isEmpty && hasImage) {
            imageOnlyCount++;
          } else if (text.isNotEmpty && hasImage) {
            imageWithTextCount++;
          }
        }
      }

      if (filledIndices.length >= minOptions) {
        final hasTextOnly = textOnlyCount > 0;
        final hasImageOnly = imageOnlyCount > 0;
        final hasImageWithText = imageWithTextCount > 0;

        bool hasMismatch = false;
        if (hasTextOnly && (hasImageOnly || hasImageWithText)) {
          hasMismatch = true;
        } else if (hasImageOnly && hasImageWithText) {
          hasMismatch = true;
        }

        if (!hasMismatch) {
          setState(() {
            optionsErrorText = '';
          });
        }
      }
    }
  }

  Future<void> addAnonymousPoll() async {
    // Clear previous errors
    setState(() {
      questionErrorText = '';
      optionsErrorText = '';
      categoryErrorText = '';
      for (int i = 0; i < optionErrorTexts.length; i++) {
        optionErrorTexts[i] = '';
      }
    });

    if (!_validateStep1()) {
      setState(() {
        _currentStep = 0;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
      }
      return;
    }

    // Validate category
    if (_selectedCategory == null || _selectedCategory!.trim().isEmpty) {
      setState(() {
        categoryErrorText = AppLocalizations.of(context)!.pleaseselectcategory;
      });
      return;
    }

    setState(() => _isLoading = true);

    try {
      final accessToken = await SharedPrefService.getToken();
      final formData = FormData();

      // Common fields
      formData.fields.addAll([
        MapEntry("question", questionController.text.trim()),
        MapEntry("description", descriptionController.text.trim()),
        const MapEntry("poll_type", "anonymous"),
        MapEntry("voting_type", _isMultiChoice ? "ranking" : "single_choice"),
        const MapEntry("is_anonymous", "true"),
      ]);

      if (_selectedCategory != null && _selectedCategory!.isNotEmpty) {
        formData.fields.add(MapEntry('category', _selectedCategory!));
      }

      final originalPostId =
          widget.inspiredPostId ?? widget.inspiredData?.postId;
      if (originalPostId != null && originalPostId.isNotEmpty) {
        formData.fields.add(MapEntry('inspiration_id', originalPostId));
        formData.fields.add(MapEntry('inspired_by_post_id', originalPostId));
        formData.fields.add(MapEntry('parent_post_id', originalPostId));
      }

      // Identify the filled options
      final List<int> filledIndices = [];
      for (int i = 0; i < optionControllers.length; i++) {
        final text = optionControllers[i].text.trim();
        final hasImage = _images[i] != null;
        if (text.isNotEmpty || hasImage) {
          filledIndices.add(i);
        }
      }

      // Add each poll option as a separate field
      for (var index in filledIndices) {
        final optionText = optionControllers[index].text.trim();
        formData.fields.add(MapEntry('poll_options', optionText));
      }

      // Add images and their indices
      final List<int> imageIndices = [];
      int apiOptionIndex = 0;
      for (var index in filledIndices) {
        final imageFile = _images[index];
        if (imageFile != null) {
          final String ext = path.extension(imageFile.path).toLowerCase();
          final String subType = ext.startsWith('.')
              ? ext.substring(1)
              : 'jpeg';
          final multipartFile = await MultipartFile.fromFile(
            imageFile.path,
            filename: path.basename(imageFile.path),
            contentType: MediaType(
              'image',
              subType == 'jpg' ? 'jpeg' : (subType.isEmpty ? 'jpeg' : subType),
            ),
          );
          formData.files.add(MapEntry('images', multipartFile));
          imageIndices.add(apiOptionIndex);
        }
        apiOptionIndex++;
      }

      if (imageIndices.isNotEmpty) {
        formData.fields.add(
          MapEntry('image_indices', jsonEncode(imageIndices)),
        );
      }

      final response = await _dio.post(
        ApiConstants.userPosts,
        data: formData,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );

      debugPrint('Response status: $formData');

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted) return;

        showToast(message: 'New anonymous poll created!');

        final createdQuestion = questionController.text.trim();
        final createdOptions = optionControllers
            .map((c) => c.text.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        final createdImages = _images.whereType<File>().toList();

        String? postId;
        try {
          final data = response.data;
          debugPrint('addAnonymousPoll response data: $data');
          if (data is Map) {
            final inner = data['data'] is Map
                ? data['data']
                : (data['post'] is Map
                    ? data['post']
                    : (data['result'] is Map ? data['result'] : data));
            if (inner is Map) {
              postId = (inner['id'] ??
                      inner['uuid'] ??
                      inner['post_id'] ??
                      inner['public_id'] ??
                      data['id'] ??
                      data['uuid'] ??
                      data['post_id'])
                  ?.toString();
            } else if (data['data'] != null && data['data'] is! List) {
              postId = data['data'].toString();
            }
          }
        } catch (e) {
          debugPrint('Error extracting postId: $e');
        }

        final currentUsername =
            Provider.of<UserProvider>(context, listen: false).username ?? '';

        questionController.clear();
        descriptionController.clear();
        for (final controller in optionControllers) {
          controller.clear();
        }
        for (int i = 0; i < _images.length; i++) {
          _images[i] = null;
        }
        setState(() {
          _selectedCategory = null;
          categoryErrorText = '';
          _currentStep = 0;
        });

        Provider.of<UserProvider>(context, listen: false).clearUserPostsCache();

        navigationPushReplacement(
          context,
          SharePollScreen(
            question: createdQuestion,
            options: createdOptions.isNotEmpty ? createdOptions : null,
            images: createdImages.isNotEmpty ? createdImages : null,
            postId: postId,
            username: currentUsername,
            pollType: 'anonymous',
          ),
        );
      }
    } on DioException catch (e) {
      if (!mounted) return;
      _handleDioError(e);
    } catch (e) {
      if (!mounted) return;
      showToast(message: 'Unexpected error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _handleDioError(DioException e) {
    String errorMsg;

    if (e.response != null) {
      final statusCode = e.response?.statusCode ?? 0;
      final errorData = e.response?.data;

      switch (statusCode) {
        case 400:
          errorMsg = errorData?['message']?.toString() ?? 'Validation failed';
          break;
        case 401:
          errorMsg = 'Unauthorized. Please login again.';
          break;
        case 403:
          errorMsg = 'Access forbidden.';
          break;
        case 500:
          errorMsg = 'Server error. Please try again later.';
          break;
        default:
          errorMsg =
              errorData?['message']?.toString() ??
              'Error: ${e.response?.statusMessage}';
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      errorMsg = 'Connection timeout. Please check your internet.';
    } else if (e.type == DioExceptionType.receiveTimeout) {
      errorMsg = 'Server taking too long to respond.';
    } else {
      errorMsg = 'Connection error: ${e.message}';
    }

    showToast(message: errorMsg);
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _scrollController.dispose();
    questionController.removeListener(_onQuestionChanged);
    questionController.dispose();
    questionFocusNode.dispose();
    descriptionController.dispose();
    for (var controller in optionControllers) {
      controller.removeListener(_onOptionChanged);
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentStep > 0) {
          setState(() => _currentStep = 0);
          if (_scrollController.hasClients) {
            _scrollController.jumpTo(0.0);
          }
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.background,
        appBar: CommonAppBar(
          title: AppLocalizations.of(context)!.askanonymously,
          onBack: () {
            if (_currentStep > 0) {
              setState(() => _currentStep = 0);
              if (_scrollController.hasClients) {
                _scrollController.jumpTo(0.0);
              }
            } else {
              Navigator.of(context).pop();
            }
          },
          actions: [
            AiGenerationLimitBanner(remainingGenerations: _remainingGenerations),
          ],
        ),
        body: PollKeyboardDismissWrapper(
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 12.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: 12.h),

                // Step Indicator
                _buildStepIndicator(),
                SizedBox(height: 18.h),

                // Step 1: Poll Content
                if (_currentStep == 0) ...[
                  // Inspired Poll Card
                  if (widget.inspiredData != null) ...[
                    InspiredPollCard(inspiredData: widget.inspiredData!),
                    SizedBox(height: 15.h),
                  ],

                  Text(
                    AppLocalizations.of(
                      context,
                    )!.sharequestionsprivatelyandgethonestopinionsfrompeople,
                    style: AppTextStyles.subText.copyWith(
                      fontSize: 14,
                      color: txt.body,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Container(
                    margin: EdgeInsets.symmetric(vertical: 12.h),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDarkMode
                          ? const Color.fromARGB(255, 28, 28, 28)
                          : const Color(0XFFFAF7F8).withOpacity(0.8),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: isDarkMode
                            ? Colors.white.withOpacity(0.2)
                            : const Color(0XFF9B3046).withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          FeatherIcons.eyeOff,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(
                              context,
                            )!.yourvoterswillbehiddenonthispoll,
                            style: AppTextStyles.subText.copyWith(
                              fontSize: 13.5,
                              color: txt.title,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildQuestionField(),
                  SizedBox(height: 20.h),
                  _buildOptionsSection(),
                  SizedBox(height: 10.h),
                  _buildVotingModeSection(),
                  SizedBox(height: 20.h),
                ],

                // Step 2: Poll Details
                if (_currentStep == 1) ...[
                  _buildDescriptionField(),
                  SizedBox(height: 20.h),
                  _buildCategorySection(),
                  SizedBox(height: 20.h),
                ],
              ],
            ),
          ),
        ),
        bottomNavigationBar: BottomAppBar(
          color: Theme.of(context).colorScheme.background,
          padding: const EdgeInsets.fromLTRB(16, 5, 16, 40),
          height: 90,
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : (_currentStep == 0 ? _onNextStep : addAnonymousPoll),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                disabledBackgroundColor: const Color(0x269B3046),
                disabledForegroundColor: const Color(0xFF898989),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
              child: _isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: Loader(color: Colors.white),
                    )
                  : Text(
                      _currentStep == 0
                          ? AppLocalizations.of(context)!.nextdetails
                          : AppLocalizations.of(context)!.addpoll,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator() {
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final lineColor =
        isDarkMode ? const Color(0xFF383840) : const Color(0xFFD9D9D9);
    final txt = AppTextColors.of(context);

    final bool isStep1Active = _currentStep == 0;
    final bool isStep2Active = _currentStep == 1;

    int textOnlyCount = 0;
    int imageOnlyCount = 0;
    int imageWithTextCount = 0;
    for (int i = 0; i < optionControllers.length; i++) {
      final text = optionControllers[i].text.trim();
      final hasImage = i < _images.length && _images[i] != null;
      if (text.isNotEmpty && !hasImage) {
        textOnlyCount++;
      } else if (text.isEmpty && hasImage) {
        imageOnlyCount++;
      } else if (text.isNotEmpty && hasImage) {
        imageWithTextCount++;
      }
    }
    final int totalFilled = textOnlyCount + imageOnlyCount + imageWithTextCount;
    final bool hasValidOptions = totalFilled >= minOptions &&
        !(textOnlyCount > 0 && (imageOnlyCount > 0 || imageWithTextCount > 0)) &&
        !(imageOnlyCount > 0 && imageWithTextCount > 0);

    final bool isStep1Complete =
        questionController.text.trim().isNotEmpty && hasValidOptions;
    final bool isStep2Complete =
        _selectedCategory != null && _selectedCategory!.trim().isNotEmpty;

    return Row(
      children: [
        // Step 1: Poll Content
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_currentStep > 0) {
              setState(() => _currentStep = 0);
              if (_scrollController.hasClients) {
                _scrollController.jumpTo(0.0);
              }
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: isStep1Complete || isStep1Active || _currentStep > 0
                      ? AppColors.primaryColor
                      : txt.title.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isStep1Complete
                      ? const Icon(Icons.check, size: 17, color: Colors.white)
                      : Text(
                          '1',
                          style: TextStyle(
                            color: isStep1Active || _currentStep > 0
                                ? Colors.white
                                : txt.title,
                            fontSize: 13.2,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                ),
              ),
              SizedBox(width: 8.w),
              Text(
                AppLocalizations.of(context)!.pollcontent,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14.2,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryColor,
                ),
              ),
            ],
          ),
        ),

        // Connecting Line
        Expanded(
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: 14.w),
            height: 2,
            decoration: BoxDecoration(
              color: isStep2Active ? AppColors.primaryColor.withOpacity(0.8) : lineColor,
              borderRadius: BorderRadius.circular(1.0),
            ),
          ),
        ),

        // Step 2: Poll Details
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_currentStep == 0) {
              _onNextStep();
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: isStep2Complete || isStep2Active
                      ? AppColors.primaryColor
                      : txt.title.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isStep2Complete
                      ? const Icon(Icons.check, size: 17, color: Colors.white)
                      : Text(
                          '2',
                          style: TextStyle(
                            color: isStep2Active
                                ? Colors.white
                                : txt.title,
                            fontSize: 13.2,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                ),
              ),
              SizedBox(width: 8.w),
              Text(
                AppLocalizations.of(context)!.polldetails,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14.2,
                  fontWeight: isStep2Active ? FontWeight.w600 : FontWeight.w400,
                  color: isStep2Active
                      ? AppColors.primaryColor
                      : txt.title,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionField() {
    final txt = AppTextColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              AppLocalizations.of(context)!.question,
              style: AppTextStyles.bodyText.copyWith(
                color: txt.title,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(
              height: 30,
              child: GenerateQuestionButton(
                isGenerating: _isGeneratingQuestion,
                hasGenerated: _hasGeneratedQuestion,
                isEnabled: _remainingGenerations > 0,
                onTap: (_isGeneratingQuestion || _remainingGenerations <= 0)
                    ? null
                    : generateQuestion,
              ),
            ),
          ],
        ),
        SizedBox(height: 7.h),
        SecondryTextfield(
          controller: questionController,
          focusNode: questionFocusNode,
          hintText: _hintTexts[_currentHintIndex],
          focusedBorderColor: questionController.text.trim().isNotEmpty
              ? Theme.of(context).colorScheme.onPrimary
              : null,
        ),
        if (questionErrorText.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 5.h),
            child: Text(
              questionErrorText,
              style: CustomTextStyles.msgErrorText(context),
            ),
          ),
      ],
    );
  }

  Widget _buildDescriptionField() {
    final txt = AppTextColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.descriptionhashtagsoptional,
                style: AppTextStyles.bodyText.copyWith(
                  color: txt.title,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            SizedBox(
              height: 30,
              child: GenerateDescriptionButton(
                isGenerating: _isGeneratingDescription,
                hasGenerated: _hasGeneratedDescription,
                isEnabled: _remainingGenerations > 0,
                onTap: (_isGeneratingDescription || _remainingGenerations <= 0)
                    ? null
                    : generateDescription,
              ),
            ),
          ],
        ),
        SizedBox(height: 7.h),
        SecondryTextfield(
          controller: descriptionController,
          hintText: AppLocalizations.of(context)!.typedescriptionorhashtags,
          maxLines: 5,
          minLines: 1,
          focusedBorderColor: Theme.of(context).colorScheme.onPrimary,
        ),
      ],
    );
  }

  Widget _buildOptionsSection() {
    final txt = AppTextColors.of(context);
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              AppLocalizations.of(context)!.polloptions,
              style: AppTextStyles.bodyText.copyWith(
                color: txt.title,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(
              height: 30,
              child: GenerateOptionButton(
                isGenerating: _isGeneratingOptions,
                hasGenerated: _hasGeneratedOptions,
                isEnabled: _remainingGenerations > 0,
                onTap: (_isGeneratingOptions || _remainingGenerations <= 0)
                    ? null
                    : generateOptions,
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
        ...List.generate(optionControllers.length, (i) {
          return Padding(
            padding: EdgeInsets.only(bottom: 12.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (_images[i] == null) {
                          _pickImage(i);
                        } else {
                          _onTapEditImage(i);
                        }
                      },
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          SizedBox(
                            width: 45.w,
                            height: 45.w,
                            child: _images[i] != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.file(
                                      _images[i]!,
                                      fit: BoxFit.cover,
                                      width: 45.w,
                                      height: 45.w,
                                    ),
                                  )
                                : CustomPaint(
                                    painter: DottedBorderPainter(
                                      color: isDarkMode
                                          ? Colors.white.withOpacity(0.3)
                                          : const Color(
                                              0XFF9B3046,
                                            ).withOpacity(0.4),
                                      strokeWidth: 1.2,
                                      gap: 4,
                                    ),
                                    child: Center(
                                      child: Assets.images.addImage.image(
                                        height: 18.sp,
                                        width: 18.sp,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onBackground
                                            .withOpacity(0.2),
                                      ),
                                    ),
                                  ),
                          ),
                          if (_images[i] != null)
                            Positioned(
                              top: -4,
                              right: -4,
                              child: GestureDetector(
                                onTap: () => _onTapEditImage(i),
                                child: Container(
                                  width: 17.w,
                                  height: 17.h,
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    shape: BoxShape.circle,
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black26,
                                        blurRadius: 4,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.edit,
                                    color: Colors.white,
                                    size: 11.sp,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: SecondryTextfield(
                        controller: optionControllers[i],
                        hintText: _getOptionText(context, i),
                        focusedBorderColor:
                            optionControllers[i].text.trim().isNotEmpty
                            ? Theme.of(context).colorScheme.onPrimary
                            : null,
                        suffixIcon: IconButton(
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: Color(0xFF8E8E8E),
                          ),
                          onPressed: () {
                            if (optionControllers.length > minOptions) {
                              removeOptionField(i);
                            } else {
                              setState(() {
                                optionControllers[i].clear();
                                removeImage(i);
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                if (optionErrorTexts[i].isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: 5.h, left: 60.w),
                    child: Text(
                      optionErrorTexts[i],
                      style: CustomTextStyles.msgErrorText(context),
                    ),
                  ),
              ],
            ),
          );
        }),
        SizedBox(height: 5.h),
        if (optionControllers.length < maxOptions) ...[
          SizedBox(
            width: double.infinity,
            height: 45,
            child: OutlinedButton.icon(
              onPressed: addOptionField,
              icon: Icon(
                Icons.add,
                size: 17,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
              label: Text(
                AppLocalizations.of(context)!.addoption,
                style: AppTextStyles.bodyText.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: Theme.of(
                    context,
                  ).colorScheme.onPrimary.withOpacity(0.8),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
            ),
          ),
          SizedBox(height: 15.h),
        ],
        if (optionsErrorText.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 5.h, bottom: 10.h),
            child: Text(
              optionsErrorText,
              style: CustomTextStyles.msgErrorText(context),
              textAlign: TextAlign.start,
            ),
          ),
      ],
    );
  }

  Widget _buildVotingModeSection() {
    final txt = AppTextColors.of(context);
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final unselectedBorderColor =
        isDarkMode ? Colors.white54 : const Color(0xFF595959);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.howshouldpeoplevote,
          style: AppTextStyles.bodyText.copyWith(
            color: txt.title,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_isMultiChoice) {
                  setState(() {
                    _isMultiChoice = false;
                  });
                }
              },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildRadioIndicator(
                    isSelected: !_isMultiChoice,
                    primaryColor: primaryColor,
                    unselectedBorderColor: unselectedBorderColor,
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 1),
                    child: Text(
                     AppLocalizations.of(context)!.chooseone,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 14,
                        fontWeight:
                            !_isMultiChoice ? FontWeight.w600 : FontWeight.w400,
                        color: txt.heading,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 32.w),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (!_isMultiChoice) {
                  setState(() {
                    _isMultiChoice = true;
                  });
                }
              },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildRadioIndicator(
                    isSelected: _isMultiChoice,
                    primaryColor: primaryColor,
                    unselectedBorderColor: unselectedBorderColor,
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 1),
                    child: Text(
                    AppLocalizations.of(context)!.rankoptions,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 14,
                        fontWeight:
                            _isMultiChoice ? FontWeight.w600 : FontWeight.w400,
                        color: txt.heading,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRadioIndicator({
    required bool isSelected,
    required Color primaryColor,
    required Color unselectedBorderColor,
  }) {
    final txt = AppTextColors.of(context);
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected ? primaryColor : txt.body,
          width: 1.2,
        ),
      ),
      child: isSelected
          ? Center(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primaryColor,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildCategoryField() {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final midpoint = (_categories.length / 2).ceil();
    final firstLayer = _categories.sublist(0, midpoint);
    final secondLayer = _categories.sublist(midpoint);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 15, 10, 15),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.background,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDarkMode ? const Color(0xFF222222) : const Color(0xFFDDDDDD),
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
                  .map((cat) => _buildCategoryChip(cat, txt, isDarkMode))
                  .toList(),
            ),
            SizedBox(height: 10.h),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: secondLayer
                  .map((cat) => _buildCategoryChip(cat, txt, isDarkMode))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(
    Map<String, dynamic> cat,
    AppTextColors txt,
    bool isDarkMode,
  ) {
    final isSelected = _selectedCategory == cat['name'];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          if (_selectedCategory == cat['name']) {
            _selectedCategory = null;
          } else {
            _selectedCategory = cat['name'] as String;
            if (categoryErrorText.isNotEmpty) {
              categoryErrorText = '';
            }
          }
        });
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

  Widget _buildCategorySection() {
    final txt = AppTextColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.category,
          style: AppTextStyles.bodyText.copyWith(
            color: txt.title,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 10.h),
        _buildCategoryField(),
        if (categoryErrorText.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 5.h),
            child: Text(
              categoryErrorText,
              style: CustomTextStyles.msgErrorText(context),
            ),
          ),
      ],
    );
  }
}
