// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../../api/api_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/themes/app_text_styles.dart';
import 'toggle_chase_button.dart';

/// Compact Chase / Chasing / Chase Back toggle button styled for fullscreen video overlays.
class FullscreenToggleChaseButton extends StatelessWidget {
  final String username;
  final dynamic userId;
  final String followStatus;
  final ApiService apiService;
  final bool isPrivate;
  final ValueChanged<String>? onToggle;

  const FullscreenToggleChaseButton({
    super.key,
    required this.username,
    required this.userId,
    required this.followStatus,
    required this.apiService,
    this.isPrivate = false,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return ToggleChaseButton(
      username: username,
      userId: userId,
      followStatus: followStatus,
      apiService: apiService,
      isPrivate: isPrivate,
      onToggle: onToggle,
      buttonBuilder: (context, label, isFollowing, onTap) {
        return GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
            decoration: BoxDecoration(
              color: isFollowing
                  ? Colors.black.withOpacity(0.35)
                  : AppColors.primaryColor,
              borderRadius: BorderRadius.circular(8),
              border: isFollowing
                  ? Border.all(color: Colors.white.withOpacity(0.55), width: 1)
                  : null,
            ),
            child: Text(
              label,
              style: AppTextStyles.subText.copyWith(
                fontSize: 11.5,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        );
      },
    );
  }
}
