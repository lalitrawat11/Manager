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
  day('Day', 58.0),
  week('Week', 26.0),
  month('Month', 12.0);

  const _TimelineZoom(this.label, this.pxPerDay);
  final String label;
  final double pxPerDay;
}

class _TimelineRow {
  const _TimelineRow({
    required this.id,
    required this.isProject,
    this.isSubtask = false,
    this.hasSubtasks = false,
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
  final bool isSubtask;
  final bool hasSubtasks;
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
  final Set<String> _expandedTasks = {};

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

    void addTasksHierarchically(
      List<WorkTask> pool, {
      required bool includeProjectCode,
    }) {
      final poolIds = pool.map((t) => t.id).toSet();
      final childrenByParent = <String, List<WorkTask>>{};
      final topLevel = <WorkTask>[];
      for (final t in pool) {
        final pid = t.parentTaskId;
        if (pid != null && pid.isNotEmpty && poolIds.contains(pid)) {
          childrenByParent.putIfAbsent(pid, () => <WorkTask>[]).add(t);
        } else {
          topLevel.add(t);
        }
      }
      topLevel.sort((a, b) => _taskSpan(a).$1.compareTo(_taskSpan(b).$1));

      for (final t in topLevel) {
        final children = childrenByParent[t.id] ?? const <WorkTask>[];
        final (ts, te) = _taskSpan(t);
        rows.add(_TimelineRow(
          id: t.id,
          isProject: false,
          isSubtask: false,
          hasSubtasks: children.isNotEmpty,
          code: t.code,
          title: t.title,
          subtitle: includeProjectCode && t.projectCode.isNotEmpty
              ? '${t.projectCode} · ${t.assignee}'
              : t.assignee,
          start: ts,
          end: te,
          color: t.status.fgColor,
          bgColor: t.status.bgColor,
          isOverdue: t.isOverdue,
          hasOverlap: overlappingTaskIds.contains(t.id),
          members: t.collaborators,
          task: t,
        ));

        if (children.isNotEmpty && _expandedTasks.contains(t.id)) {
          final sortedChildren = [...children]
            ..sort((a, b) => _taskSpan(a).$1.compareTo(_taskSpan(b).$1));
          for (final sub in sortedChildren) {
            final (ss, se) = _taskSpan(sub);
            rows.add(_TimelineRow(
              id: sub.id,
              isProject: false,
              isSubtask: true,
              hasSubtasks: false,
              code: sub.code,
              title: sub.title,
              subtitle: sub.assignee,
              start: ss,
              end: se,
              color: sub.status.fgColor,
              bgColor: sub.status.bgColor,
              isOverdue: sub.isOverdue,
              hasOverlap: overlappingTaskIds.contains(sub.id),
              members: sub.collaborators,
              task: sub,
            ));
          }
        }
      }
    }

    if (_scope == _TimelineScope.tasks) {
      addTasksHierarchically(widget.tasks, includeProjectCode: true);
      return rows;
    }

    final projectIds = widget.projects.map((p) => p.id).toSet();
    for (final p in widget.projects) {
      final pTasks = widget.tasks.where((t) => t.projectId == p.id).toList();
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
        addTasksHierarchically(pTasks, includeProjectCode: false);
      }
    }

    if (_scope == _TimelineScope.both) {
      final orphanTasks = widget.tasks
          .where((t) => t.projectId.isEmpty || !projectIds.contains(t.projectId))
          .toList();
      if (orphanTasks.isNotEmpty) {
        addTasksHierarchically(orphanTasks, includeProjectCode: false);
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
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PopupMenuButton<_TimelineScope>(
                  tooltip: 'Filter timeline items',
                  onSelected: (s) => setState(() => _scope = s),
                  itemBuilder: (_) => _TimelineScope.values
                      .map(
                        (s) => PopupMenuItem<_TimelineScope>(
                          value: s,
                          height: 36,
                          child: Row(
                            children: [
                              if (_scope == s)
                                Icon(Icons.check_rounded,
                                    size: 15, color: AppColors.primary)
                              else
                                const SizedBox(width: 15),
                              const SizedBox(width: 8),
                              Text(
                                s.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _scope == s
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _scope == s
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _scope.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_drop_down_rounded,
                            size: 18, color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => setState(
                      () => _highlightOverlaps = !_highlightOverlaps),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: _highlightOverlaps
                          ? AppColors.textPrimary.withValues(alpha: 0.12)
                          : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _highlightOverlaps
                            ? AppColors.textSecondary.withValues(alpha: 0.45)
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_highlightOverlaps) ...[
                          Icon(Icons.check_rounded,
                              size: 13, color: AppColors.textPrimary),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          overlapCount > 0
                              ? 'Highlight overlaps ($overlapCount)'
                              : 'Highlight overlaps',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _highlightOverlaps
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: _highlightOverlaps
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  height: 32,
                  child: OutlinedButton(
                    onPressed: () => _scrollToDate(rangeStart, today),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    child: const Text('Today'),
                  ),
                ),
                PopupMenuButton<_TimelineZoom>(
                  tooltip: 'Change time range',
                  onSelected: (z) => setState(() => _zoom = z),
                  itemBuilder: (_) => _TimelineZoom.values
                      .map(
                        (z) => PopupMenuItem<_TimelineZoom>(
                          value: z,
                          height: 36,
                          child: Row(
                            children: [
                              if (_zoom == z)
                                Icon(Icons.check_rounded,
                                    size: 15, color: AppColors.primary)
                              else
                                const SizedBox(width: 15),
                              const SizedBox(width: 8),
                              Text(
                                z.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _zoom == z
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _zoom == z
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _zoom.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_drop_down_rounded,
                            size: 18, color: AppColors.textSecondary),
                      ],
                    ),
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
              ? Padding(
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
                            child: Text(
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
                          const SizedBox(height: 18),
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
                                    const SizedBox(height: 18),
                                  ],
                                ),

                                // Today vertical marker line
                                if (todayOffset >= 0 &&
                                    todayOffset <= timelineWidth)
                                  Positioned(
                                    left: todayOffset + (pxPerDay / 2),
                                    top: 0,
                                    bottom: 18,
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
    final isTaskExpanded =
        !row.isProject && row.hasSubtasks && _expandedTasks.contains(row.id);

    final double leftPad;
    if (row.isProject) {
      leftPad = 8;
    } else if (row.isSubtask) {
      leftPad = _scope == _TimelineScope.both ? 44 : 28;
    } else {
      leftPad = _scope == _TimelineScope.both ? 20 : 8;
    }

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
            : (isTaskExpanded
                ? AppColors.primarySoft.withValues(alpha: 0.35)
                : AppColors.surface),
        padding: EdgeInsets.only(left: leftPad, right: 10),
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
              )
            else if (!row.isProject && !row.isSubtask && row.hasSubtasks)
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                icon: Icon(
                  isTaskExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_right_rounded,
                  size: 17,
                  color: AppColors.textSecondary,
                ),
                onPressed: () {
                  setState(() {
                    if (isTaskExpanded) {
                      _expandedTasks.remove(row.id);
                    } else {
                      _expandedTasks.add(row.id);
                    }
                  });
                },
              )
            else if (!row.isProject && !row.isSubtask)
              const SizedBox(width: 22)
            else if (row.isSubtask) ...[
              Icon(Icons.account_tree_outlined,
                  size: 14, color: AppColors.primary),
              const SizedBox(width: 6),
            ],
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
                        Tooltip(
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
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(color: AppColors.border, width: 0.6),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  child: Builder(
                    builder: (_) {
                      final d = rangeStart.add(Duration(days: i));
                      final isToday = d.year == today.year &&
                          d.month == today.month &&
                          d.day == today.day;
                      final parts = formatShortDate(d).split(' ');
                      if (_zoom == _TimelineZoom.day && parts.length == 2) {
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              parts[0],
                              style: AppTypography.tabular(
                                TextStyle(
                                  fontSize: 12,
                                  fontWeight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: isToday
                                      ? AppColors.alertRed
                                      : AppColors.textPrimary,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            Text(
                              parts[1],
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: isToday
                                    ? AppColors.alertRed
                                    : AppColors.textMuted,
                                height: 1.15,
                              ),
                            ),
                          ],
                        );
                      }
                      return Text(
                        formatShortDate(d),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 11,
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
