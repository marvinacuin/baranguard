import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final shortestSide = constraints.biggest.shortestSide;
            final compact = constraints.maxHeight < 480;
            final logoSize = (shortestSide * (compact ? 0.24 : 0.3)).clamp(
              80.0,
              140.0,
            ).toDouble();

            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: logoSize,
                      child: Image.asset(
                        'assets/images/baranguard_logo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    SizedBox(height: compact ? 12 : 20),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'BARANGUARD',
                        maxLines: 1,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                            ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Community Reporting System',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.secondaryText,
                      ),
                    ),
                    SizedBox(height: compact ? 18 : 28),
                    const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                        strokeWidth: 2.4,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
