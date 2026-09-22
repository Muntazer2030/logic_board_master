import 'package:flutter/material.dart';

/// Simple text wrapper kept for compatibility with the existing screens.
///
/// It no longer uses AutoSizeText: shrinking text to fit made labels drop to a
/// couple of pixels on small screens. Text now wraps or ellipsises at a size
/// that stays readable, and respects the user's system text scale.
class TextWidget extends StatelessWidget {
  const TextWidget({
    super.key,
    required this.text,
    required this.textSize,
    this.color,
    this.isTextCenterd = false,
    this.isTitle = false,
    this.maxLines = 10,
    this.overflow = TextOverflow.ellipsis,
  });

  final String text;
  final Color? color;
  final double textSize;
  final bool isTextCenterd;
  final bool isTitle;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: isTextCenterd ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        color: color ?? Theme.of(context).colorScheme.onSurface,
        fontSize: textSize,
        height: 1.3,
        fontWeight: isTitle ? FontWeight.w700 : FontWeight.w400,
      ),
    );
  }
}
