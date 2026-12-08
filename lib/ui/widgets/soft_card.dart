import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// A white rounded card floating on a soft shadow. The basic building block
/// of the dashboard and the home list.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.l + 2),
    this.color,
    this.radius = Radii.card,
    this.shadow,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Defaults to [Palette.surface].
  final Color? color;
  final double radius;

  /// Defaults to [Shadows.card].
  final List<BoxShadow>? shadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? Palette.surface,
        borderRadius: shape,
        boxShadow: shadow ?? Shadows.card,
      ),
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
