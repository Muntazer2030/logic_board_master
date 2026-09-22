import 'package:flutter/material.dart';

import '../../const/colors.dart';
import '../../services/csv_export.dart';
import 'common.dart';

/// Tells the instructor where an exported file landed, with a copyable path.
Future<void> showExportResult(BuildContext context, String path) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.check_circle, color: primaryColor),
          SizedBox(width: Insets.sm),
          Text('File saved', style: TextStyle(color: whiteColor, fontSize: 18)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Open it in Excel, or copy it off the device over USB.',
            style: TextStyle(color: whiteColor2, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: Insets.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Insets.sm + 4),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: Corners.smRadius,
              border: Border.all(color: greyColor),
            ),
            child: SelectableText(
              path,
              style: const TextStyle(color: whiteColor, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await CsvExport.copyPath(path);
            if (dialogContext.mounted) showSnack(dialogContext, 'Path copied');
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy path'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
