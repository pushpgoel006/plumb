import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../screens/settings_screen.dart';

/// The round gear in page headers. Opens Settings; [onClosed] runs after, so
/// the page can reload (a restore may have replaced everything).
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, this.onClosed});
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () async {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
        onClosed?.call();
      },
      tooltip: 'Settings',
      icon: const Icon(Icons.settings_outlined),
      style: IconButton.styleFrom(backgroundColor: Palette.surface),
    );
  }
}
