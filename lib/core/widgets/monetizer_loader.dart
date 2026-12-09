import 'package:flutter/material.dart';

class MonetizerLoader extends StatelessWidget {
  const MonetizerLoader({super.key});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Image.asset(
      still ? 'assets/images/loader-still.png' : 'assets/images/loader.webp',
      width: 36,
      height: 36,
      fit: BoxFit.contain,
      semanticLabel: 'جارٍ التحميل',
    );
  }
}
