import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Standout high-visibility KPI metric cards ("door se dikhne wale")
/// arranged cleanly with generous whitespace (4-up on desktop, 2x2 on mobile).
class KpiHighlightRow extends StatelessWidget {
  const KpiHighlightRow({
    super.key,
    required this.inProgressCount,
    required this.overdueCount,
    required this.blockedCount,
    required this.inReviewCount,
    required this.completedCount,
    required this.totalTasks,
    required this.avgCompletionMinutes,
    required this.onTapInProgress,
    required this.onTapOverdue,
    required this.onTapInReview,
    required this.onTapCompleted,
  });

  final int inProgressCount;
  final int overdueCount;
  final int blockedCount;
  final int inReviewCount;
  final int completedCount;
  final int totalTasks;
  final int avgCompletionMinutes;
  final VoidCallback onTapInProgress;
  final VoidCallback onTapOverdue;
  final VoidCallback onTapInReview;
  final VoidCallback onTapCompleted;

  @override
  Widget build(BuildContext context) {
    final completionPct =
        totalTasks == 0 ? 0 : ((completedCount * 100) / totalTasks).round();

    final cards = [
      _KpiMetricCard(
        label: 'In Progress',
        value: '$inProgressCount',
        meta: 'Active across 5 projects',
        accent: AppColors.amber,
        tint: AppColors.amberTint,
        icon: Icons.bolt_rounded,
        onTap: onTapInProgress,
      ),
      _KpiMetricCard(
        label: 'Overdue / Blocked',
        value: '$overdueCount',
        meta: '$blockedCount blocked tickets',
        accent: AppColors.alertRed,
        tint: AppColors.alertRedTint,
        icon: Icons.priority_high_rounded,
        onTap: onTapOverdue,
      ),
      _KpiMetricCard(
        label: 'In Review',
        value: '$inReviewCount',
        meta: 'Awaiting sign-off',
        accent: AppColors.punchOrange,
        tint: AppColors.punchOrangeTint,
        icon: Icons.rate_review_outlined,
        onTap: onTapInReview,
      ),
      _KpiMetricCard(
        label: 'Completion Rate',
        value: '$completionPct%',
        meta: 'Avg ${formatDurationHm(avgCompletionMinutes)} / ticket',
        accent: AppColors.emerald,
        tint: AppColors.emeraldTint,
        icon: Icons.check_circle_outline_rounded,
        onTap: onTapCompleted,
      ),
      // TODO(attendance): Restore "Present Today" KPI card once Attendance is confirmed.
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 920 ? 4 : 2;
        const gap = 14.0;
        final itemWidth = (w - gap * (cols - 1)) / cols;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map((c) => SizedBox(width: itemWidth, child: c))
              .toList(),
        );
      },
    );
  }
}

// TODO(attendance): Uncomment & wire CheckInHeroCard back into Home/Attendance once confirmed.
/*
class CheckInHeroCard extends StatelessWidget {
  const CheckInHeroCard({
    super.key,
    required this.isCheckedIn,
    required this.elapsed,
    required this.punchInTime,
    required this.onToggleCheckIn,
    this.compact = false,
  });

  final bool isCheckedIn;
  final Duration elapsed;
  final DateTime? punchInTime;
  final VoidCallback onToggleCheckIn;
  final bool compact;

  @override
  Widget build(BuildContext context) { ... }
}
*/

class _KpiMetricCard extends StatelessWidget {
  const _KpiMetricCard({
    required this.label,
    required this.value,
    required this.meta,
    required this.accent,
    required this.tint,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final String meta;
  final Color accent;
  final Color tint;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        hoverColor: tint.withValues(alpha: 0.45),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 4, color: accent),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Icon(icon, size: 17, color: accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      value,
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: accent,
                          height: 1.05,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
