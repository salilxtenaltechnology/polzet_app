import 'package:flutter/material.dart';
import '../core/themes/app_text_colors.dart';
import '../core/themes/app_text_styles.dart';

class ExpandableDescriptionWithHashtags extends StatefulWidget {
  final String description;
  final AppTextColors? txt;
  final Color? textColor;
  final Color? hashtagColor;
  final Color? readMoreColor;
  final double fontSize;
  final double hashtagFontSize;
  final double? lineHeight;
  final List<Shadow>? shadows;
  final double? maxExpandedHeight;

  const ExpandableDescriptionWithHashtags({
    super.key,
    required this.description,
    this.txt,
    this.textColor,
    this.hashtagColor,
    this.readMoreColor,
    this.fontSize = 14.0,
    this.hashtagFontSize = 15.0,
    this.lineHeight,
    this.shadows,
    this.maxExpandedHeight,
  });

  @override
  State<ExpandableDescriptionWithHashtags> createState() =>
      _ExpandableDescriptionWithHashtagsState();
}

class _ExpandableDescriptionWithHashtagsState
    extends State<ExpandableDescriptionWithHashtags> {
  bool _isExpanded = false;

  @override
  void didUpdateWidget(covariant ExpandableDescriptionWithHashtags oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.description != widget.description) {
      _isExpanded = false;
    }
  }

  InlineSpan _buildTextSpan(BuildContext context) {
    final Color baseTextColor =
        widget.textColor ??
        widget.txt?.body ??
        Theme.of(context).colorScheme.onSurface;
    final Color resolvedHashtagColor =
        widget.hashtagColor ?? Theme.of(context).colorScheme.onPrimary;

    if (!widget.description.contains('#')) {
      return TextSpan(
        text: widget.description,
        style: AppTextStyles.bodyText.copyWith(
          color: baseTextColor,
          fontSize: widget.textColor != null ? widget.fontSize : 14.2,
          fontWeight: FontWeight.w400,
          height: widget.lineHeight,
          shadows: widget.shadows,
        ),
      );
    }

    final RegExp exp = RegExp(r'(#[a-zA-Z0-9_]+)');
    final List<TextSpan> spans = [];

    widget.description.splitMapJoin(
      exp,
      onMatch: (Match match) {
        spans.add(
          TextSpan(
            text: match.group(0),
            style: AppTextStyles.bodyText.copyWith(
              color: resolvedHashtagColor,
              fontSize: widget.hashtagFontSize,
              fontWeight: FontWeight.w500,
              height: widget.lineHeight,
              shadows: widget.shadows,
            ),
          ),
        );
        return '';
      },
      onNonMatch: (String text) {
        if (text.isNotEmpty) {
          spans.add(
            TextSpan(
              text: text,
              style: AppTextStyles.bodyText.copyWith(
                color: baseTextColor,
                fontSize: widget.fontSize,
                fontWeight: FontWeight.w400,
                height: widget.lineHeight,
                shadows: widget.shadows,
              ),
            ),
          );
        }
        return '';
      },
    );

    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final textSpan = _buildTextSpan(context);
    final Color resolvedReadMoreColor =
        widget.readMoreColor ?? Theme.of(context).colorScheme.onPrimary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final textPainter = TextPainter(
          text: textSpan,
          maxLines: 2,
          textDirection: Directionality.of(context),
        );
        textPainter.layout(maxWidth: constraints.maxWidth);

        final bool exceedsMaxLines = textPainter.didExceedMaxLines;

        if (!exceedsMaxLines) {
          return RichText(text: textSpan);
        }

        final Widget descriptionText = RichText(
          text: textSpan,
          maxLines: _isExpanded ? null : 2,
          overflow: _isExpanded ? TextOverflow.clip : TextOverflow.ellipsis,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              child: (_isExpanded && widget.maxExpandedHeight != null)
                  ? ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: widget.maxExpandedHeight!,
                      ),
                      child: SingleChildScrollView(child: descriptionText),
                    )
                  : descriptionText,
            ),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  _isExpanded ? 'Read less' : 'Read more',
                  style: AppTextStyles.bodyText.copyWith(
                    color: resolvedReadMoreColor,
                    fontSize: 12.7,
                    fontWeight: FontWeight.w600,
                    shadows: widget.shadows,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
