import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';

enum _ReportTab {
  overview('Overview', Icons.dashboard_outlined),
  workload('Team workload', Icons.groups_outlined),
  projects('Projects', Icons.folder_outlined),
  siteVisits('Site visits', Icons.location_on_outlined);

  const _ReportTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _ReportPeriod {
  days7('Last 7 days', 7),
  days30('Last 30 days', 30),
  days90('Last 90 days', 90),
  all('All time', null);

  const _ReportPeriod(this.label, this.days);
  final String label;
  final int? days;
}

/// Manager-focused Reports workspace with four tabs:
/// 1. Overview: open, overdue, completed tasks, visits made, projects falling behind
/// 2. Team workload: open, overdue, completed tasks & time spent per person + load status
/// 3. Projects: progress, overdue tasks & total time per project with tap-through to task list
/// 4. Site visits: visits per site, visits per person, and sites not visited recently
class ReportsPanel extends StatefulWidget {
  const ReportsPanel({
    super.key,
    required this.projects,
    required this.sites,
    required this.tasks,
    required this.isDesktop,
    required this.onOpenSite,
    required this.onOpenProject,
    required this.onOpenTasksFiltered,
  });

  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final bool isDesktop;
  final ValueChanged<ProjectSite> onOpenSite;
  final ValueChanged<ProjectItem> onOpenProject;
  final void Function({
    String? projectCode,
    TaskStatus? status,
    bool overdueOnly,
    bool openOnly,
    String? assignee,
  }) onOpenTasksFiltered;

  @override
  State<ReportsPanel> createState() => _ReportsPanelState();
}

class _ReportsPanelState extends State<ReportsPanel> {
  _ReportTab _tab = _ReportTab.overview;
  _ReportPeriod _period = _ReportPeriod.days30;
  final TextEditingController _workloadSearchCtrl = TextEditingController();
  String _workloadQuery = '';
  _LoadLevel? _workloadLevelFilter;
  bool _workloadOverdueOnly = false;

  @override
  void dispose() {
    _workloadSearchCtrl.dispose();
    super.dispose();
  }

  DateTime? get _cutoff {
    final d = _period.days;
    if (d == null) return null;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).subtract(Duration(days: d));
  }

  bool _inPeriod(DateTime dt) {
    final c = _cutoff;
    if (c == null) return true;
    return !dt.isBefore(c);
  }

  List<WorkTask> get _periodTasks =>
      widget.tasks.where((t) => _inPeriod(t.updatedAt) || t.isOpen).toList();

