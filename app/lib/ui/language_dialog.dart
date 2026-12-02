import 'package:flutter/material.dart';

import '../l10n/nene_language.dart';

Future<void> chooseNeneLanguage(
  BuildContext context,
  ValueChanged<NeneLanguage> onChanged,
) async {
  final current = NeneLanguage.of(context);
  final choice = await showDialog<NeneLanguage>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(context.tr('App language')),
      children: [
        for (final language in NeneLanguage.values)
          ListTile(
            title: Text(language.label),
            selected: language == current,
            trailing: language == current
                ? const Icon(Icons.check_rounded)
                : null,
            onTap: () => Navigator.of(context).pop(language),
          ),
      ],
    ),
  );
  if (context.mounted && choice != null) onChanged(choice);
}
