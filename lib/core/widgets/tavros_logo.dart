import 'package:flutter/material.dart';

/// The gold Tavros mark with the name under it, the same on every screen and theme. The name is
/// white, so it always sits on a dark surface.
class TavrosLogo extends StatelessWidget {
  /// Sizes the logo by its visible width; the artwork has no empty margin.
  const TavrosLogo({super.key, required this.width});

  final double width;

  /// Width over height of the artwork, so its space is held before the image decodes.
  static const _aspectRatio = 960 / 839;

  /// Draws the artwork at its own proportions and names it for screen readers.
  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/tavros-gold.png',
      width: width,
      height: width / _aspectRatio,
      fit: BoxFit.contain,
      semanticLabel: 'Tavros',
    );
  }
}
