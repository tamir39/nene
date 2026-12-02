import 'package:flutter/material.dart';

import '../l10n/nene_language.dart';

Future<void> confirmSignOut(
  BuildContext context,
  Future<void> Function() signOut,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(context.tr('Sign out of Nene?')),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.tr('Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(context.tr('Sign out')),
        ),
      ],
    ),
  );
  if (confirmed == true && context.mounted) await signOut();
}
