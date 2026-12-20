import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';

Future<bool> confirmRemoveTracking(
  BuildContext context,
  AppLocalizations l10n,
) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.translate('remove_tracking_title')),
          content: Text(l10n.translate('remove_tracking_description')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.translate('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.translate('unfollow_show')),
            ),
          ],
        ),
      ) ??
      false;
}
