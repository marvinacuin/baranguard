import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_spacing.dart';

String reportCardTimestamp(String status, Map<String, dynamic> data) {
  final (field, label) = switch (status) {
    'Pending' => ('createdAt', 'Submitted on'),
    'In Progress' => ('inProgressAt', 'In Progress since'),
    'Resolved' => ('resolvedAt', 'Resolved on'),
    _ => ('', ''),
  };
  if (field.isEmpty) return 'Status date unavailable';
  final value = data[field];
  final date = value is Timestamp
      ? value.toDate()
      : value is DateTime
      ? value
      : null;
  if (date == null) return 'Status date unavailable';
  final ph = date.toUtc().add(const Duration(hours: 8));
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '$label ${months[ph.month - 1]} ${ph.day}, ${ph.year}';
}

/// Shared presentation only: report data and actions remain owned by each screen.
class ReportCardContent extends StatelessWidget {
  const ReportCardContent({
    required this.category,
    required this.status,
    required this.description,
    required this.location,
    required this.color,
    required this.data,
    super.key,
  });
  final String category;
  final String status;
  final String description;
  final String location;
  final Color color;
  final Map<String, dynamic> data;

  Widget _category(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadii.medium),
        ),
        child: Icon(Icons.report_problem_outlined, color: color, size: 24),
      ),
      const SizedBox(width: AppSpacing.medium),
      Expanded(
        child: Text(category, style: Theme.of(context).textTheme.titleSmall),
      ),
    ],
  );

  Widget _details(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        description,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: AppSpacing.small),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.location_on_outlined,
            color: AppColors.secondaryText,
            size: 18,
          ),
          const SizedBox(width: AppSpacing.small),
          Expanded(
            child: Text(
              location,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.secondaryText),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.small),
      Text(
        reportCardTimestamp(status, data),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppColors.secondaryText),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const badgeStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
      final painter = TextPainter(
        text: TextSpan(
          text: status,
          style: DefaultTextStyle.of(context).style.merge(badgeStyle),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final rightWidth = math.max(
        84.0,
        painter.width + 2 * AppSpacing.medium + 2,
      );
      painter.dispose();
      final stacked =
          constraints.maxWidth <
          rightWidth +
              AppSpacing.medium +
              180 * MediaQuery.textScalerOf(context).scale(1);
      final url = data['imageUrl']?.toString().trim() ?? '';
      final right = SizedBox(
        key: const ValueKey('report-card-status-photo'),
        width: math.min(rightWidth, constraints.maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              key: const ValueKey('report-card-status'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.medium,
                vertical: AppSpacing.small,
              ),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Text(
                status,
                maxLines: stacked ? null : 1,
                overflow: stacked ? null : TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: badgeStyle.copyWith(color: AppColors.statusText(color)),
              ),
            ),
            if (url.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.small),
              ReportCardThumbnail(url: url),
            ],
          ],
        ),
      );
      if (stacked) {
        return Column(
          key: const ValueKey('report-card-stacked'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.topRight, child: right),
            const SizedBox(height: AppSpacing.medium),
            _category(context),
            const SizedBox(height: AppSpacing.medium),
            _details(context),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _category(context),
                const SizedBox(height: AppSpacing.medium),
                _details(context),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.medium),
          right,
        ],
      );
    },
  );
}

class ReportCardThumbnail extends StatelessWidget {
  const ReportCardThumbnail({required this.url, super.key});
  final String url;
  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url);
    final valid =
        uri != null &&
        ['http', 'https'].contains(uri.scheme) &&
        uri.host.isNotEmpty;
    final pixels = (84 * MediaQuery.devicePixelRatioOf(context)).ceil();
    const fallback = ColoredBox(
      color: AppColors.subtleSurface,
      child: Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: AppColors.secondaryText,
        ),
      ),
    );
    return Semantics(
      image: true,
      label: 'Incident photo thumbnail',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 84,
          height: 84,
          child: !valid
              ? fallback
              : Image.network(
                  url,
                  width: 84,
                  height: 84,
                  fit: BoxFit.cover,
                  cacheWidth: pixels,
                  cacheHeight: pixels,
                  loadingBuilder: (_, child, progress) => progress == null
                      ? child
                      : const ColoredBox(
                          color: AppColors.subtleSurface,
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

class ReportCardActions extends StatelessWidget {
  const ReportCardActions({
    required this.details,
    required this.map,
    this.update,
    super.key,
  });
  final Widget details;
  final Widget map;
  final Widget? update;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Keep the Admin Update width calculated by the previous action layout.
      final previousColumns = constraints.maxWidth >= 520
          ? 3
          : constraints.maxWidth < 280
          ? 1
          : 2;
      final updateWidth =
          (constraints.maxWidth - AppSpacing.small * (previousColumns - 1)) /
          previousColumns;
      final actionWidth = (constraints.maxWidth - AppSpacing.small) / 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(width: actionWidth, child: details),
              const SizedBox(width: AppSpacing.small),
              Expanded(child: map),
            ],
          ),
          if (update != null) ...[
            const SizedBox(height: AppSpacing.small),
            Center(
              child: SizedBox(
                key: const ValueKey('report-card-update'),
                width: updateWidth,
                child: update,
              ),
            ),
          ],
        ],
      );
    },
  );
}
