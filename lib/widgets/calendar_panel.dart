import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';

enum _CalFilter {
  all('All'),
  tasks('Tasks'),
  projects('Projects'),
  sites('Sites'),
  visits('Visits');

  const _CalFilter(this.label);
  final String label;
}

enum _CalEventType {
  taskDue('TASK DUE'),
  taskStart('TASK START'),
  projectStart('PROJECT START'),
  projectDue('PROJECT DUE'),
  siteScheduled('SITE'),
  siteVisit('VISIT');

  const _CalEventType(this.badge);
  final String badge;
  Color get fg => switch (this) {
        _CalEventType.taskDue => AppColors.alertRed,
        _CalEventType.taskStart => AppColors.primary,
        _CalEventType.projectStart => AppColors.cyanBlue,
        _CalEventType.projectDue => AppColors.punchOrange,
        _CalEventType.siteScheduled => AppColors.emerald,
        _CalEventType.siteVisit => AppColors.amber,
      };
  Color get bg => switch (this) {
        _CalEventType.taskDue => AppColors.alertRedTint,
        _CalEventType.taskStart => AppColors.primarySoft,
        _CalEventType.projectStart => AppColors.cyanBlueTint,
        _CalEventType.projectDue => AppColors.punchOrangeTint,
        _CalEventType.siteScheduled => AppColors.emeraldTint,
        _CalEventType.siteVisit => AppColors.amberTint,
      };
}

class _CalEvent {
  const _CalEvent({
    required this.date,
    required this.type,
    required this.title,
    required this.subtitle,
    this.code,
    this.task,
    this.project,
    this.site,
  });

  final DateTime date;
  final _CalEventType type;
  final String title;
  final String subtitle;
  final String? code;
  final WorkTask? task;
  final ProjectItem? project;
  final ProjectSite? site;
}

/// Interactive Workspace Calendar showing every deadline, start date,
/// scheduled site date, and site visit across Projects, Sites, and Tasks.
class CalendarPanel extends StatefulWidget {
  const CalendarPanel({
    super.key,
    required this.projects,
    required this.sites,
    required this.tasks,
    required this.isDesktop,
    required this.onOpenProject,
    required this.onOpenSite,
    required this.onOpenTask,
  });

  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final bool isDesktop;
  final ValueChanged<ProjectItem> onOpenProject;
  final ValueChanged<ProjectSite> onOpenSite;
  final ValueChanged<WorkTask> onOpenTask;

  @override
  State<CalendarPanel> createState() => _CalendarPanelState();
}

class _CalendarPanelState extends State<CalendarPanel> {
  late DateTime _focusedMonth;
  late DateTime _selectedDay;
  _CalFilter _filter = _CalFilter.all;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Map<DateTime, List<_CalEvent>> _buildEventsByDay() {
    final map = <DateTime, List<_CalEvent>>{};

    void add(_CalEvent e) {
      final key = _dateOnly(e.date);
      map.putIfAbsent(key, () => []).add(e);
    }

    if (_filter == _CalFilter.all || _filter == _CalFilter.tasks) {
      for (final t in widget.tasks) {
        add(_CalEvent(
          date: t.dueDate,
          type: _CalEventType.taskDue,
          code: t.code,
          title: t.title,
          subtitle: '${t.projectCode} · ${t.assignee} · ${t.status.label}',
          task: t,
        ));
        if (t.startDate != null && !_sameDay(t.startDate!, t.dueDate)) {
          add(_CalEvent(
            date: t.startDate!,
            type: _CalEventType.taskStart,
            code: t.code,
            title: t.title,
            subtitle: 'Starts · ${t.projectCode} · ${t.assignee}',
            task: t,
          ));
        }
      }
    }

    if (_filter == _CalFilter.all || _filter == _CalFilter.projects) {
      for (final p in widget.projects) {
        add(_CalEvent(
          date: p.createdAt,
          type: _CalEventType.projectStart,
          code: p.code,
          title: p.name,
          subtitle: 'Project started · ${p.status.label}',
          project: p,
        ));
        if (p.dueDate != null) {
          add(_CalEvent(
            date: p.dueDate!,
            type: _CalEventType.projectDue,
            code: p.code,
            title: p.name,
            subtitle: 'Project target end · ${p.status.label}',
            project: p,
          ));
        }
      }
    }

    if (_filter == _CalFilter.all || _filter == _CalFilter.sites) {
      for (final s in widget.sites) {
        add(_CalEvent(
          date: s.scheduledAt,
          type: _CalEventType.siteScheduled,
          code: s.projectCode,
          title: s.name,
          subtitle:
              'Scheduled ${formatTimeHm(s.scheduledAt)}${s.clientName != null ? ' · ${s.clientName}' : ''}',
          site: s,
        ));
      }
    }

    if (_filter == _CalFilter.all || _filter == _CalFilter.visits) {
      for (final s in widget.sites) {
        for (final v in s.visits) {
          add(_CalEvent(
            date: v.visitedAt,
            type: _CalEventType.siteVisit,
            code: s.projectCode,
            title: '${s.name} — ${v.purpose}',
            subtitle: 'Visit at ${formatTimeHm(v.visitedAt)}',
            site: s,
          ));
        }
      }
    }

    return map;
  }

