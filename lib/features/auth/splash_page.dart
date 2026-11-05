import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'brand_mark.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.moldura,
      body: Center(child: BrandMark()),
    );
  }
}
