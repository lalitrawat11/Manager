import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';

enum _TimelineScope {
  both('Projects & Tasks'),
  projects('Projects only'),
  tasks('Tasks only');

  const _TimelineScope(this.label);
  final String label;
}

enum _TimelineZoom {
  day('Day', 38.0),
  week('Week', 18.0),
  month('Month', 9.0);

  const _TimelineZoom(this.label, this.pxPerDay);
  final String label;
  final double pxPerDay;
}

class _TimelineRow {
  const _TimelineRow({
    required this.id,
    required this.isProject,
    required this.code,
    required this.title,
    required this.start,
    required this.end,
    required this.color,
    required this.bgColor,
    required this.isOverdue,
    required this.hasOverlap,
    this.subtitle,
    this.members = const [],
    this.project,
    this.task,
  });

  final String id;
  final bool isProject;
  final String code;
  final String title;
  final String? subtitle;
  final DateTime start;
  final DateTime end;
  final Color color;
  final Color bgColor;
  final bool isOverdue;
  final bool hasOverlap;
  final List<TeamMember> members;
  final ProjectItem? project;
  final WorkTask? task;
}

/// Interactive Gantt-style Timeline to inspect start/end spans and overlaps
/// across Projects and Tasks.
class TimelinePanel extends StatefulWidget {
  const TimelinePanel({
    super.key,
    required this.projects,
    required this.tasks,
    required this.onOpenTask,
    this.onOpenProject,
  });

  final List<ProjectItem> projects;
  final List<WorkTask> tasks;
  final ValueChanged<WorkTask> onOpenTask;
  final ValueChanged<ProjectItem>? onOpenProject;

  @override
  State<TimelinePanel> createState() => _TimelinePanelState();
}

class _TimelinePanelState extends State<TimelinePanel> {
  final ScrollController _hScroll = ScrollController();
  _TimelineScope _scope = _TimelineScope.both;
  _TimelineZoom _zoom = _TimelineZoom.day;
  bool _highlightOverlaps = true;
  final Set<String> _collapsedProjects = {};