  String _monthTitle(DateTime m) {
    const names = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${names[m.month - 1]} ${m.year}';
  }

  void _openEvent(_CalEvent e) {
    if (e.task != null) {
      widget.onOpenTask(e.task!);
    } else if (e.site != null) {
      widget.onOpenSite(e.site!);
    } else if (e.project != null) {
      widget.onOpenProject(e.project!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eventsByDay = _buildEventsByDay();
    final selectedEvents = eventsByDay[_dateOnly(_selectedDay)] ?? const [];
    final today = _dateOnly(DateTime.now());

    // Build 42-day grid starting from Monday of the first week
    final firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final leadingDays = firstOfMonth.weekday - 1; // Mon=1 -> 0
    final gridStart = firstOfMonth.subtract(Duration(days: leadingDays));
    final days = List.generate(42, (i) => gridStart.add(Duration(days: i)));

    return SingleChildScrollView(
      padding: EdgeInsets.all(widget.isDesktop ? 24 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1260),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Calendar Toolbar: Month navigation + Type filter
              if (widget.isDesktop)
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            final now = DateTime.now();
                            setState(() {
                              _focusedMonth = DateTime(now.year, now.month, 1);
                              _selectedDay =
                                  DateTime(now.year, now.month, now.day);
                            });
                          },
                          child: const Text('Today'),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Previous month',
                          onPressed: () => setState(() {
                            _focusedMonth = DateTime(
                                _focusedMonth.year, _focusedMonth.month - 1, 1);
                          }),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        IconButton(
                          tooltip: 'Next month',
                          onPressed: () => setState(() {
                            _focusedMonth = DateTime(
                                _focusedMonth.year, _focusedMonth.month + 1, 1);
                          }),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _monthTitle(_focusedMonth),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _CalFilter.values.map((f) {
                        final selected = _filter == f;
                        return InkWell(
                          onTap: () => setState(() => _filter = f),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.textPrimary
                                      .withValues(alpha: 0.12)
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: selected
                                    ? AppColors.textSecondary
                                        .withValues(alpha: 0.45)
                                    : AppColors.border,
                              ),
                            ),
                            child: Text(
                              f.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: selected
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    SizedBox(
                      height: 34,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          final now = DateTime.now();
                          setState(() {
                            _focusedMonth = DateTime(now.year, now.month, 1);
                            _selectedDay =
                                DateTime(now.year, now.month, now.day);
                          });
                        },
                        child: const Text('Today',
                            style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      tooltip: 'Previous month',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(
                            _focusedMonth.year, _focusedMonth.month - 1, 1);
                      }),
                      icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(
                            _focusedMonth.year, _focusedMonth.month + 1, 1);
                      }),
                      icon: const Icon(Icons.chevron_right_rounded, size: 20),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _monthTitle(_focusedMonth),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PopupMenuButton<_CalFilter>(
                      tooltip: 'Filter: ${_filter.label}',
                      initialValue: _filter,
                      onSelected: (f) => setState(() => _filter = f),
                      itemBuilder: (ctx) => _CalFilter.values
                          .map(
                            (f) => PopupMenuItem<_CalFilter>(
                              value: f,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 20,
                                    child: _filter == f
                                        ? Icon(Icons.check_rounded,
                                            size: 16, color: AppColors.primary)
                                        : null,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(f.label),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: _filter != _CalFilter.all
                              ? AppColors.primarySoft
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: _filter != _CalFilter.all
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                        ),
                        child: Icon(
                          Icons.filter_list_rounded,
                          size: 18,
                          color: _filter != _CalFilter.all
                              ? AppColors.primary
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 16),

              if (widget.isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: _buildMonthGrid(days, today, eventsByDay),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 3,
                      child: _buildDayAgenda(selectedEvents),
                    ),
                  ],
                )
              else ...[
                _buildMonthGrid(days, today, eventsByDay),
                const SizedBox(height: 16),
                _buildDayAgenda(selectedEvents),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthGrid(
    List<DateTime> days,
    DateTime today,
    Map<DateTime, List<_CalEvent>> eventsByDay,
  ) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: AppColors.surfaceSubtle,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: weekdays
                  .map(
                    (w) => Expanded(
                      child: Center(
                        child: Text(
                          w.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const Divider(),
          for (var week = 0; week < 6; week++) ...[
            if (week > 0) const Divider(),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < 7; col++) ...[
                    if (col > 0) const VerticalDivider(width: 1),
                    Expanded(
                      child: _buildDayCell(
                        days[week * 7 + col],
                        today,
                        eventsByDay[_dateOnly(days[week * 7 + col])] ??
                            const [],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDayCell(
    DateTime day,
    DateTime today,
    List<_CalEvent> dayEvents,
  ) {
    final inMonth = day.month == _focusedMonth.month;
    final isToday = _sameDay(day, today);
    final isSelected = _sameDay(day, _selectedDay);

    return InkWell(
      onTap: () => setState(() => _selectedDay = day),
      hoverColor: AppColors.rowHover,
      child: Container(
        constraints: BoxConstraints(minHeight: widget.isDesktop ? 102 : 70),
        padding: const EdgeInsets.all(6),
        color: isSelected
            ? AppColors.primarySoft.withValues(alpha: 0.45)
            : inMonth
                ? AppColors.surface
                : AppColors.surfaceSubtle.withValues(alpha: 0.6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isToday ? AppColors.primary : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${day.day}',
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 12,
                        fontWeight: isToday || isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isToday
                            ? Colors.white
                            : inMonth
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
                if (dayEvents.isNotEmpty && !widget.isDesktop) ...[
                  const Spacer(),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
            if (widget.isDesktop && dayEvents.isNotEmpty) ...[
              const SizedBox(height: 4),
              ...dayEvents.take(3).map(
                    (e) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 3),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: e.type.bg,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        e.code != null ? '${e.code} · ${e.title}' : e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: e.type.fg,
                        ),
                      ),
                    ),
                  ),
              if (dayEvents.length > 3)
                Text(
                  '+${dayEvents.length - 3} more',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDayAgenda(List<_CalEvent> events) {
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatDateWithYear(_selectedDay),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${events.length} scheduled item${events.length == 1 ? '' : 's'}',
                        style: TextStyle(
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
          const Divider(),
          if (events.isEmpty)
            Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Nothing scheduled on this date.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            )
          else
            Column(
              children: events.map((e) {
                final isLast = e == events.last;
                return Column(
                  children: [
                    InkWell(
                      onTap: () => _openEvent(e),
                      hoverColor: AppColors.rowHover,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: e.type.bg,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    e.type.badge,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: e.type.fg,
                                    ),
                                  ),
                                ),
                                if (e.code != null) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    e.code!,
                                    style: AppTypography.tabular(
                                      TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              e.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              e.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isLast) const Divider(),
                  ],
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
