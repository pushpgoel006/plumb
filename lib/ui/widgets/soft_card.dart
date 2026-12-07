import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// A white rounded card floating on a soft shadow. The basic building block
/// of the dashboard and the home list.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.l + 2),
    this.color = Palette.surface,
    this.radius = Radii.card,
    this.shadow = Shadows.card,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final double radius;
  final List<BoxShadow> shadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: shape, boxShadow: shadow),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
