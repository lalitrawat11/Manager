import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'tasks_kanban_board.dart';

enum TaskViewMode { board, list }

enum TaskSortColumn { code, title, assignee, status, elapsed, dueDate }

/// Unified Linear + Atlassian Jira Tasks Workspace:
/// - Default view: Kanban Board (drag-and-drop across status columns)
/// - One-click toggle between Board & List views + Linear-style Display options popover
/// - Clicking any card or row opens the full dedicated Task Detail Page
class TasksTablePanel extends StatefulWidget {
  const TasksTablePanel({
    super.key,
    required this.tasks,
    required this.projects,
    required this.sites,
    required this.selectedTaskId,
    required this.statusFilter,
    required this.onStatusFilterChanged,
    required this.onSelectTask,
    required this.onUpdateTaskStatus,
    required this.onCreateTask,
    this.lockedProjectCode,
    this.projectFilter,
    this.onProjectFilterChanged,
    this.overdueOnly = false,
    this.onOverdueOnlyChanged,
    this.openOnly = false,
    this.onOpenOnlyChanged,
    this.assigneeFilter,
    this.onAssigneeFilterChanged,
    this.padding = EdgeInsets.zero,
  });

  final List<WorkTask> tasks;
  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final String? selectedTaskId;
  final TaskStatus? statusFilter;
  final ValueChanged<TaskStatus?> onStatusFilterChanged;
  final ValueChanged<WorkTask> onSelectTask;
  final void Function(WorkTask task, TaskStatus newStatus) onUpdateTaskStatus;
  final void Function({
    required String title,
    required String projectCode,
    required String assignee,
    required TaskPriority priority,
    required TaskStatus status,
    String? siteId,
    String? parentTaskId,
    DateTime? startDate,
    DateTime? dueDate,
  }) onCreateTask;
  final String? lockedProjectCode;
  final String? projectFilter;
  final ValueChanged<String?>? onProjectFilterChanged;
  final bool overdueOnly;
  final ValueChanged<bool>? onOverdueOnlyChanged;
  final bool openOnly;
  final ValueChanged<bool>? onOpenOnlyChanged;
  final String? assigneeFilter;
  final ValueChanged<String?>? onAssigneeFilterChanged;
  final EdgeInsetsGeometry padding;

  @override
  State<TasksTablePanel> createState() => _TasksTablePanelState();
}

