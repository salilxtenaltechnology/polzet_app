
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

class PrimaryBackButton extends StatelessWidget {
  final VoidCallback? onTap;
  final Color? color;

  const PrimaryBackButton({super.key, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap ?? () {
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      },
      child: Icon(
        Icons.arrow_back_ios,
        color: color ?? Theme.of(context).colorScheme.onBackground,
        size: 24,
      ),
    );
  }
}