  List<_FlatVisit> get _periodVisits {
    final now = DateTime.now();
    final out = <_FlatVisit>[];
    for (final site in widget.sites) {
      for (final v in site.visits) {
        if (!v.visitedAt.isAfter(now) && _inPeriod(v.visitedAt)) {
          out.add(_FlatVisit(site: site, visit: v));
        }
      }
    }
    out.sort((a, b) => b.visit.visitedAt.compareTo(a.visit.visitedAt));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final periodDropdown = SizedBox(
      width: 150,
      child: DropdownButtonFormField<_ReportPeriod>(
        initialValue: _period,
        isDense: true,
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        ),
        items: _ReportPeriod.values
            .map(
              (p) => DropdownMenuItem(
                value: p,
                child: Text(
                  p.label,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => _period = v);
        },
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Clean underline tab bar (+ Period selector on desktop)
        Container(
          color: AppColors.surface,
          padding: EdgeInsets.symmetric(
            horizontal: widget.isDesktop ? 24 : 12,
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _ReportTab.values.map((t) {
                      final selected = _tab == t;
                      return InkWell(
                        onTap: () => setState(() => _tab = t),
                        hoverColor: AppColors.rowHover,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: widget.isDesktop ? 16 : 12,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: selected
                                    ? AppColors.primary
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                          ),
                          child: Text(
                            t.label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              if (widget.isDesktop) ...[
                const SizedBox(width: 12),
                periodDropdown,
              ],
            ],
          ),
        ),
        const Divider(),

        if (!widget.isDesktop)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                const Spacer(),
                periodDropdown,
              ],
            ),
          ),

        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(widget.isDesktop ? 24 : 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1220),
                child: switch (_tab) {
                  _ReportTab.overview => _buildOverviewTab(),
                  _ReportTab.workload => _buildWorkloadTab(),
                  _ReportTab.projects => _buildProjectsTab(),
                  _ReportTab.siteVisits => _buildSiteVisitsTab(),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 1. OVERVIEW TAB
  // ---------------------------------------------------------------------------
  Widget _buildOverviewTab() {
    final tasks = _periodTasks;
    final openCount = tasks.where((t) => t.isOpen).length;
    final overdueCount = tasks.where((t) => t.isOverdue).length;
    final completedCount = tasks
        .where((t) => t.status == TaskStatus.done && _inPeriod(t.updatedAt))
        .length;
    final visitsCount = _periodVisits.length;

    // Projects falling behind: have overdue tasks OR completion < 40%
    final behindProjects = <_ProjectHealth>[];
    for (final p in widget.projects) {
      final pTasks = widget.tasks.where((t) => t.projectId == p.id).toList();
      final done = pTasks.where((t) => t.status == TaskStatus.done).length;
      final overdue = pTasks.where((t) => t.isOverdue).length;
      final pct = pTasks.isEmpty ? 1.0 : done / pTasks.length;
      if (overdue > 0 || pct < 0.4) {
        behindProjects.add(_ProjectHealth(
          project: p,
          total: pTasks.length,
          done: done,
          overdue: overdue,
          progress: pct,
        ));
      }
    }
    behindProjects.sort((a, b) => b.overdue.compareTo(a.overdue));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 4 KPI Cards
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 760 ? 4 : 2;
            const gap = 12.0;
            final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
            final cards = [
              _ReportKpiCard(
                label: 'Open Tasks',
                value: '$openCount',
                subtext: '${_period.label} active backlog',
                accent: AppColors.primary,
                tint: AppColors.primarySoft,
                icon: Icons.pending_actions_rounded,
                onTap: () => widget.onOpenTasksFiltered(
                  openOnly: true,
                  overdueOnly: false,
                ),
              ),
              _ReportKpiCard(
                label: 'Overdue Tasks',
                value: '$overdueCount',
                subtext: overdueCount > 0 ? 'Needs immediate action' : 'On track',
                accent: AppColors.alertRed,
                tint: AppColors.alertRedTint,
                icon: Icons.warning_amber_rounded,
                onTap: () => widget.onOpenTasksFiltered(
                  overdueOnly: true,
                  openOnly: false,
                ),
              ),
              _ReportKpiCard(
                label: 'Completed',
                value: '$completedCount',
                subtext: _period.label,
                accent: AppColors.emerald,
                tint: AppColors.emeraldTint,
                icon: Icons.check_circle_outline_rounded,
                onTap: () => widget.onOpenTasksFiltered(
                  status: TaskStatus.done,
                  overdueOnly: false,
                  openOnly: false,
                ),
              ),
              _ReportKpiCard(
                label: 'Visits Made',
                value: '$visitsCount',
                subtext: 'Across ${widget.sites.length} sites',
                accent: AppColors.cyanBlue,
                tint: AppColors.cyanBlueTint,
                icon: Icons.location_on_outlined,
                onTap: () => setState(() => _tab = _ReportTab.siteVisits),
              ),
            ];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: cards
                  .map((c) => SizedBox(width: cardW, child: c))
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 18),

        // Projects Falling Behind
        _ReportCard(
          title: 'Projects Falling Behind',
          subtitle: 'Projects with overdue tasks or under 40% completion',
          trailing: TextButton(
            onPressed: () => setState(() => _tab = _ReportTab.projects),
            child: const Text('All projects →'),
          ),
          child: behindProjects.isEmpty
              ? const _EmptyNote('All projects are on schedule.')
              : Column(
                  children: behindProjects.map((h) {
                    final isLast = h == behindProjects.last;
                    final pctLabel = '${(h.progress * 100).round()}%';
                    return Column(
                      children: [
                        InkWell(
                          onTap: () => widget.onOpenTasksFiltered(
                            projectCode: h.project.code,
                            overdueOnly: h.overdue > 0,
                            openOnly: h.overdue == 0,
                          ),
                          hoverColor: AppColors.rowHover,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    h.project.code,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 4,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        h.project.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${h.done}/${h.total} tasks completed',
                                        style: AppTypography.tabular(
                                          const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (widget.isDesktop)
                                  Expanded(
                                    flex: 3,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: LinearProgressIndicator(
                                            value: h.progress,
                                            minHeight: 6,
                                            borderRadius:
                                                BorderRadius.circular(5),
                                            backgroundColor:
                                                AppColors.surfaceSubtle,
                                            color: h.overdue > 0
                                                ? AppColors.alertRed
                                                : AppColors.amber,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 34,
                                          child: Text(
                                            pctLabel,
                                            textAlign: TextAlign.right,
                                            style: AppTypography.tabular(
                                              const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: h.overdue > 0
                                        ? AppColors.alertRedTint
                                        : AppColors.amberTint,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    h.overdue > 0
                                        ? '${h.overdue} overdue'
                                        : '$pctLabel done',
                                    style: AppTypography.tabular(
                                      TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: h.overdue > 0
                                            ? AppColors.alertRed
                                            : AppColors.amber,
                                      ),
                                    ),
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
        ),
        const SizedBox(height: 16),

        // Status Breakdown
        _ReportCard(
          title: 'Task Status Breakdown',
          subtitle: 'Distribution across all ${tasks.length} tracked tasks',
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: TaskStatus.values.map((st) {
                final count = tasks.where((t) => t.status == st).length;
                final pct =
                    tasks.isEmpty ? 0 : ((count / tasks.length) * 100).round();
                return InkWell(
                  onTap: () => widget.onOpenTasksFiltered(
                    status: st,
                    overdueOnly: false,
                    openOnly: false,
                  ),
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    width: 160,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: st.fgColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              st.label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$count ($pct%)',
                          style: AppTypography.tabular(
                            const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. TEAM WORKLOAD TAB
  // ---------------------------------------------------------------------------
  Widget _buildWorkloadTab() {
    final rows = <_PersonWorkload>[];
    for (final m in kWorkspaceMembers) {
      final personTasks = widget.tasks
          .where((t) => t.assignee == m.name || t.collaborators.contains(m))
          .toList();
      final open = personTasks.where((t) => t.isOpen).length;
      final overdue = personTasks.where((t) => t.isOverdue).length;
      final completed = personTasks
          .where((t) => t.status == TaskStatus.done && _inPeriod(t.updatedAt))
          .length;
      final minutes = personTasks
          .where((t) => _inPeriod(t.updatedAt) || t.isOpen)
          .fold<int>(0, (sum, t) => sum + t.elapsedMinutes);

      rows.add(_PersonWorkload(
        member: m,
        open: open,
        overdue: overdue,
        completed: completed,
        minutes: minutes,
      ));
    }

    rows.sort((a, b) => b.open.compareTo(a.open));
    final maxOpen =
        rows.isEmpty ? 1 : rows.map((r) => r.open).reduce((a, b) => a > b ? a : b).clamp(1, 999);
    final avgOpen = rows.isEmpty
        ? 0.0
        : rows.fold<int>(0, (s, r) => s + r.open) / rows.length;

    _LoadLevel levelFor(_PersonWorkload r) {
      if (r.open >= (avgOpen * 1.25).ceil() || r.overdue >= 5) {
        return _LoadLevel.overloaded;
      }
      if (r.open <= (avgOpen * 0.75).floor()) {
        return _LoadLevel.hasRoom;
      }
      return _LoadLevel.balanced;
    }

    final q = _workloadQuery.trim().toLowerCase();
    final filteredRows = rows.where((r) {
      if (_workloadLevelFilter != null && levelFor(r) != _workloadLevelFilter) {
        return false;
      }
      if (_workloadOverdueOnly && r.overdue == 0) {
        return false;
      }
      if (q.isEmpty) return true;
      return r.member.name.toLowerCase().contains(q) ||
          r.member.role.toLowerCase().contains(q) ||
          r.member.initials.toLowerCase().contains(q);
    }).toList();

    final activeFilterCount = (_workloadLevelFilter != null ? 1 : 0) +
        (_workloadOverdueOnly ? 1 : 0);

    return _ReportCard(
      title: 'Workload by Person',
      subtitle: 'Click any count to view that person\'s tasks',
      trailing: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: widget.isDesktop ? 220 : 160,
            height: 34,
            child: TextField(
              controller: _workloadSearchCtrl,
              style: const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(
                hintText: 'Search person or role...',
                hintStyle: const TextStyle(
                    fontSize: 12, color: AppColors.textMuted),
                prefixIcon: const Icon(Icons.search_rounded,
                    size: 16, color: AppColors.textMuted),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 32, minHeight: 32),
                suffixIcon: _workloadQuery.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.close_rounded,
                            size: 15, color: AppColors.textMuted),
                        onPressed: () {
                          _workloadSearchCtrl.clear();
                          setState(() => _workloadQuery = '');
                        },
                      )
                    : null,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
              onChanged: (v) => setState(() => _workloadQuery = v),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Filter workload table',
            onSelected: (value) {
              setState(() {
                switch (value) {
                  case 'clear':
                    _workloadLevelFilter = null;
                    _workloadOverdueOnly = false;
                  case 'overloaded':
                    _workloadLevelFilter =
                        _workloadLevelFilter == _LoadLevel.overloaded
                            ? null
                            : _LoadLevel.overloaded;
                  case 'balanced':
                    _workloadLevelFilter =
                        _workloadLevelFilter == _LoadLevel.balanced
                            ? null
                            : _LoadLevel.balanced;
                  case 'hasRoom':
                    _workloadLevelFilter =
                        _workloadLevelFilter == _LoadLevel.hasRoom
                            ? null
                            : _LoadLevel.hasRoom;
                  case 'overdueOnly':
                    _workloadOverdueOnly = !_workloadOverdueOnly;
                }
              });
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'overloaded',
                child: Text(
                  _workloadLevelFilter == _LoadLevel.overloaded
                      ? '✓ Overloaded'
                      : 'Overloaded',
                ),
              ),
              PopupMenuItem(
                value: 'balanced',
                child: Text(
                  _workloadLevelFilter == _LoadLevel.balanced
                      ? '✓ Balanced'
                      : 'Balanced',
                ),
              ),
              PopupMenuItem(
                value: 'hasRoom',
                child: Text(
                  _workloadLevelFilter == _LoadLevel.hasRoom
                      ? '✓ Has room'
                      : 'Has room',
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'overdueOnly',
                child: Text(
                  _workloadOverdueOnly
                      ? '✓ Has overdue tasks'
                      : 'Has overdue tasks',
                ),
              ),
              if (activeFilterCount > 0) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'clear',
                  child: Text(
                    'Clear filters',
                    style: TextStyle(color: AppColors.alertRed),
                  ),
                ),
              ],
            ],
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: activeFilterCount > 0
                    ? AppColors.primarySoft
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: activeFilterCount > 0
                      ? AppColors.primary.withValues(alpha: 0.4)
                      : AppColors.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.filter_list_rounded,
                    size: 16,
                    color: activeFilterCount > 0
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    activeFilterCount > 0
                        ? 'Filter ($activeFilterCount)'
                        : 'Filter',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: activeFilterCount > 0
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      child: Column(
        children: [
          if (widget.isDesktop)
            Container(
              color: AppColors.surfaceSubtle,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: const Row(
                children: [
                  SizedBox(width: 240, child: _ColHead('PERSON')),
                  SizedBox(width: 16),
                  Expanded(child: _ColHead('CAPACITY')),
                  SizedBox(width: 16),
                  SizedBox(
                      width: 72,
                      child: _ColHead('OPEN', align: TextAlign.right)),
                  SizedBox(
                      width: 82,
                      child: _ColHead('OVERDUE', align: TextAlign.right)),
                  SizedBox(
                      width: 88,
                      child: _ColHead('COMPLETED', align: TextAlign.right)),
                  SizedBox(
                      width: 86,
                      child: _ColHead('TIME SPENT', align: TextAlign.right)),
                ],
              ),
            ),
          if (widget.isDesktop) const Divider(),
          if (filteredRows.isEmpty)
            const _EmptyNote('No team members match your search or filters.')
          else
            ...filteredRows.map((r) {
              final isLast = r == filteredRows.last;
              final level = levelFor(r);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: widget.isDesktop
                          ? Row(
                              children: [
                                SizedBox(
                                  width: 240,
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: AppColors.primarySoft,
                                        child: Text(
                                          r.member.initials,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              r.member.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                            Text(
                                              r.member.role,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: LinearProgressIndicator(
                                          value: (r.open / maxOpen)
                                              .clamp(0.0, 1.0),
                                          minHeight: 7,
                                          borderRadius:
                                              BorderRadius.circular(5),
                                          backgroundColor:
                                              AppColors.surfaceSubtle,
                                          color: level.fg,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      SizedBox(
                                        width: 84,
                                        child: _LegendPill(
                                          color: level.fg,
                                          bg: level.bg,
                                          label: level.label,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                SizedBox(
                                  width: 72,
                                  child: _ClickableNumber(
                                    text: '${r.open}',
                                    color: AppColors.primary,
                                    onTap: () => widget.onOpenTasksFiltered(
                                      assignee: r.member.name,
                                      openOnly: true,
                                      overdueOnly: false,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 82,
                                  child: _ClickableNumber(
                                    text: '${r.overdue}',
                                    color: r.overdue > 0
                                        ? AppColors.alertRed
                                        : AppColors.textMuted,
                                    onTap: r.overdue > 0
                                        ? () => widget.onOpenTasksFiltered(
                                              assignee: r.member.name,
                                              overdueOnly: true,
                                              openOnly: false,
                                            )
                                        : null,
                                  ),
                                ),
                                SizedBox(
                                  width: 88,
                                  child: _ClickableNumber(
                                    text: '${r.completed}',
                                    color: AppColors.emerald,
                                    onTap: () => widget.onOpenTasksFiltered(
                                      assignee: r.member.name,
                                      status: TaskStatus.done,
                                      overdueOnly: false,
                                      openOnly: false,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 86,
                                  child: Text(
                                    formatDurationHm(r.minutes),
                                    textAlign: TextAlign.right,
                                    style: AppTypography.tabular(
                                      const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor: AppColors.primarySoft,
                                      child: Text(
                                        r.member.initials,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${r.member.name} · ${r.member.role}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    _LegendPill(
                                      color: level.fg,
                                      bg: level.bg,
                                      label: level.label,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 14,
                                  runSpacing: 4,
                                  children: [
                                    Text('Open: ${r.open}',
                                        style: const TextStyle(fontSize: 12)),
                                    Text('Overdue: ${r.overdue}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: r.overdue > 0
                                              ? AppColors.alertRed
                                              : AppColors.textMuted,
                                          fontWeight: FontWeight.w600,
                                        )),
                                    Text('Done: ${r.completed}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.emerald)),
                                    Text('Time: ${formatDurationHm(r.minutes)}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary)),
                                  ],
                                ),
                              ],
                            ),
                    ),
                    if (!isLast) const Divider(),
                  ],
                );
              }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. PROJECTS TAB
  // ---------------------------------------------------------------------------
  Widget _buildProjectsTab() {
    return _ReportCard(
      title: 'Project Progress & Time',
      subtitle: 'Tap any number to open the filtered task list behind it',
      child: Column(
        children: [
          if (widget.isDesktop)
            Container(
              color: AppColors.surfaceSubtle,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: const Row(
                children: [
                  Expanded(flex: 4, child: _ColHead('PROJECT')),
                  Expanded(flex: 3, child: _ColHead('PROGRESS')),
                  SizedBox(
                      width: 70,
                      child: _ColHead('OPEN', align: TextAlign.right)),
                  SizedBox(
                      width: 82,
                      child: _ColHead('OVERDUE', align: TextAlign.right)),
                  SizedBox(
                      width: 76,
                      child: _ColHead('DONE', align: TextAlign.right)),
                  SizedBox(
                      width: 72,
                      child: _ColHead('TOTAL', align: TextAlign.right)),
                  SizedBox(
                      width: 88,
                      child: _ColHead('TOTAL TIME', align: TextAlign.right)),
                ],
              ),
            ),
          if (widget.isDesktop) const Divider(),
          ...widget.projects.map((p) {
            final isLast = p == widget.projects.last;
            final pTasks =
                widget.tasks.where((t) => t.projectId == p.id).toList();
            final open = pTasks.where((t) => t.isOpen).length;
            final overdue = pTasks.where((t) => t.isOverdue).length;
            final done =
                pTasks.where((t) => t.status == TaskStatus.done).length;
            final total = pTasks.length;
            final progress = total == 0 ? 0.0 : done / total;
            final totalMinutes =
                pTasks.fold<int>(0, (sum, t) => sum + t.elapsedMinutes);

            return Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: widget.isDesktop
                      ? Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: InkWell(
                                onTap: () => widget.onOpenProject(p),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.primarySoft,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        p.code,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            p.status.label,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: p.status.fgColor,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: LinearProgressIndicator(
                                      value: progress,
                                      minHeight: 6,
                                      borderRadius: BorderRadius.circular(5),
                                      backgroundColor: AppColors.surfaceSubtle,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 36,
                                    child: Text(
                                      '${(progress * 100).round()}%',
                                      textAlign: TextAlign.right,
                                      style: AppTypography.tabular(
                                        const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 70,
                              child: _ClickableNumber(
                                text: '$open',
                                color: AppColors.primary,
                                onTap: () => widget.onOpenTasksFiltered(
                                  projectCode: p.code,
                                  openOnly: true,
                                  overdueOnly: false,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 82,
                              child: _ClickableNumber(
                                text: '$overdue',
                                color: overdue > 0
                                    ? AppColors.alertRed
                                    : AppColors.textMuted,
                                onTap: overdue > 0
                                    ? () => widget.onOpenTasksFiltered(
                                          projectCode: p.code,
                                          overdueOnly: true,
                                          openOnly: false,
                                        )
                                    : null,
                              ),
                            ),
                            SizedBox(
                              width: 76,
                              child: _ClickableNumber(
                                text: '$done',
                                color: AppColors.emerald,
                                onTap: () => widget.onOpenTasksFiltered(
                                  projectCode: p.code,
                                  status: TaskStatus.done,
                                  overdueOnly: false,
                                  openOnly: false,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 72,
                              child: _ClickableNumber(
                                text: '$total',
                                color: AppColors.textPrimary,
                                onTap: () => widget.onOpenTasksFiltered(
                                  projectCode: p.code,
                                  overdueOnly: false,
                                  openOnly: false,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 88,
                              child: Text(
                                formatDurationHm(totalMinutes),
                                textAlign: TextAlign.right,
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${p.code} · ${p.name}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${(progress * 100).round()}%',
                                  style: AppTypography.tabular(
                                    const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: progress,
                              minHeight: 5,
                              borderRadius: BorderRadius.circular(5),
                              backgroundColor: AppColors.surfaceSubtle,
                              color: AppColors.primary,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 6,
                              children: [
                                _MiniTapStat(
                                  label: '$open open',
                                  color: AppColors.primary,
                                  onTap: () => widget.onOpenTasksFiltered(
                                    projectCode: p.code,
                                    openOnly: true,
                                    overdueOnly: false,
                                  ),
                                ),
                                _MiniTapStat(
                                  label: '$overdue overdue',
                                  color: overdue > 0
                                      ? AppColors.alertRed
                                      : AppColors.textMuted,
                                  onTap: overdue > 0
                                      ? () => widget.onOpenTasksFiltered(
                                            projectCode: p.code,
                                            overdueOnly: true,
                                            openOnly: false,
                                          )
                                      : null,
                                ),
                                _MiniTapStat(
                                  label: '$done done',
                                  color: AppColors.emerald,
                                  onTap: () => widget.onOpenTasksFiltered(
                                    projectCode: p.code,
                                    status: TaskStatus.done,
                                    overdueOnly: false,
                                    openOnly: false,
                                  ),
                                ),
                                Text(
                                  'Time: ${formatDurationHm(totalMinutes)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
                if (!isLast) const Divider(),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. SITE VISITS TAB
  // ---------------------------------------------------------------------------
  Widget _buildSiteVisitsTab() {
    final now = DateTime.now();
    final staleCutoff = now.subtract(const Duration(days: 7));

    // Sites not visited recently (no past visit or last past visit > 7 days ago)
    final staleSites = <_StaleSite>[];
    for (final site in widget.sites) {
      final pastVisits =
          site.visits.where((v) => !v.visitedAt.isAfter(now)).toList()
            ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      final lastVisit = pastVisits.isEmpty ? null : pastVisits.first.visitedAt;
      if (lastVisit == null || lastVisit.isBefore(staleCutoff)) {
        staleSites.add(_StaleSite(
          site: site,
          lastVisitedAt: lastVisit,
          daysSince:
              lastVisit == null ? null : now.difference(lastVisit).inDays,
        ));
      }
    }

    // Visits per site in period
    final perSite = widget.sites.map((site) {
      final visits = site.visits
          .where((v) => !v.visitedAt.isAfter(now) && _inPeriod(v.visitedAt))
          .toList()
        ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      final uniqueVisitors = <TeamMember>{
        for (final v in visits) ...v.visitors,
      }.toList();
      return _SiteVisitStat(
        site: site,
        count: visits.length,
        lastVisit: visits.isEmpty ? null : visits.first.visitedAt,
        visitors: uniqueVisitors,
      );
    }).toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    final maxSiteVisits = perSite.isEmpty
        ? 1
        : perSite
            .map((e) => e.count)
            .reduce((a, b) => a > b ? a : b)
            .clamp(1, 999);

    // Visits per person in period
    final perPerson = kWorkspaceMembers.map((m) {
      final count = _periodVisits
          .where((fv) => fv.visit.visitors.contains(m))
          .length;
      return _PersonVisitStat(member: m, count: count);
    }).toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    final maxPersonVisits = perPerson.isEmpty
        ? 1
        : perPerson
            .map((e) => e.count)
            .reduce((a, b) => a > b ? a : b)
            .clamp(1, 999);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sites not visited recently
        _ReportCard(
          title: 'Sites Not Visited Recently',
          subtitle: 'No completed visit in the last 7 days',
          child: staleSites.isEmpty
              ? const _EmptyNote(
                  'All sites have been visited within the last 7 days.')
              : Column(
                  children: staleSites.map((s) {
                    final isLast = s == staleSites.last;
                    return Column(
                      children: [
                        InkWell(
                          onTap: () => widget.onOpenSite(s.site),
                          hoverColor: AppColors.rowHover,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 11),
                            child: Row(
                              children: [
                                const Icon(Icons.location_off_outlined,
                                    size: 17, color: AppColors.amber),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.site.name,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${s.site.projectCode} · ${s.site.address ?? s.site.projectName}',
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
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: s.lastVisitedAt == null
                                        ? AppColors.alertRedTint
                                        : AppColors.amberTint,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    s.lastVisitedAt == null
                                        ? 'Never visited'
                                        : '${s.daysSince}d ago (${formatShortDate(s.lastVisitedAt!)})',
                                    style: AppTypography.tabular(
                                      TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: s.lastVisitedAt == null
                                            ? AppColors.alertRed
                                            : AppColors.amber,
                                      ),
                                    ),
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
        ),
        const SizedBox(height: 16),

        // Visits per site + Visits per person
        if (widget.isDesktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: _buildVisitsPerSiteCard(perSite, maxSiteVisits),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 4,
                child: _buildVisitsPerPersonCard(perPerson, maxPersonVisits),
              ),
            ],
          )
        else ...[
          _buildVisitsPerSiteCard(perSite, maxSiteVisits),
          const SizedBox(height: 16),
          _buildVisitsPerPersonCard(perPerson, maxPersonVisits),
        ],
      ],
    );
  }

  Widget _buildVisitsPerSiteCard(
      List<_SiteVisitStat> perSite, int maxSiteVisits) {
    return _ReportCard(
      title: 'Visits per Site',
      subtitle: _period.label,
      child: Column(
        children: perSite.map((s) {
          final isLast = s == perSite.last;
          return Column(
            children: [
              InkWell(
                onTap: () => widget.onOpenSite(s.site),
                hoverColor: AppColors.rowHover,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.site.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              s.lastVisit != null
                                  ? '${s.site.projectCode} · Last: ${formatShortDate(s.lastVisit!)}'
                                  : '${s.site.projectCode} · No visits in period',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (s.visitors.isNotEmpty) ...[
                        AvatarStack(
                          members: s.visitors,
                          maxVisible: 4,
                          radius: 9.5,
                        ),
                        const SizedBox(width: 10),
                      ],
                      SizedBox(
                        width: 72,
                        child: LinearProgressIndicator(
                          value: (s.count / maxSiteVisits).clamp(0.0, 1.0),
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(5),
                          backgroundColor: AppColors.surfaceSubtle,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 24,
                        child: Text(
                          '${s.count}',
                          textAlign: TextAlign.right,
                          style: AppTypography.tabular(
                            const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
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
    );
  }

  Widget _buildVisitsPerPersonCard(
      List<_PersonVisitStat> perPerson, int maxPersonVisits) {
    return _ReportCard(
      title: 'Visits per Person',
      subtitle: _period.label,
      child: Column(
        children: perPerson.map((p) {
          final isLast = p == perPerson.last;
          return Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: AppColors.primarySoft,
                      child: Text(
                        p.member.initials,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.member.name,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            p.member.role,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: LinearProgressIndicator(
                        value: (p.count / maxPersonVisits).clamp(0.0, 1.0),
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(5),
                        backgroundColor: AppColors.surfaceSubtle,
                        color: AppColors.cyanBlue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${p.count}',
                        textAlign: TextAlign.right,
                        style: AppTypography.tabular(
                          const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!isLast) const Divider(),
            ],
          );
        }).toList(),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Helper models & small UI pieces
// -----------------------------------------------------------------------------
class _FlatVisit {
  const _FlatVisit({required this.site, required this.visit});
  final ProjectSite site;
  final SiteVisit visit;
}

class _ProjectHealth {
  const _ProjectHealth({
    required this.project,
    required this.total,
    required this.done,
    required this.overdue,
    required this.progress,
  });

  final ProjectItem project;
  final int total;
  final int done;
  final int overdue;
  final double progress;
}

class _PersonWorkload {
  const _PersonWorkload({
    required this.member,
    required this.open,
    required this.overdue,
    required this.completed,
    required this.minutes,
  });

  final TeamMember member;
  final int open;
  final int overdue;
  final int completed;
  final int minutes;
}

enum _LoadLevel {
  overloaded('Overloaded', AppColors.alertRed, AppColors.alertRedTint),
  balanced('Balanced', AppColors.primary, AppColors.primarySoft),
  hasRoom('Has room', AppColors.emerald, AppColors.emeraldTint);

  const _LoadLevel(this.label, this.fg, this.bg);
  final String label;
  final Color fg;
  final Color bg;
}

class _StaleSite {
  const _StaleSite({
    required this.site,
    required this.lastVisitedAt,
    required this.daysSince,
  });

  final ProjectSite site;
  final DateTime? lastVisitedAt;
  final int? daysSince;
}

class _SiteVisitStat {
  const _SiteVisitStat({
    required this.site,
    required this.count,
    required this.lastVisit,
    required this.visitors,
  });

  final ProjectSite site;
  final int count;
  final DateTime? lastVisit;
  final List<TeamMember> visitors;
}

class _PersonVisitStat {
  const _PersonVisitStat({required this.member, required this.count});
  final TeamMember member;
  final int count;
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          const Divider(),
          child,
        ],
      ),
    );
  }
}

class _ReportKpiCard extends StatelessWidget {
  const _ReportKpiCard({
    required this.label,
    required this.value,
    required this.subtext,
    required this.accent,
    required this.tint,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final String subtext;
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
        hoverColor: AppColors.rowHover,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(icon, size: 16, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: AppTypography.tabular(
                  TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: accent,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtext,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColHead extends StatelessWidget {
  const _ColHead(this.text, {this.align = TextAlign.left});
  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: align,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
        color: AppColors.textMuted,
      ),
    );
  }
}

class _ClickableNumber extends StatelessWidget {
  const _ClickableNumber({
    required this.text,
    required this.color,
    this.onTap,
  });

  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Text(
        text,
        textAlign: TextAlign.right,
        style: AppTypography.tabular(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
            decoration:
                onTap != null ? TextDecoration.underline : TextDecoration.none,
            decorationColor: color.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
    if (onTap == null) return child;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: child,
    );
  }
}

class _MiniTapStat extends StatelessWidget {
  const _MiniTapStat({
    required this.label,
    required this.color,
    this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: AppTypography.tabular(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
          decoration:
              onTap != null ? TextDecoration.underline : TextDecoration.none,
        ),
      ),
    );
    if (onTap == null) return text;
    return InkWell(onTap: onTap, child: text);
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({
    required this.color,
    required this.bg,
    required this.label,
  });

  final Color color;
  final Color bg;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
