import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Front / Back pill over the 3D body model.
class FrontBackSwitch extends StatelessWidget {
  const FrontBackSwitch({super.key, required this.back, required this.onChanged});
  final bool back;
  final void Function({required bool back}) onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(String label, bool isBack) {
      final on = back == isBack;
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          onTap: () => onChanged(back: isBack),
          child: AnimatedContainer(
            duration: Motion.quick,
            padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 6),
            decoration: BoxDecoration(
              color: on ? Palette.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.control),
            ),
            child: Text(
              label,
              style: AppType.small.copyWith(
                color: on ? Palette.slate : const Color(0xFFD9D2C8),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [option('Front', false), option('Back', true)],
      ),
    );
  }
}
