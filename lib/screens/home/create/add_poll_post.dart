// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../api/api_service.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/themes/app_text_colors.dart';
import '../../../core/themes/app_text_styles.dart';
import '../../../data/token/shared_preferences.dart';
import '../../../languages/l10n/generated/app_localizations.dart';
import '../../../widgets/appbar/common_appbar.dart';
import '../../../widgets/banner/ai_generation_limit_banner.dart';
import '../../../widgets/button/generate_option_button.dart';
import '../../../widgets/button/generate_question_button.dart';
import '../../../widgets/custom_text_styles.dart';
import '../../../widgets/show_toast.dart';
import '../../../widgets/text_field/secondry_textfield.dart';
import 'poll/widgets/poll_keyboard_dismiss_wrapper.dart';

class AddPollPostResult {
  final String question;
  final List<String> pollOptions;
  final String votingType;

  const AddPollPostResult({
    required this.question,
    required this.pollOptions,
    required this.votingType,
  });
}

class AddPollPost extends StatefulWidget {
  final String? initialQuestion;
  final List<String>? initialOptions;
  final String? initialVotingType;

  const AddPollPost({
    super.key,
    this.initialQuestion,
    this.initialOptions,
    this.initialVotingType,
  });

  @override
  State<AddPollPost> createState() => _AddPollPostState();
}

class _AddPollPostState extends State<AddPollPost> {
  static const int minOptions = 2;
  static const int maxOptions = 4;

  final TextEditingController questionController = TextEditingController();
  final FocusNode questionFocusNode = FocusNode();
  final List<TextEditingController> optionControllers = [];

  bool _isMultiChoice = false;
  bool _isGeneratingQuestion = false;
  bool _hasGeneratedQuestion = false;
  bool _isGeneratingOptions = false;
  bool _hasGeneratedOptions = false;
  String questionErrorText = '';
  String optionsErrorText = '';

  int _remainingGenerations = 8;
  int _dailyLimit = 8;

