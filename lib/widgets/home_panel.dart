import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';
import 'tasks_table_panel.dart';

enum HomeDashboardPreset {
  summary('Summary (Default)', Icons.donut_large_rounded),
  actionView('My Action View', Icons.checklist_rounded);

  const HomeDashboardPreset(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _SummaryWidgetConfig {
  const _SummaryWidgetConfig({
    this.showKpis = true,
    this.showStatusOverview = true,
    this.showRecentActivity = true,
    this.showPriorityBreakdown = true,
    this.showTypesOfWork = true,
  });

  final bool showKpis;
  final bool showStatusOverview;
  final bool showRecentActivity;
  final bool showPriorityBreakdown;
  final bool showTypesOfWork;

  _SummaryWidgetConfig copyWith({
    bool? showKpis,
    bool? showStatusOverview,
    bool? showRecentActivity,
    bool? showPriorityBreakdown,
    bool? showTypesOfWork,
  }) {
    return _SummaryWidgetConfig(
      showKpis: showKpis ?? this.showKpis,
      showStatusOverview: showStatusOverview ?? this.showStatusOverview,
      showRecentActivity: showRecentActivity ?? this.showRecentActivity,
      showPriorityBreakdown:
          showPriorityBreakdown ?? this.showPriorityBreakdown,
      showTypesOfWork: showTypesOfWork ?? this.showTypesOfWork,
    );
  }
}

/// Home page with a default Jira-style Summary Dashboard (KPIs, Status Donut,
/// Recent Activity, Priority Breakdown, Types of Work), plus a Dashboard
/// Switcher (`Summary (Default)` / `My Action View`) and Customize toggle.
class HomePanel extends StatefulWidget {
  const HomePanel({
    super.key,
    required this.currentUser,
    required this.currentRole,
    required this.projects,
    required this.sites,
    required this.tasks,
    required this.isDesktop,
    required this.onOpenTask,
    required this.onOpenSite,
    required this.onOpenTasksFiltered,
    required this.onAddVisit,
  });

  final TeamMember currentUser;
  final OrgRole currentRole;
  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final bool isDesktop;
  final ValueChanged<WorkTask> onOpenTask;
  final ValueChanged<ProjectSite> onOpenSite;
  final void Function({
    String? projectCode,
    TaskStatus? status,
    bool overdueOnly,
    bool openOnly,
    String? assignee,
  }) onOpenTasksFiltered;
  final void Function(
    ProjectSite site, {
    required DateTime visitedAt,
    required String purpose,
    String? notes,
    required List<TeamMember> visitors,
  }) onAddVisit;

  @override
  State<HomePanel> createState() => _HomePanelState();
}

class _HomePanelState extends State<HomePanel> {
  HomeDashboardPreset _preset = HomeDashboardPreset.summary;
  _SummaryWidgetConfig _config = const _SummaryWidgetConfig();
  String _projectFilter = 'ALL';
  int _windowDays = 7;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isMyTask(WorkTask t) =>
      t.assignee == widget.currentUser.name ||
      t.collaborators.contains(widget.currentUser);

  List<WorkTask> get _filteredTasks {
    if (_projectFilter == 'ALL') return widget.tasks;
    return widget.tasks.where((t) => t.projectCode == _projectFilter).toList();
  }

  List<ProjectSite> get _filteredSites {
    if (_projectFilter == 'ALL') return widget.sites;
    return widget.sites.where((s) => s.projectCode == _projectFilter).toList();
  }

  Future<void> _showFilterDialog() async {
    var tempProj = _projectFilter;
    var tempDays = _windowDays;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Filter Dashboard'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: widget.projects.any((p) => p.code == tempProj)
                      ? tempProj
                      : 'ALL',
                  decoration: const InputDecoration(labelText: 'Project'),
                  items: [
                    const DropdownMenuItem(
                        value: 'ALL', child: Text('All Projects')),
                    ...widget.projects.map(
                      (p) => DropdownMenuItem(
                        value: p.code,
                        child: Text('${p.code} · ${p.name}',
                            overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => tempProj = v);
                  },
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: tempDays,
                  decoration: const InputDecoration(labelText: 'Time Window'),
                  items: const [
                    DropdownMenuItem(value: 7, child: Text('Last / Next 7 days')),
                    DropdownMenuItem(
                        value: 14, child: Text('Last / Next 14 days')),
                    DropdownMenuItem(
                        value: 30, child: Text('Last / Next 30 days')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => tempDays = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() {
                  _projectFilter = 'ALL';
                  _windowDays = 7;
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Reset'),
            ),
            FilledButton(
              onPressed: () {
                setState(() {
                  _projectFilter = tempProj;
                  _windowDays = tempDays;
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCustomizeDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void update(_SummaryWidgetConfig next) {
            setState(() => _config = next);
            setDialogState(() {});
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
            title: const Text('Customize Dashboard'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('KPI Summary Cards'),
                    value: _config.showKpis,
                    onChanged: (v) => update(_config.copyWith(showKpis: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Status Overview (Donut)'),
                    value: _config.showStatusOverview,
                    onChanged: (v) =>
                        update(_config.copyWith(showStatusOverview: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Recent Activity'),
                    value: _config.showRecentActivity,
                    onChanged: (v) =>
                        update(_config.copyWith(showRecentActivity: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Priority Breakdown'),
                    value: _config.showPriorityBreakdown,
                    onChanged: (v) =>
                        update(_config.copyWith(showPriorityBreakdown: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Types of Work'),
                    value: _config.showTypesOfWork,
                    onChanged: (v) =>
                        update(_config.copyWith(showTypesOfWork: v)),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => update(const _SummaryWidgetConfig()),
                child: const Text('Reset Default'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showQuickAddVisitDialog(BuildContext context) async {
    if (widget.sites.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a site first to log a visit.')),
      );
      return;
    }

    var selectedSite = widget.sites.first;
    final purposeCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var visitedAt = DateTime.now().add(const Duration(hours: 2));
    final visitors = <TeamMember>{
      widget.currentUser,
      ...selectedSite.assignedPeople.take(2),
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Add Site Visit'),
          content: SizedBox(
            width: 450,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedSite.id,
                    decoration: const InputDecoration(labelText: 'Site *'),
                    items: widget.sites
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(
                              '${s.name} (${s.projectCode})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      final next = widget.sites.firstWhere((s) => s.id == id);
                      setDialogState(() => selectedSite = next);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: purposeCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Visit Purpose *',
                      hintText: 'e.g. Sensor calibration & client sign-off',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: visitedAt,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2032),
                            );
                            if (d == null) return;
                            setDialogState(() {
                              visitedAt = DateTime(d.year, d.month, d.day,
                                  visitedAt.hour, visitedAt.minute);
                            });
                          },
                          icon: const Icon(Icons.calendar_today_outlined,
                              size: 16),
                          label: Text(formatDateWithYear(visitedAt)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final t = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay.fromDateTime(visitedAt),
                            );
                            if (t == null) return;
                            setDialogState(() {
                              visitedAt = DateTime(
                                  visitedAt.year,
                                  visitedAt.month,
                                  visitedAt.day,
                                  t.hour,
                                  t.minute);
                            });
                          },
                          icon:
                              const Icon(Icons.access_time_rounded, size: 16),
                          label: Text(formatTimeHm(visitedAt)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      hintText: 'Key items to verify on site...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Visitors',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: kWorkspaceMembers.map((m) {
                      final selected = visitors.contains(m);
                      return FilterChip(
                        label: Text(m.name),
                        selected: selected,
                        onSelected: (v) {
                          setDialogState(() {
                            if (v) {
                              visitors.add(m);
                            } else {
                              visitors.remove(m);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (purposeCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Add Visit'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      widget.onAddVisit(
        selectedSite,
        visitedAt: visitedAt,
        purpose: purposeCtrl.text.trim(),
        notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
        visitors: visitors.isEmpty ? [widget.currentUser] : visitors.toList(),
      );
    }
    purposeCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(widget.isDesktop ? 24 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: compact 1-row icon-only on Mobile; full controls on Desktop
              if (!widget.isDesktop)
                Row(
                  children: [
                    Tooltip(
                      message: 'Filter',
                      child: InkWell(
                        onTap: _showFilterDialog,
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _projectFilter != 'ALL'
                                ? AppColors.primarySoft
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: _projectFilter != 'ALL'
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          child: Icon(
                            Icons.filter_list_rounded,
                            size: 18,
                            color: _projectFilter != 'ALL'
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (_projectFilter != 'ALL') ...[
                      const SizedBox(width: 8),
                      InputChip(
                        label: Text(_projectFilter),
                        onDeleted: () =>
                            setState(() => _projectFilter = 'ALL'),
                        backgroundColor: AppColors.primarySoft,
                        labelStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Tooltip(
                      message: 'Customize dashboard',
                      child: InkWell(
                        onTap: _showCustomizeDialog,
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Icon(
                            Icons.dashboard_customize_outlined,
                            size: 18,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Add visit',
                      child: InkWell(
                        onTap: () => _showQuickAddVisitDialog(context),
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: const Icon(
                            Icons.add_location_alt_outlined,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _showFilterDialog,
                          icon:
                              const Icon(Icons.filter_list_rounded, size: 16),
                          label: Text(
                            _projectFilter == 'ALL'
                                ? 'Filter'
                                : 'Filter: $_projectFilter',
                          ),
                        ),
                        if (_projectFilter != 'ALL')
                          InputChip(
                            label: Text('Project: $_projectFilter'),
                            onDeleted: () =>
                                setState(() => _projectFilter = 'ALL'),
                            backgroundColor: AppColors.primarySoft,
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Dashboard Switcher (like monitoring app)
                        PopupMenuButton<HomeDashboardPreset>(
                          tooltip: _preset.label,
                          onSelected: (p) => setState(() => _preset = p),
                          itemBuilder: (_) => HomeDashboardPreset.values
                              .map(
                                (p) => PopupMenuItem(
                                  value: p,
                                  child: Row(
                                    children: [
                                      Icon(
                                        p.icon,
                                        size: 16,
                                        color: _preset == p
                                            ? AppColors.primary
                                            : AppColors.textSecondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _preset == p ? '✓ ${p.label}' : p.label,
                                        style: TextStyle(
                                          fontWeight: _preset == p
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Icon(_preset.icon,
                                size: 18, color: AppColors.primary),
                          ),
                        ),
                        if (_preset == HomeDashboardPreset.summary)
                          Tooltip(
                            message: 'Customize',
                            child: InkWell(
                              onTap: _showCustomizeDialog,
                              borderRadius: BorderRadius.circular(5),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: const Icon(
                                  Icons.dashboard_customize_outlined,
                                  size: 18,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        Tooltip(
                          message: 'Add Visit',
                          child: InkWell(
                            onTap: () => _showQuickAddVisitDialog(context),
                            borderRadius: BorderRadius.circular(5),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Icon(
                                Icons.add_location_alt_outlined,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              const SizedBox(height: 18),

              if (_preset == HomeDashboardPreset.summary)
                _buildSummaryDashboard()
              else
                _buildActionDashboard(context),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DEFAULT DASHBOARD: JIRA-STYLE SUMMARY
  // ---------------------------------------------------------------------------
  Widget _buildSummaryDashboard() {
    final tasks = _filteredTasks;
    final sites = _filteredSites;
    final now = DateTime.now();
    final pastCutoff = now.subtract(Duration(days: _windowDays));
    final futureCutoff = now.add(Duration(days: _windowDays));

    final completedRecent = tasks
        .where((t) =>
            t.status == TaskStatus.done && !t.updatedAt.isBefore(pastCutoff))
        .length;
    final updatedRecent =
        tasks.where((t) => !t.updatedAt.isBefore(pastCutoff)).length;
    final createdRecent =
        tasks.where((t) => !t.createdAt.isBefore(pastCutoff)).length;
    final dueSoon = tasks
        .where((t) =>
            t.isOpen &&
            !t.dueDate.isBefore(DateTime(now.year, now.month, now.day)) &&
            !t.dueDate.isAfter(futureCutoff))
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_config.showKpis) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 780 ? 4 : 2;
              const gap = 14.0;
              final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
              final cards = [
                _SummaryStatCard(
                  icon: Icons.check_circle_outline_rounded,
                  title: '$completedRecent completed',
                  subtitle: 'in the last $_windowDays days',
                  onTap: () => widget.onOpenTasksFiltered(
                    projectCode:
                        _projectFilter == 'ALL' ? null : _projectFilter,
                    status: TaskStatus.done,
                    overdueOnly: false,
                    openOnly: false,
                  ),
                ),
                _SummaryStatCard(
                  icon: Icons.edit_note_rounded,
                  title: '$updatedRecent updated',
                  subtitle: 'in the last $_windowDays days',
                  onTap: () => widget.onOpenTasksFiltered(
                    projectCode:
                        _projectFilter == 'ALL' ? null : _projectFilter,
                    overdueOnly: false,
                    openOnly: false,
                  ),
                ),
                _SummaryStatCard(
                  icon: Icons.add_box_outlined,
                  title: '$createdRecent created',
                  subtitle: 'in the last $_windowDays days',
                  onTap: () => widget.onOpenTasksFiltered(
                    projectCode:
                        _projectFilter == 'ALL' ? null : _projectFilter,
                    overdueOnly: false,
                    openOnly: false,
                  ),
                ),
                _SummaryStatCard(
                  icon: Icons.calendar_today_outlined,
                  title: '$dueSoon due soon',
                  subtitle: 'in the next $_windowDays days',
                  onTap: () => widget.onOpenTasksFiltered(
                    projectCode:
                        _projectFilter == 'ALL' ? null : _projectFilter,
                    overdueOnly: false,
                    openOnly: true,
                  ),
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
          const SizedBox(height: 16),
        ],

        // Row 2: Status Overview (Donut) + Recent Activity
        if (_config.showStatusOverview || _config.showRecentActivity) ...[
          if (widget.isDesktop &&
              _config.showStatusOverview &&
              _config.showRecentActivity)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildStatusOverviewCard(tasks)),
                const SizedBox(width: 16),
                Expanded(child: _buildRecentActivityCard(tasks, sites)),
              ],
            )
          else ...[
            if (_config.showStatusOverview) _buildStatusOverviewCard(tasks),
            if (_config.showStatusOverview && _config.showRecentActivity)
              const SizedBox(height: 16),
            if (_config.showRecentActivity)
              _buildRecentActivityCard(tasks, sites),
          ],
          const SizedBox(height: 16),
        ],

        // Row 3: Priority Breakdown (Bar Chart) + Types of Work
        if (_config.showPriorityBreakdown || _config.showTypesOfWork) ...[
          if (widget.isDesktop &&
              _config.showPriorityBreakdown &&
              _config.showTypesOfWork)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildPriorityBreakdownCard(tasks)),
                const SizedBox(width: 16),
                Expanded(child: _buildTypesOfWorkCard(tasks, sites)),
              ],
            )
          else ...[
            if (_config.showPriorityBreakdown)
              _buildPriorityBreakdownCard(tasks),
            if (_config.showPriorityBreakdown && _config.showTypesOfWork)
              const SizedBox(height: 16),
            if (_config.showTypesOfWork) _buildTypesOfWorkCard(tasks, sites),
          ],
        ],
      ],
    );
  }

  Widget _buildStatusOverviewCard(List<WorkTask> tasks) {
    final segments = [
      _DonutSegment(
        label: 'To Do',
        count: tasks.where((t) => t.status == TaskStatus.todo).length,
        color: const Color(0xFF7CB342),
        status: TaskStatus.todo,
      ),
      _DonutSegment(
        label: 'In Progress',
        count: tasks.where((t) => t.status == TaskStatus.inProgress).length,
        color: const Color(0xFF5C9CE6),
        status: TaskStatus.inProgress,
      ),
      _DonutSegment(
        label: 'Blocked',
        count: tasks.where((t) => t.status == TaskStatus.blocked).length,
        color: AppColors.alertRed,
        status: TaskStatus.blocked,
      ),
      _DonutSegment(
        label: 'In Review',
        count: tasks.where((t) => t.status == TaskStatus.inReview).length,
        color: AppColors.amber,
        status: TaskStatus.inReview,
      ),
      _DonutSegment(
        label: 'Done',
        count: tasks.where((t) => t.status == TaskStatus.done).length,
        color: AppColors.emerald,
        status: TaskStatus.done,
      ),
    ];

    return _SummaryCardShell(
      title: 'Status overview',
      subtitle: 'Get a snapshot of the status of your work items.',
      linkLabel: 'View all work items',
      onLinkTap: () => widget.onOpenTasksFiltered(
        projectCode: _projectFilter == 'ALL' ? null : _projectFilter,
        overdueOnly: false,
        openOnly: false,
      ),
      height: 310,
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: Center(
              child: SizedBox(
                width: 190,
                height: 190,
                child: CustomPaint(
                  painter: _DonutChartPainter(
                    segments: segments,
                    total: tasks.length,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${tasks.length}',
                          style: AppTypography.tabular(
                            const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              height: 1.1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Total work items',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: segments
                  .where((s) => s.count > 0 || s.status == TaskStatus.todo || s.status == TaskStatus.inProgress)
                  .map(
                    (s) => InkWell(
                      onTap: () => widget.onOpenTasksFiltered(
                        projectCode:
                            _projectFilter == 'ALL' ? null : _projectFilter,
                        status: s.status,
                        overdueOnly: false,
                        openOnly: false,
                      ),
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 5, horizontal: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: s.color,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${s.label}: ${s.count}',
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivityCard(
      List<WorkTask> tasks, List<ProjectSite> sites) {
    final activities = <_ActivityEntry>[];

    for (final t in tasks) {
      activities.add(_ActivityEntry(
        actor: t.assignedBy ?? t.assignee,
        verb: 'updated',
        code: t.code,
        title: t.title,
        statusLabel: t.status.label.toUpperCase(),
        timestamp: t.updatedAt,
        task: t,
      ));
      for (final c in t.comments.take(1)) {
        activities.add(_ActivityEntry(
          actor: c.authorName,
          verb: 'commented on',
          code: t.code,
          title: t.title,
          statusLabel: t.status.label.toUpperCase(),
          quote: commentPlainText(c),
          timestamp: c.createdAt,
          task: t,
        ));
      }
    }

    for (final s in sites) {
      for (final v in s.visits.take(2)) {
        activities.add(_ActivityEntry(
          actor: v.loggedBy,
          verb: 'logged visit at',
          code: s.projectCode,
          title: s.name,
          statusLabel: 'VISIT',
          quote: v.purpose,
          timestamp: v.visitedAt,
          site: s,
        ));
      }
    }

    activities.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final recent = activities.take(10).toList();

    return _SummaryCardShell(
      title: 'Recent activity',
      subtitle: 'Stay up to date with what\'s happening across the workspace.',
      height: 310,
      child: recent.isEmpty
          ? const Center(
              child: Text(
                'No recent activity yet.',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
            )
          : ListView.separated(
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final a = recent[index];
                final parts = a.actor.trim().split(RegExp(r'\s+'));
                final initials = parts.length >= 2
                    ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
                    : (a.actor.length >= 2
                        ? a.actor.substring(0, 2).toUpperCase()
                        : 'U');
                return InkWell(
                  onTap: () {
                    if (a.task != null) {
                      widget.onOpenTask(a.task!);
                    } else if (a.site != null) {
                      widget.onOpenSite(a.site!);
                    }
                  },
                  borderRadius: BorderRadius.circular(5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.primarySoft,
                        child: Text(
                          initials,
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
                            Wrap(
                              spacing: 5,
                              runSpacing: 3,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  a.actor,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary,
                                  ),
                                ),
                                Text(
                                  a.verb,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  '${a.code}: ${a.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Text(
                                    a.statusLabel,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatCommentTimestamp(a.timestamp),
                              style: AppTypography.tabular(
                                const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                            if (a.quote != null && a.quote!.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  a.quote!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildPriorityBreakdownCard(List<WorkTask> tasks) {
    final counts = {
      TaskPriority.urgent:
          tasks.where((t) => t.priority == TaskPriority.urgent).length,
      TaskPriority.high:
          tasks.where((t) => t.priority == TaskPriority.high).length,
      TaskPriority.medium:
          tasks.where((t) => t.priority == TaskPriority.medium).length,
      TaskPriority.low:
          tasks.where((t) => t.priority == TaskPriority.low).length,
    };
    final maxCount =
        counts.values.fold<int>(1, (m, v) => v > m ? v : m);

    return _SummaryCardShell(
      title: 'Priority breakdown',
      subtitle: 'Get a holistic view of how work is being prioritized.',
      height: 260,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: counts.entries.map((e) {
            final ratio = (e.value / maxCount).clamp(0.0, 1.0);
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${e.value}',
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: ratio == 0 ? 0.03 : ratio,
                          child: Container(
                            width: 42,
                            decoration: BoxDecoration(
                              color: e.key.color.withValues(alpha: 0.85),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      e.key.label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildTypesOfWorkCard(
      List<WorkTask> tasks, List<ProjectSite> sites) {
    final siteTasksCount = tasks.where((t) => t.isSiteTask).length;
    final inHouseCount = tasks.where((t) => !t.isSiteTask && t.parentTaskId == null).length;
    final subtaskCount = tasks.where((t) => t.parentTaskId != null).length;
    final total = tasks.isEmpty ? 1 : tasks.length;

    final rows = [
      (
        icon: Icons.location_on_outlined,
        color: AppColors.emerald,
        label: 'Site Task',
        count: siteTasksCount,
        pct: siteTasksCount / total,
      ),
      (
        icon: Icons.check_box_outlined,
        color: AppColors.primary,
        label: 'In-house Task',
        count: inHouseCount,
        pct: inHouseCount / total,
      ),
      (
        icon: Icons.subdirectory_arrow_right_rounded,
        color: AppColors.cyanBlue,
        label: 'Subtask',
        count: subtaskCount,
        pct: subtaskCount / total,
      ),
    ];

    return _SummaryCardShell(
      title: 'Types of work',
      subtitle: 'Get a breakdown of work items by their types.',
      linkLabel: 'View all items',
      onLinkTap: () => widget.onOpenTasksFiltered(
        projectCode: _projectFilter == 'ALL' ? null : _projectFilter,
        overdueOnly: false,
        openOnly: false,
      ),
      height: 260,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              SizedBox(
                width: 130,
                child: Text(
                  'Type',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  'Distribution',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...rows.map((r) {
            final pctText = '${(r.pct * 100).round()}%';
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: Row(
                      children: [
                        Icon(r.icon, size: 15, color: r.color),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            r.label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 24,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppColors.border),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: r.pct.clamp(0.0, 1.0),
                          child: Container(
                            height: 24,
                            decoration: BoxDecoration(
                              color: const Color(0xFF7A869A),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '$pctText (${r.count})',
                            style: AppTypography.tabular(
                              TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: r.pct > 0.25
                                    ? Colors.white
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ALTERNATE DASHBOARD: MY ACTION VIEW
  // ---------------------------------------------------------------------------
  Widget _buildActionDashboard(BuildContext context) {
    final tasks = _filteredTasks;
    final sites = _filteredSites;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);

    final dueTasks = tasks
        .where((t) => _isMyTask(t) && t.isOpen && (t.isOverdue || t.isDueToday))
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final upcomingVisits = <_SiteVisitEntry>[];
    for (final s in sites) {
      for (final v in s.visits) {
        if (!v.visitedAt.isBefore(startOfToday)) {
          upcomingVisits.add(_SiteVisitEntry(site: s, visit: v));
        }
      }
    }
    upcomingVisits
        .sort((a, b) => a.visit.visitedAt.compareTo(b.visit.visitedAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SummaryCardShell(
          title: 'My Tasks — Overdue & Due Today (${dueTasks.length})',
          subtitle: 'Focus items needing attention right now.',
          linkLabel: 'All my tasks →',
          onLinkTap: () => widget.onOpenTasksFiltered(
            assignee: widget.currentUser.name,
            openOnly: true,
            overdueOnly: false,
          ),
          child: dueTasks.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No overdue or due-today tasks. You are caught up.',
                    style:
                        TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                )
              : Column(
                  children: dueTasks.take(10).map((t) {
                    return InkWell(
                      onTap: () => widget.onOpenTask(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 74,
                              child: Text(
                                t.code,
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                t.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            JiraStatusLozenge(status: t.status),
                            const SizedBox(width: 8),
                            Text(
                              t.isOverdue
                                  ? 'Overdue · ${formatShortDate(t.dueDate)}'
                                  : 'Due Today',
                              style: AppTypography.tabular(
                                TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: t.isOverdue
                                      ? AppColors.alertRed
                                      : AppColors.amber,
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
        const SizedBox(height: 16),
        _SummaryCardShell(
          title: 'Upcoming Site Visits (${upcomingVisits.length})',
          subtitle: 'Scheduled field visits starting today.',
          child: upcomingVisits.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No upcoming site visits scheduled.',
                    style:
                        TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                )
              : Column(
                  children: upcomingVisits.take(8).map((entry) {
                    final isToday = _isSameDay(entry.visit.visitedAt, now);
                    return InkWell(
                      onTap: () => widget.onOpenSite(entry.site),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: isToday
                                    ? AppColors.emeraldTint
                                    : AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                isToday
                                    ? 'TODAY ${formatTimeHm(entry.visit.visitedAt)}'
                                    : formatShortDate(entry.visit.visitedAt),
                                style: AppTypography.tabular(
                                  TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isToday
                                        ? AppColors.emerald
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${entry.site.name} — ${entry.visit.purpose}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            AvatarStack(
                              members: entry.visit.visitors,
                              maxVisible: 3,
                              radius: 10,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppColors.border),
                ),
                child: Icon(icon, size: 19, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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

class _SummaryCardShell extends StatelessWidget {
  const _SummaryCardShell({
    required this.title,
    required this.subtitle,
    required this.child,
    this.linkLabel,
    this.onLinkTap,
    this.height,
  });

  final String title;
  final String subtitle;
  final String? linkLabel;
  final VoidCallback? onLinkTap;
  final double? height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 6,
            children: [
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              if (linkLabel != null && onLinkTap != null)
                InkWell(
                  onTap: onLinkTap,
                  child: Text(
                    linkLabel!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (height != null) Expanded(child: child) else child,
        ],
      ),
    );
  }
}

class _DonutSegment {
  const _DonutSegment({
    required this.label,
    required this.count,
    required this.color,
    required this.status,
  });

  final String label;
  final int count;
  final Color color;
  final TaskStatus status;
}

class _DonutChartPainter extends CustomPainter {
  const _DonutChartPainter({required this.segments, required this.total});

  final List<_DonutSegment> segments;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = 26.0;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final bgPaint = Paint()
      ..color = AppColors.surfaceSubtle
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, bgPaint);

    if (total <= 0) return;

    var startAngle = -math.pi / 2;
    for (final seg in segments) {
      if (seg.count <= 0) continue;
      final sweep = (seg.count / total) * 2 * math.pi;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle, sweep - 0.02, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.total != total || oldDelegate.segments != segments;
}

class _ActivityEntry {
  const _ActivityEntry({
    required this.actor,
    required this.verb,
    required this.code,
    required this.title,
    required this.statusLabel,
    required this.timestamp,
    this.quote,
    this.task,
    this.site,
  });

  final String actor;
  final String verb;
  final String code;
  final String title;
  final String statusLabel;
  final DateTime timestamp;
  final String? quote;
  final WorkTask? task;
  final ProjectSite? site;
}

class _SiteVisitEntry {
  const _SiteVisitEntry({required this.site, required this.visit});
  final ProjectSite site;
  final SiteVisit visit;
}