  @override
  void dispose() {
    _hScroll.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _rangesOverlap(DateTime aStart, DateTime aEnd, DateTime bStart, DateTime bEnd) {
    return !aEnd.isBefore(bStart) && !bEnd.isBefore(aStart);
  }

  (DateTime, DateTime) _taskSpan(WorkTask t) {
    final end = _dateOnly(t.dueDate);
    final rawStart = t.startDate != null
        ? _dateOnly(t.startDate!)
        : _dateOnly(t.createdAt);
    final start = rawStart.isAfter(end)
        ? end.subtract(const Duration(days: 2))
        : rawStart;
    return (start, end);
  }

  (DateTime, DateTime) _projectSpan(ProjectItem p, List<WorkTask> pTasks) {
    DateTime start = _dateOnly(p.createdAt);
    DateTime end = p.dueDate != null
        ? _dateOnly(p.dueDate!)
        : start.add(const Duration(days: 14));
    for (final t in pTasks) {
      final (ts, te) = _taskSpan(t);
      if (ts.isBefore(start)) start = ts;
      if (te.isAfter(end)) end = te;
    }
    if (end.isBefore(start)) end = start.add(const Duration(days: 3));
    return (start, end);
  }

  List<_TimelineRow> _buildRows() {
    // Detect overlapping tasks per assignee (open tasks only)
    final overlappingTaskIds = <String>{};
    final openTasks = widget.tasks.where((t) => t.isOpen).toList();
    for (var i = 0; i < openTasks.length; i++) {
      final a = openTasks[i];
      final (aStart, aEnd) = _taskSpan(a);
      for (var j = i + 1; j < openTasks.length; j++) {
        final b = openTasks[j];
        if (a.assignee != b.assignee || a.assignee == 'Unassigned') continue;
        final (bStart, bEnd) = _taskSpan(b);
        if (_rangesOverlap(aStart, aEnd, bStart, bEnd)) {
          overlappingTaskIds.add(a.id);
          overlappingTaskIds.add(b.id);
        }
      }
    }

    // Detect overlapping active projects
    final projectSpans = <String, (DateTime, DateTime)>{};
    for (final p in widget.projects) {
      final pTasks = widget.tasks.where((t) => t.projectId == p.id).toList();
      projectSpans[p.id] = _projectSpan(p, pTasks);
    }
    final overlappingProjectIds = <String>{};
    for (var i = 0; i < widget.projects.length; i++) {
      final a = widget.projects[i];
      if (a.status == ProjectStatus.completed) continue;
      final (aStart, aEnd) = projectSpans[a.id]!;
      for (var j = i + 1; j < widget.projects.length; j++) {
        final b = widget.projects[j];
        if (b.status == ProjectStatus.completed) continue;
        final (bStart, bEnd) = projectSpans[b.id]!;
        if (_rangesOverlap(aStart, aEnd, bStart, bEnd)) {
          overlappingProjectIds.add(a.id);
          overlappingProjectIds.add(b.id);
        }
      }
    }

    final rows = <_TimelineRow>[];

    if (_scope == _TimelineScope.tasks) {
      final sorted = [...widget.tasks]
        ..sort((a, b) => _taskSpan(a).$1.compareTo(_taskSpan(b).$1));
      for (final t in sorted) {
        final (s, e) = _taskSpan(t);
        rows.add(_TimelineRow(
          id: t.id,
          isProject: false,
          code: t.code,
          title: t.title,
          subtitle: '${t.projectCode} · ${t.assignee}',
          start: s,
          end: e,
          color: t.status.fgColor,
          bgColor: t.status.bgColor,
          isOverdue: t.isOverdue,
          hasOverlap: overlappingTaskIds.contains(t.id),
          members: t.collaborators,
          task: t,
        ));
      }
      return rows;
    }

    for (final p in widget.projects) {
      final pTasks = widget.tasks.where((t) => t.projectId == p.id).toList()
        ..sort((a, b) => _taskSpan(a).$1.compareTo(_taskSpan(b).$1));
      final (ps, pe) = projectSpans[p.id]!;
      rows.add(_TimelineRow(
        id: p.id,
        isProject: true,
        code: p.code,
        title: p.name,
        subtitle: '${pTasks.length} tasks · ${p.status.label}',
        start: ps,
        end: pe,
        color: AppColors.primary,
        bgColor: AppColors.primarySoft,
        isOverdue: false,
        hasOverlap: overlappingProjectIds.contains(p.id),
        members: p.members,
        project: p,
      ));

      if (_scope == _TimelineScope.both && !_collapsedProjects.contains(p.id)) {
        for (final t in pTasks) {
          final (ts, te) = _taskSpan(t);
          rows.add(_TimelineRow(
            id: t.id,
            isProject: false,
            code: t.code,
            title: t.title,
            subtitle: t.assignee,
            start: ts,
            end: te,
            color: t.status.fgColor,
            bgColor: t.status.bgColor,
            isOverdue: t.isOverdue,
            hasOverlap: overlappingTaskIds.contains(t.id),
            members: t.collaborators,
            task: t,
          ));
        }
      }
    }

    return rows;
  }

  void _scrollToDate(DateTime rangeStart, DateTime target) {
    if (!_hScroll.hasClients) return;
    final offsetDays = target.difference(rangeStart).inDays - 3;
    final px = (offsetDays * _zoom.pxPerDay)
        .clamp(0.0, _hScroll.position.maxScrollExtent);
    _hScroll.animateTo(
      px,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _buildRows();
    final today = _dateOnly(DateTime.now());

    DateTime minDate = today.subtract(const Duration(days: 5));
    DateTime maxDate = today.add(const Duration(days: 25));
    for (final r in rows) {
      if (r.start.isBefore(minDate)) minDate = r.start;
      if (r.end.isAfter(maxDate)) maxDate = r.end;
    }
    final rangeStart = minDate.subtract(const Duration(days: 3));
    final rangeEnd = maxDate.add(const Duration(days: 7));
    final totalDays = math.max(14, rangeEnd.difference(rangeStart).inDays + 1);
    final pxPerDay = _zoom.pxPerDay;
    final timelineWidth = totalDays * pxPerDay;
    final todayOffset = today.difference(rangeStart).inDays * pxPerDay;

    final overlapCount = rows.where((r) => r.hasOverlap).length;
    const leftColWidth = 268.0;
    const rowHeight = 46.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Controls bar
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ..._TimelineScope.values.map(
                  (s) => ChoiceChip(
                    label: Text(s.label),
                    selected: _scope == s,
                    onSelected: (_) => setState(() => _scope = s),
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: Text(
                    overlapCount > 0
                        ? 'Highlight overlaps ($overlapCount)'
                        : 'Highlight overlaps',
                  ),
                  selected: _highlightOverlaps,
                  onSelected: (v) => setState(() => _highlightOverlaps = v),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: () => _scrollToDate(rangeStart, today),
                  child: const Text('Today'),
                ),
                ..._TimelineZoom.values.map(
                  (z) => ChoiceChip(
                    label: Text(z.label),
                    selected: _zoom == z,
                    onSelected: (_) => setState(() => _zoom = z),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Gantt Container
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: rows.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      'No projects or tasks to plot on timeline.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Fixed Left Labels Column
                    SizedBox(
                      width: leftColWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            height: 44,
                            color: AppColors.surfaceSubtle,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.centerLeft,
                            child: const Text(
                              'PROJECT / TASK',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          const Divider(),
                          for (var i = 0; i < rows.length; i++) ...[
                            if (i > 0) const Divider(),
                            _buildLeftLabel(rows[i], rowHeight),
                          ],
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),

                    // Scrollable Right Timeline Grid
                    Expanded(
                      child: Scrollbar(
                        controller: _hScroll,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _hScroll,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: timelineWidth,
                            child: Stack(
                              children: [
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Date Header Row
                                    _buildDateHeader(
                                      rangeStart,
                                      totalDays,
                                      pxPerDay,
                                      today,
                                    ),
                                    const Divider(),
                                    // Gantt Bars
                                    for (var i = 0; i < rows.length; i++) ...[
                                      if (i > 0) const Divider(),
                                      _buildBarRow(
                                        rows[i],
                                        rangeStart,
                                        totalDays,
                                        pxPerDay,
                                        rowHeight,
                                      ),
                                    ],
                                  ],
                                ),

                                // Today vertical marker line
                                if (todayOffset >= 0 &&
                                    todayOffset <= timelineWidth)
                                  Positioned(
                                    left: todayOffset + (pxPerDay / 2),
                                    top: 0,
                                    bottom: 0,
                                    child: IgnorePointer(
                                      child: Container(
                                        width: 1.5,
                                        color: AppColors.alertRed
                                            .withValues(alpha: 0.65),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildLeftLabel(_TimelineRow row, double height) {
    final isCollapsed =
        row.isProject && _collapsedProjects.contains(row.id);

    return InkWell(
      onTap: () {
        if (row.task != null) {
          widget.onOpenTask(row.task!);
        } else if (row.project != null && widget.onOpenProject != null) {
          widget.onOpenProject!(row.project!);
        }
      },
      hoverColor: AppColors.rowHover,
      child: Container(
        height: height,
        color: row.isProject
            ? AppColors.surfaceSubtle.withValues(alpha: 0.6)
            : AppColors.surface,
        padding: EdgeInsets.only(
          left: row.isProject ? 8 : (_scope == _TimelineScope.both ? 24 : 12),
          right: 10,
        ),
        child: Row(
          children: [
            if (row.isProject && _scope == _TimelineScope.both)
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                icon: Icon(
                  isCollapsed
                      ? Icons.chevron_right_rounded
                      : Icons.expand_more_rounded,
                  size: 17,
                  color: AppColors.textSecondary,
                ),
                onPressed: () {
                  setState(() {
                    if (isCollapsed) {
                      _collapsedProjects.remove(row.id);
                    } else {
                      _collapsedProjects.add(row.id);
                    }
                  });
                },
              ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        row.code,
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: row.isProject
                                ? AppColors.primary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                      if (_highlightOverlaps && row.hasOverlap) ...[
                        const SizedBox(width: 5),
                        const Tooltip(
                          message: 'Overlaps with another active item',
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 13,
                            color: AppColors.punchOrange,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    row.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          row.isProject ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (row.members.isNotEmpty) ...[
              const SizedBox(width: 6),
              AvatarStack(
                members: row.members,
                maxVisible: 2,
                radius: 9.5,
                overlap: 6,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDateHeader(
    DateTime rangeStart,
    int totalDays,
    double pxPerDay,
    DateTime today,
  ) {
    final step = switch (_zoom) {
      _TimelineZoom.day => 1,
      _TimelineZoom.week => 2,
      _TimelineZoom.month => 5,
    };

    return Container(
      height: 44,
      color: AppColors.surfaceSubtle,
      child: Stack(
        children: [
          for (var i = 0; i < totalDays; i++)
            if (i % step == 0)
              Positioned(
                left: i * pxPerDay,
                top: 0,
                bottom: 0,
                width: pxPerDay * step,
                child: Container(
                  decoration: const BoxDecoration(
                    border: Border(
                      right: BorderSide(color: AppColors.border, width: 0.6),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Builder(
                    builder: (_) {
                      final d = rangeStart.add(Duration(days: i));
                      final isToday = d.year == today.year &&
                          d.month == today.month &&
                          d.day == today.day;
                      return Text(
                        formatShortDate(d),
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 10.5,
                            fontWeight:
                                isToday ? FontWeight.w700 : FontWeight.w500,
                            color: isToday
                                ? AppColors.alertRed
                                : AppColors.textMuted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildBarRow(
    _TimelineRow row,
    DateTime rangeStart,
    int totalDays,
    double pxPerDay,
    double height,
  ) {
    final startDays = row.start.difference(rangeStart).inDays;
    final spanDays = math.max(1, row.end.difference(row.start).inDays + 1);
    final left = startDays * pxPerDay;
    final width = math.max(26.0, spanDays * pxPerDay);
    final showOverlapAccent = _highlightOverlaps && row.hasOverlap;

    return Container(
      height: height,
      color: row.isProject
          ? AppColors.surfaceSubtle.withValues(alpha: 0.35)
          : AppColors.surface,
      child: Stack(
        children: [
          // Subtle weekend shading in Day zoom
          if (_zoom == _TimelineZoom.day)
            for (var i = 0; i < totalDays; i++)
              if (rangeStart.add(Duration(days: i)).weekday >= 6)
                Positioned(
                  left: i * pxPerDay,
                  top: 0,
                  bottom: 0,
                  width: pxPerDay,
                  child: Container(
                    color: AppColors.surfaceSubtle.withValues(alpha: 0.55),
                  ),
                ),

          // Gantt Bar
          Positioned(
            left: left,
            top: row.isProject ? 10 : 9,
            height: row.isProject ? 26 : 28,
            width: width,
            child: Tooltip(
              message:
                  '${row.code}: ${row.title}\n${formatShortDate(row.start)} → ${formatShortDate(row.end)}${row.subtitle != null ? '\n${row.subtitle}' : ''}${row.hasOverlap ? '\n⚠ Overlaps with another active item' : ''}',
              child: InkWell(
                onTap: () {
                  if (row.task != null) {
                    widget.onOpenTask(row.task!);
                  } else if (row.project != null &&
                      widget.onOpenProject != null) {
                    widget.onOpenProject!(row.project!);
                  }
                },
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: row.isProject
                        ? AppColors.primary.withValues(alpha: 0.16)
                        : row.bgColor,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: showOverlapAccent
                          ? AppColors.punchOrange
                          : row.isOverdue
                              ? AppColors.alertRed
                              : row.color.withValues(alpha: 0.6),
                      width: showOverlapAccent || row.isOverdue ? 1.6 : 1,
                    ),
                  ),
                  child: Text(
                    width >= 90
                        ? '${row.code} · ${row.title}'
                        : row.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: row.isProject ? AppColors.primary : row.color,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
