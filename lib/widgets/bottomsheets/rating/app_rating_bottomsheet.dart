// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:polzet_app/core/themes/app_text_styles.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_radius.dart';
import '../../../core/themes/app_text_colors.dart';
import '../../../gen/assets.gen.dart';

class AppRatingBottomsheet extends StatelessWidget {
  const AppRatingBottomsheet({super.key});

  // Set your numeric Apple App Store ID from App Store Connect (e.g. '1234567890').
  static const String _iosAppStoreId = '';
  static const String _androidPackageFallback = 'com.polzet_app';

  Future<void> _launchWithFallback(Uri primary, Uri fallback) async {
    try {
      final launched = await launchUrl(
        primary,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    } catch (_) {}

    await launchUrl(fallback, mode: LaunchMode.externalApplication);
  }

  Future<void> _openStoreRating(BuildContext context) async {
    try {
      if (Platform.isIOS) {
        if (_iosAppStoreId.isEmpty) {
          debugPrint(
            'AppRatingBottomsheet: Set _iosAppStoreId to open the App Store rating screen.',
          );
          await launchUrl(
            Uri.parse('https://apps.apple.com'),
            mode: LaunchMode.externalApplication,
          );
        } else {
          await _launchWithFallback(
            Uri.parse(
              'itms-apps://apps.apple.com/app/id$_iosAppStoreId?action=write-review',
            ),
            Uri.parse(
              'https://apps.apple.com/app/id$_iosAppStoreId?action=write-review',
            ),
          );
        }
      } else {
        final packageInfo = await PackageInfo.fromPlatform();
        final packageName = packageInfo.packageName.isNotEmpty
            ? packageInfo.packageName
            : _androidPackageFallback;

        await _launchWithFallback(
          Uri.parse('market://details?id=$packageName'),
          Uri.parse(
            'https://play.google.com/store/apps/details?id=$packageName',
          ),
        );
      }
    } catch (e) {
      debugPrint('AppRatingBottomsheet: Failed to open store rating: $e');
    }

    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTextColors.of(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: MediaQuery.of(context).size.height * 0.45,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(AppRadius.modal),
          topRight: Radius.circular(AppRadius.modal),
        ),
      ),
      child: Column(
        children: [
          Image.asset(Assets.images.icAppRating.path, height: 140, width: 150),
          Text(
            'Rate Our App',
            style: AppTextStyles.cardTitle.copyWith(
              color: Theme.of(context).colorScheme.onBackground,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          Text(
            'Enjoying our app? Tap below to rate us on the store and share your feedback.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyText.copyWith(
              color: txt.body,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () => _openStoreRating(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9B3046),
                foregroundColor: Colors.white,
                elevation: 3,
                shadowColor: const Color(0xFF9B3046).withOpacity(0.25),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FaIcon(
                    Platform.isIOS
                        ? FontAwesomeIcons.appStoreIos
                        : FontAwesomeIcons.googlePlay,
                    size: 20,
                  ),
                  const SizedBox(width: 20),
                  Text(
                    Platform.isIOS ? 'Rate on App Store' : 'Rate on Play Store',
                    style: AppTextStyles.bodyText.copyWith(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: isDarkMode
                    ? const Color(0xFF4A4848)
                    : const Color(0xFFE8E9ED),
                foregroundColor: isDarkMode
                    ? const Color(0xFFE5E7EB)
                    : const Color(0xFF17233F),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                'Maybe Later',
                style: AppTextStyles.bodyText.copyWith(
                  color: Theme.of(context).colorScheme.onBackground,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
