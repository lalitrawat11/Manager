import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Zoho People inspired clean Attendance Log table with airy spacing and crisp status pills.
class AttendancePanel extends StatelessWidget {
  const AttendancePanel({
    super.key,
    required this.logs,
  });

  final List<AttendanceLog> logs;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final showAudit = constraints.maxWidth >= 760;
              final showTimes = constraints.maxWidth >= 500;
              return Container(
                color: AppColors.surfaceSubtle,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 80,
                      child: Text('DATE', style: _headerStyle),
                    ),
                    const Expanded(
                      child: Text('EMPLOYEE', style: _headerStyle),
                    ),
                    if (showTimes) ...[
                      const SizedBox(
                        width: 82,
                        child: Text('CHECK IN', style: _headerStyle),
                      ),
                      const SizedBox(
                        width: 86,
                        child: Text('CHECK OUT', style: _headerStyle),
                      ),
                    ],
                    const SizedBox(
                      width: 92,
                      child: Text('HOURS', style: _headerStyle),
                    ),
                    const SizedBox(
                      width: 116,
                      child: Text('STATUS', style: _headerStyle),
                    ),
                    if (showAudit) ...[
                      const SizedBox(
                        width: 76,
                        child: Text('SOURCE', style: _headerStyle),
                      ),
                      const SizedBox(
                        width: 108,
                        child: Text('IP AUDIT', style: _headerStyle),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const Divider(),
          Expanded(
            child: SelectionArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showAudit = constraints.maxWidth >= 760;
                  final showTimes = constraints.maxWidth >= 500;
                  return ListView.separated(
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 13),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 80,
                              child: Text(
                                formatShortDate(log.attendanceDate),
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      log.employeeName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    if (log.note != null)
                                      Text(
                                        log.note!,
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
                            ),
                            if (showTimes) ...[
                              SizedBox(
                                width: 82,
                                child: Text(
                                  formatTimeHm(log.punchInAt),
                                  style: AppTypography.tabular(
                                    const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.emerald,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 86,
                                child: Text(
                                  formatTimeHm(log.punchOutAt),
                                  style: AppTypography.tabular(
                                    TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: log.punchOutAt == null
                                          ? AppColors.punchOrange
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            SizedBox(
                              width: 92,
                              child: Text(
                                formatDurationHms(log.workedDuration),
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 116,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: log.status.bgColor,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    log.status.label.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                      color: log.status.fgColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (showAudit) ...[
                              SizedBox(
                                width: 76,
                                child: Text(
                                  log.source.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 108,
                                child: Text(
                                  log.ipAddress,
                                  style: AppTypography.tabular(
                                    const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const TextStyle _headerStyle = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    color: AppColors.textMuted,
    letterSpacing: 0.4,
  );
}