class _TasksTablePanelState extends State<TasksTablePanel> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _pageScrollCtrl = ScrollController();
  TaskViewMode _viewMode = TaskViewMode.board;
  BoardDisplayOptions _displayOptions = const BoardDisplayOptions();

  String _searchQuery = '';
  String _projectFilter = 'ALL';
  TaskSortColumn _sortColumn = TaskSortColumn.dueDate;
  bool _sortAsc = true;

  @override
  void initState() {
    super.initState();
    if (widget.projectFilter != null) {
      _projectFilter = widget.projectFilter!;
    }
  }

  @override
  void didUpdateWidget(covariant TasksTablePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.projectFilter != oldWidget.projectFilter) {
      _projectFilter = widget.projectFilter ?? 'ALL';
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _pageScrollCtrl.dispose();
    super.dispose();
  }

  List<WorkTask> _filteredAndSorted() {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = widget.tasks.where((t) {
      if (widget.statusFilter != null && t.status != widget.statusFilter) {
        return false;
      }
      if (widget.overdueOnly && !t.isOverdue) {
        return false;
      }
      if (widget.openOnly && t.status == TaskStatus.done) {
        return false;
      }
      if (widget.assigneeFilter != null &&
          t.assignee != widget.assigneeFilter &&
          !t.collaborators.any((m) => m.name == widget.assigneeFilter)) {
        return false;
      }
      if (_projectFilter != 'ALL' && t.projectCode != _projectFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.code.toLowerCase().contains(q) ||
          t.title.toLowerCase().contains(q) ||
          t.assignee.toLowerCase().contains(q) ||
          t.projectName.toLowerCase().contains(q);
    }).toList();

    filtered.sort((a, b) {
      final cmp = switch (_sortColumn) {
        TaskSortColumn.code => a.code.compareTo(b.code),
        TaskSortColumn.title => a.title.compareTo(b.title),
        TaskSortColumn.assignee => a.assignee.compareTo(b.assignee),
        TaskSortColumn.status => a.status.index.compareTo(b.status.index),
        TaskSortColumn.elapsed => a.elapsedMinutes.compareTo(b.elapsedMinutes),
        TaskSortColumn.dueDate => a.dueDate.compareTo(b.dueDate),
      };
      return _sortAsc ? cmp : -cmp;
    });
    return filtered;
  }

  void _toggleSort(TaskSortColumn col) {
    setState(() {
      if (_sortColumn == col) {
        _sortAsc = !_sortAsc;
      } else {
        _sortColumn = col;
        _sortAsc = true;
      }
    });
  }

  Future<void> _showDisplayOptionsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void updateOpts(BoardDisplayOptions next) {
            setState(() => _displayOptions = next);
            setDialogState(() {});
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(1)),
            title: const Row(
              children: [
                Icon(Icons.tune_rounded, size: 19, color: AppColors.primary),
                SizedBox(width: 8),
                Text('Display Options', style: TextStyle(fontSize: 16)),
              ],
            ),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Linear-style Board | List view selector
                  Row(
                    children: [
                      Expanded(
                        child: _DisplayModeTile(
                          icon: Icons.view_kanban_outlined,
                          label: 'Board',
                          selected: _viewMode == TaskViewMode.board,
                          onTap: () {
                            setState(() => _viewMode = TaskViewMode.board);
                            setDialogState(() {});
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DisplayModeTile(
                          icon: Icons.view_list_rounded,
                          label: 'List',
                          selected: _viewMode == TaskViewMode.list,
                          onTap: () {
                            setState(() => _viewMode = TaskViewMode.list);
                            setDialogState(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show empty columns',
                        style: TextStyle(fontSize: 13.5)),
                    value: _displayOptions.showEmptyColumns,
                    onChanged: (v) =>
                        updateOpts(_displayOptions.copyWith(showEmptyColumns: v)),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Card properties',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('Priority'),
                        selected: _displayOptions.showPriority,
                        onSelected: (v) => updateOpts(
                            _displayOptions.copyWith(showPriority: v)),
                      ),
                      FilterChip(
                        label: const Text('Project'),
                        selected: _displayOptions.showProject,
                        onSelected: (v) =>
                            updateOpts(_displayOptions.copyWith(showProject: v)),
                      ),
                      FilterChip(
                        label: const Text('Due date'),
                        selected: _displayOptions.showDueDate,
                        onSelected: (v) =>
                            updateOpts(_displayOptions.copyWith(showDueDate: v)),
                      ),
                      FilterChip(
                        label: const Text('People'),
                        selected: _displayOptions.showAssignees,
                        onSelected: (v) => updateOpts(
                            _displayOptions.copyWith(showAssignees: v)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => updateOpts(const BoardDisplayOptions()),
                child: const Text('Reset'),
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

  Future<void> _showNewTaskDialog(
      {TaskStatus initialStatus = TaskStatus.todo}) async {
    if (widget.projects.isEmpty) return;
    final titleCtrl = TextEditingController();
    var project = widget.lockedProjectCode ?? widget.projects.first.code;
    String? selectedSiteId;
    String? selectedParentTaskId;
    DateTime? startDate;
    DateTime? dueDate = DateTime.now().add(const Duration(days: 3));
    var assignee = kWorkspaceMembers.first.name;
    var priority = TaskPriority.medium;
    var status = initialStatus;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final projectSites =
              widget.sites.where((s) => s.projectCode == project).toList();
          if (selectedSiteId != null &&
              !projectSites.any((s) => s.id == selectedSiteId)) {
            selectedSiteId = null;
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(1)),
            title: const Text('Create Ticket'),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: 'e.g. Inspect gateway panel wiring',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: project,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Project'),
                          items: widget.projects
                              .map((p) => DropdownMenuItem(
                                    value: p.code,
                                    child: Text(p.code),
                                  ))
                              .toList(),
                          onChanged: widget.lockedProjectCode != null
                              ? null
                              : (v) {
                                  if (v != null) {
                                    setDialogState(() {
                                      project = v;
                                      selectedSiteId = null;
                                    });
                                  }
                                },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<TaskStatus>(
                          initialValue: status,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Status'),
                          items: TaskStatus.values
                              .map((s) => DropdownMenuItem(
                                  value: s, child: Text(s.label)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => status = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedSiteId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Site (Optional — leave In-house if office)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('In-house (No site)'),
                      ),
                      ...projectSites.map(
                        (s) => DropdownMenuItem<String?>(
                          value: s.id,
                          child: Text(s.name, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDialogState(() => selectedSiteId = v),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<TaskPriority>(
                          initialValue: priority,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Priority'),
                          items: TaskPriority.values
                              .map((p) => DropdownMenuItem(
                                  value: p, child: Text(p.label)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => priority = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: kWorkspaceMembers
                                  .any((m) => m.name == assignee)
                              ? assignee
                              : (kWorkspaceMembers.isNotEmpty
                                  ? kWorkspaceMembers.first.name
                                  : assignee),
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Assignee'),
                          items: kWorkspaceMembers
                              .map((m) => DropdownMenuItem(
                                  value: m.name,
                                  child: Text(m.name,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => assignee = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: startDate ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setDialogState(() => startDate = d);
                          },
                          icon: const Icon(Icons.calendar_today_outlined,
                              size: 15),
                          label: Text(
                            startDate == null
                                ? 'Start Date'
                                : formatDateWithYear(startDate!),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: dueDate ?? DateTime.now(),
                              firstDate: startDate ?? DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setDialogState(() => dueDate = d);
                          },
                          icon: const Icon(Icons.event_outlined, size: 15),
                          label: Text(
                            dueDate == null
                                ? 'Due Date (ETA)'
                                : formatDateWithYear(dueDate!),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedParentTaskId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Parent Task (Optional — for subtasks)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None (Top-level task)'),
                      ),
                      ...widget.tasks
                          .where((t) => t.projectCode == project)
                          .take(30)
                          .map(
                            (t) => DropdownMenuItem<String?>(
                              value: t.id,
                              child: Text(
                                '${t.code} · ${t.title}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedParentTaskId = v),
                  ),
                ],
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (titleCtrl.text.trim().isEmpty) return;
                  Navigator.of(ctx).pop(true);
                },
                child: const Text('Create'),
              ),
            ],
          );
        },
      ),
    );

    if (created == true && titleCtrl.text.trim().isNotEmpty) {
      widget.onCreateTask(
        title: titleCtrl.text.trim(),
        projectCode: project,
        assignee: assignee,
        priority: priority,
        status: status,
        siteId: selectedSiteId,
        parentTaskId: selectedParentTaskId,
        startDate: startDate,
        dueDate: dueDate,
      );
    }
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filteredAndSorted();
    final projects = ['ALL', ...widget.projects.map((p) => p.code)];

    return Scrollbar(
      controller: _pageScrollCtrl,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _pageScrollCtrl,
        padding: widget.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Single clean Linear / Jira toolbar (scrolls with page; only top bar stays fixed)
            Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Filter tickets, keys, people...',
                  prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
            if (widget.lockedProjectCode == null)
              SizedBox(
                width: 142,
                child: DropdownButtonFormField<String>(
                  initialValue: projects.contains(_projectFilter)
                      ? _projectFilter
                      : 'ALL',
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                  items: projects
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            p == 'ALL' ? 'All Projects' : p,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _projectFilter = v);
                      widget.onProjectFilterChanged
                          ?.call(v == 'ALL' ? null : v);
                    }
                  },
                ),
              ),
            if (widget.statusFilter != null)
              InputChip(
                label: Text('Status: ${widget.statusFilter!.label}'),
                onDeleted: () => widget.onStatusFilterChanged(null),
                backgroundColor: AppColors.primarySoft,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            if (widget.overdueOnly)
              InputChip(
                label: const Text('Overdue only'),
                onDeleted: () => widget.onOverdueOnlyChanged?.call(false),
                backgroundColor: AppColors.alertRedTint,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.alertRed,
                ),
              ),
            if (widget.openOnly)
              InputChip(
                label: const Text('Open tasks'),
                onDeleted: () => widget.onOpenOnlyChanged?.call(false),
                backgroundColor: AppColors.primarySoft,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            if (widget.assigneeFilter != null)
              InputChip(
                label: Text('Person: ${widget.assigneeFilter}'),
                onDeleted: () => widget.onAssigneeFilterChanged?.call(null),
                backgroundColor: AppColors.primarySoft,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),

            // Segmented Board | List switcher (inspired by Linear reference)
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.sidebarBg,
                borderRadius: BorderRadius.circular(1),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ViewToggleChip(
                    icon: Icons.view_kanban_outlined,
                    label: 'Board',
                    selected: _viewMode == TaskViewMode.board,
                    onTap: () => setState(() => _viewMode = TaskViewMode.board),
                  ),
                  _ViewToggleChip(
                    icon: Icons.view_list_rounded,
                    label: 'List',
                    selected: _viewMode == TaskViewMode.list,
                    onTap: () => setState(() => _viewMode = TaskViewMode.list),
                  ),
                ],
              ),
            ),

            OutlinedButton.icon(
              onPressed: _showDisplayOptionsDialog,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('Display'),
            ),

            FilledButton.icon(
              onPressed: () => _showNewTaskDialog(),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Create'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Main View: Kanban Board (default) OR Clean Jira List
        if (_viewMode == TaskViewMode.board)
          TasksKanbanBoard(
            tasks: rows,
            options: _displayOptions,
            onOpenTask: widget.onSelectTask,
            onMoveTaskStatus: widget.onUpdateTaskStatus,
            onQuickCreateInStatus: (s) =>
                _showNewTaskDialog(initialStatus: s),
          )
        else
          _buildListView(rows),
          ],
        ),
      ),
    );
  }

  Widget _buildListView(List<WorkTask> rows) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(1),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final showDesktopCols = constraints.maxWidth >= 760;
              final showMediumCols = constraints.maxWidth >= 540;
              return Container(
                color: AppColors.surfaceSubtle,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(
                  children: [
                    _SortableHeader(
                      label: 'KEY',
                      width: 88,
                      active: _sortColumn == TaskSortColumn.code,
                      asc: _sortAsc,
                      onTap: () => _toggleSort(TaskSortColumn.code),
                    ),
                    Expanded(
                      child: _SortableHeader(
                        label: 'SUMMARY',
                        active: _sortColumn == TaskSortColumn.title,
                        asc: _sortAsc,
                        onTap: () => _toggleSort(TaskSortColumn.title),
                      ),
                    ),
                    if (showDesktopCols)
                      SizedBox(
                        width: 132,
                        child: _SortableHeader(
                          label: 'ASSIGNEE',
                          active: _sortColumn == TaskSortColumn.assignee,
                          asc: _sortAsc,
                          onTap: () => _toggleSort(TaskSortColumn.assignee),
                        ),
                      ),
                    SizedBox(
                      width: 124,
                      child: _SortableHeader(
                        label: 'STATUS',
                        active: _sortColumn == TaskSortColumn.status,
                        asc: _sortAsc,
                        onTap: () => _toggleSort(TaskSortColumn.status),
                      ),
                    ),
                    if (showDesktopCols)
                      SizedBox(
                        width: 86,
                        child: _SortableHeader(
                          label: 'LOGGED',
                          active: _sortColumn == TaskSortColumn.elapsed,
                          asc: _sortAsc,
                          onTap: () => _toggleSort(TaskSortColumn.elapsed),
                        ),
                      ),
                    if (showMediumCols)
                      SizedBox(
                        width: 78,
                        child: _SortableHeader(
                          label: 'DUE',
                          active: _sortColumn == TaskSortColumn.dueDate,
                          asc: _sortAsc,
                          onTap: () => _toggleSort(TaskSortColumn.dueDate),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const Divider(),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No work items match your filters.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            SelectionArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showDesktopCols = constraints.maxWidth >= 760;
                  final showMediumCols = constraints.maxWidth >= 540;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < rows.length; index++) ...[
                        if (index > 0) const Divider(),
                        _JiraTaskRow(
                          task: rows[index],
                          isSelected: rows[index].id == widget.selectedTaskId,
                          showDesktopCols: showDesktopCols,
                          showMediumCols: showMediumCols,
                          onTap: () => widget.onSelectTask(rows[index]),
                          onStatusChanged: (s) =>
                              widget.onUpdateTaskStatus(rows[index], s),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ViewToggleChip extends StatelessWidget {
  const _ViewToggleChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(1),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(1),
          border: selected ? Border.all(color: AppColors.border) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisplayModeTile extends StatelessWidget {
  const _DisplayModeTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(1),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(1),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JiraTaskRow extends StatelessWidget {
  const _JiraTaskRow({
    required this.task,
    required this.isSelected,
    required this.showDesktopCols,
    required this.showMediumCols,
    required this.onTap,
    required this.onStatusChanged,
  });

  final WorkTask task;
  final bool isSelected;
  final bool showDesktopCols;
  final bool showMediumCols;
  final VoidCallback onTap;
  final ValueChanged<TaskStatus> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.rowSelected : AppColors.surface,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppColors.rowHover,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 88,
                child: Row(
                  children: [
                    Icon(
                      _priorityIcon(task.priority),
                      size: 15,
                      color: task.priority.color,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        task.code,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.tabular(
                          const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (task.comments.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.chat_bubble_outline,
                            size: 13, color: AppColors.textMuted),
                        const SizedBox(width: 3),
                        Text(
                          '${task.comments.length}',
                          style: AppTypography.tabular(
                            const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                      if (task.attachments.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.attach_file,
                            size: 14, color: AppColors.textMuted),
                      ],
                    ],
                  ),
                ),
              ),
              if (showDesktopCols)
                SizedBox(
                  width: 132,
                  child: Text(
                    task.assignee,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              SizedBox(
                width: 124,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PopupMenuButton<TaskStatus>(
                    tooltip: 'Update status',
                    onSelected: onStatusChanged,
                    itemBuilder: (_) => TaskStatus.values
                        .map(
                          (s) => PopupMenuItem<TaskStatus>(
                            value: s,
                            height: 36,
                            child: JiraStatusLozenge(status: s),
                          ),
                        )
                        .toList(),
                    child: JiraStatusLozenge(
                      status: task.status,
                      showCaret: true,
                    ),
                  ),
                ),
              ),
              if (showDesktopCols)
                SizedBox(
                  width: 86,
                  child: Text(
                    formatDurationHm(task.elapsedMinutes),
                    style: AppTypography.tabular(
                      const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              if (showMediumCols)
                SizedBox(
                  width: 78,
                  child: Text(
                    formatShortDate(task.dueDate),
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            task.isOverdue ? FontWeight.w700 : FontWeight.w400,
                        color: task.isOverdue
                            ? AppColors.alertRed
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _priorityIcon(TaskPriority p) {
    return switch (p) {
      TaskPriority.urgent => Icons.keyboard_double_arrow_up_rounded,
      TaskPriority.high => Icons.keyboard_arrow_up_rounded,
      TaskPriority.medium => Icons.drag_handle_rounded,
      TaskPriority.low => Icons.keyboard_arrow_down_rounded,
    };
  }
}

/// Signature Atlassian Jira uppercase status lozenge.
class JiraStatusLozenge extends StatelessWidget {
  const JiraStatusLozenge({
    super.key,
    required this.status,
    this.showCaret = false,
  });

  final TaskStatus status;
  final bool showCaret;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: status.bgColor,
        borderRadius: BorderRadius.circular(1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              status.label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: status.fgColor,
              ),
            ),
          ),
          if (showCaret) ...[
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 14, color: status.fgColor),
          ],
        ],
      ),
    );
  }
}

class _SortableHeader extends StatelessWidget {
  const _SortableHeader({
    required this.label,
    this.width,
    required this.active,
    required this.asc,
    required this.onTap,
  });

  final String label;
  final double? width;
  final bool active;
  final bool asc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final child = InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: active ? AppColors.primary : AppColors.textMuted,
              letterSpacing: 0.4,
            ),
          ),
          if (active) ...[
            const SizedBox(width: 3),
            Icon(
              asc ? Icons.arrow_upward : Icons.arrow_downward,
              size: 13,
              color: AppColors.primary,
            ),
          ],
        ],
      ),
    );
    if (width != null) {
      return SizedBox(width: width, child: child);
    }
    return child;
  }
}