  int _currentHintIndex = 0;
  Timer? _hintTimer;
  List<String> get _hintTexts => [
    AppLocalizations.of(context)!.pleaseenteraquestion,
    AppLocalizations.of(context)!.pleaseenteratopic,
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedAiLimit();
    if (widget.initialQuestion != null &&
        widget.initialQuestion!.trim().isNotEmpty) {
      questionController.text = widget.initialQuestion!.trim();
    }
    if (widget.initialVotingType != null &&
        widget.initialVotingType!.trim().isNotEmpty) {
      final vt = widget.initialVotingType!.trim().toLowerCase();
      _isMultiChoice = vt.contains('rank') || vt.contains('multi');
    }
    _initializeOptionFields();
    questionController.addListener(_onQuestionChanged);
    _startHintAnimation();
  }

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
    } else if (mounted && _remainingGenerations > 0) {
      setState(() {
        _remainingGenerations -= 1;
      });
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
      final response = await ApiService().generateQuestion(input: query);
      debugPrint('generateQuestion response: $response');
      if (!mounted) return;
      _updateAiLimitFromResponse(response);

      final questionText = response['question']?.toString();
      if (questionText != null && questionText.trim().isNotEmpty) {
        setState(() {
          questionController.text = questionText;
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
      if (mounted) {
        showToast(message: e.toString().replaceAll('Exception: ', ''));
      }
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
        questionErrorText = AppLocalizations.of(context)!.pleaseenteraquestion;
      });
      return;
    }

    setState(() {
      _isGeneratingOptions = true;
    });

    try {
      final response = await ApiService().generateOptions(input: question);
      debugPrint('generateOptions response: $response');
      if (!mounted) return;
      _updateAiLimitFromResponse(response);

      final List<dynamic>? optionsList = response['options'];
      if (optionsList != null && optionsList.isNotEmpty) {
        setState(() {
          final count = optionsList.length.clamp(minOptions, maxOptions);

          while (optionControllers.length < count) {
            final controller = TextEditingController();
            controller.addListener(_onOptionChanged);
            optionControllers.add(controller);
          }

          while (optionControllers.length > count) {
            final controller = optionControllers.removeLast();
            controller.removeListener(_onOptionChanged);
            controller.dispose();
          }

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
      if (mounted) {
        showToast(message: e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingOptions = false;
        });
      }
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

  void _initializeOptionFields() {
    final options =
        widget.initialOptions?.where((o) => o.trim().isNotEmpty).toList() ?? [];
    final count = options.isNotEmpty
        ? options.length.clamp(minOptions, maxOptions)
        : minOptions;
    for (int i = 0; i < count; i++) {
      final text = i < options.length ? options[i].trim() : '';
      final controller = TextEditingController(text: text);
      controller.addListener(_onOptionChanged);
      optionControllers.add(controller);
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
    if (optionsErrorText.isNotEmpty) {
      if (_getValidOptions().length >= minOptions) {
        optionsErrorText = '';
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  List<String> _getValidOptions() {
    return optionControllers
        .where((controller) => controller.text.trim().isNotEmpty)
        .map((controller) => controller.text.trim())
        .toList();
  }

  bool _validateInputs() {
    bool isValid = true;

    if (questionController.text.trim().isEmpty) {
      setState(() {
        questionErrorText = AppLocalizations.of(context)!.pleaseenteraquestion;
      });
      isValid = false;
    }

    if (_getValidOptions().length < minOptions) {
      setState(() {
        optionsErrorText = AppLocalizations.of(
          context,
        )!.pleaseenteratleasttwooptions;
      });
      isValid = false;
    }

    return isValid;
  }

  void addOptionField() {
    if (optionControllers.length < maxOptions) {
      setState(() {
        final newController = TextEditingController();
        newController.addListener(_onOptionChanged);
        optionControllers.add(newController);
      });
    }
  }

  void removeOptionField(int index) {
    if (optionControllers.length > minOptions) {
      setState(() {
        optionControllers[index].removeListener(_onOptionChanged);
        optionControllers[index].dispose();
        optionControllers.removeAt(index);
      });
    }
  }

  void _onAddPoll() {
    setState(() {
      questionErrorText = '';
      optionsErrorText = '';
    });

    if (!_validateInputs()) {
      return;
    }

    Navigator.of(context).pop(
      AddPollPostResult(
        question: questionController.text.trim(),
        pollOptions: _getValidOptions(),
        votingType: _isMultiChoice ? 'ranking' : 'single_choice',
      ),
    );
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    questionController.removeListener(_onQuestionChanged);
    questionController.dispose();
    questionFocusNode.dispose();
    for (final controller in optionControllers) {
      controller.removeListener(_onOptionChanged);
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: CommonAppBar(
        title: 'Add Poll',
        showBackButton: true,
        actions: [
          AiGenerationLimitBanner(
            remainingGenerations: _remainingGenerations,
          ),
        ],
      ),
      body: PollKeyboardDismissWrapper(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 12.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 12.h),
              _buildQuestionField(),
              SizedBox(height: 20.h),
              _buildPollOptionsSection(),
              SizedBox(height: 10.h),
              _buildVotingModeSection(),
              SizedBox(height: 20.h),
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
            onPressed: _onAddPoll,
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
            child: Text(
              AppLocalizations.of(context)!.addpoll,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionField() {
    final bool isQuestionEntered = questionController.text.trim().isNotEmpty;
    final primaryColor = Theme.of(context).colorScheme.onPrimary;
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
          focusedBorderColor: isQuestionEntered ? primaryColor : null,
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

  Widget _buildPollOptionsSection() {
    final txt = AppTextColors.of(context);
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
        ...List.generate(optionControllers.length, (index) {
          return _buildOptionField(index);
        }),
        if (optionControllers.length < maxOptions) ...[
          SizedBox(
            width: double.infinity,
            height: 45,
            child: OutlinedButton.icon(
              onPressed: addOptionField,
              icon: Icon(
                Icons.add,
                size: 18,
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
            padding: EdgeInsets.only(top: 10.h, bottom: 10.h),
            child: Text(
              optionsErrorText,
              style: CustomTextStyles.msgErrorText(context),
            ),
          ),
      ],
    );
  }

  Widget _buildOptionField(int index) {
    final canRemove = optionControllers.length > minOptions;
    final isOptionEntered = optionControllers[index].text.trim().isNotEmpty;
    final primaryColor = Theme.of(context).colorScheme.onPrimary;

    return Padding(
      padding: EdgeInsets.only(bottom: 15.h),
      child: Row(
        children: [
          Expanded(
            child: SecondryTextfield(
              controller: optionControllers[index],
              hintText: '${AppLocalizations.of(context)!.option} ${index + 1}',
              focusedBorderColor: isOptionEntered ? primaryColor : null,
            ),
          ),
          if (canRemove) ...[
            SizedBox(width: 8.w),
            GestureDetector(
              onTap: () => removeOptionField(index),
              child: const Icon(
                Icons.close,
                size: 18,
                color: Color(0xFF8E8E8E),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVotingModeSection() {
    final txt = AppTextColors.of(context);
    final primaryColor = Theme.of(context).colorScheme.primary;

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
            _buildVotingModeOption(
              label: AppLocalizations.of(context)!.chooseone,
              isSelected: !_isMultiChoice,
              primaryColor: primaryColor,
              txt: txt,
              onTap: () {
                if (_isMultiChoice) {
                  setState(() {
                    _isMultiChoice = false;
                  });
                }
              },
            ),
            SizedBox(width: 32.w),
            _buildVotingModeOption(
              label: AppLocalizations.of(context)!.rankoptions,
              isSelected: _isMultiChoice,
              primaryColor: primaryColor,
              txt: txt,
              onTap: () {
                if (!_isMultiChoice) {
                  setState(() {
                    _isMultiChoice = true;
                  });
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildVotingModeOption({
    required String label,
    required bool isSelected,
    required Color primaryColor,
    required AppTextColors txt,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildRadioIndicator(
            isSelected: isSelected,
            primaryColor: primaryColor,
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Text(
              label,
              style: AppTextStyles.bodyText.copyWith(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: txt.heading,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadioIndicator({
    required bool isSelected,
    required Color primaryColor,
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
}
