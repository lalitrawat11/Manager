import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';
import 'tasks_kanban_board.dart';
import 'timeline_panel.dart';

enum TaskViewMode { board, list, timeline }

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
    this.onUpdateTaskPriority,
    this.onUpdateTaskDueDate,
    this.onUpdateTaskElapsedMinutes,
    this.onToggleTaskAssignee,
    this.onUpdateTaskTitle,
    this.onSelectProject,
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
  final void Function(WorkTask task, TaskPriority newPriority)?
      onUpdateTaskPriority;
  final void Function(WorkTask task, DateTime newDueDate)? onUpdateTaskDueDate;
  final void Function(WorkTask task, int newElapsedMinutes)?
      onUpdateTaskElapsedMinutes;
  final void Function(WorkTask task, TeamMember member)? onToggleTaskAssignee;
  final void Function(WorkTask task, String newTitle)? onUpdateTaskTitle;
  final ValueChanged<ProjectItem>? onSelectProject;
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
  TaskStatus _mobileStage = TaskStatus.todo;
  bool _mobileFilterExpanded = false;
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
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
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
    final assigneeSearchCtrl = TextEditingController();
    var project = widget.lockedProjectCode ?? widget.projects.first.code;
    String? selectedSiteId;
    String? selectedParentTaskId;
    DateTime? startDate;
    DateTime? dueDate = DateTime.now().add(const Duration(days: 3));
    TeamMember? selectedAssignee;
    var assigneeExpanded = false;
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
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
            title: const Text('Create Ticket'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        child: DropdownButtonFormField<String?>(
                          initialValue: selectedParentTaskId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Parent Task (Optional)',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('None'),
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
                  const Text(
                    'Assignee',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _AssigneeSearchDropdown(
                    members: kWorkspaceMembers,
                    selected: selectedAssignee,
                    searchController: assigneeSearchCtrl,
                    isExpanded: assigneeExpanded,
                    onToggleExpand: () => setDialogState(
                        () => assigneeExpanded = !assigneeExpanded),
                    onSearchChanged: () => setDialogState(() {}),
                    onSelectMember: (member) {
                      setDialogState(() {
                        if (selectedAssignee == member) {
                          selectedAssignee = null;
                        } else {
                          selectedAssignee = member;
                          assigneeSearchCtrl.clear();
                          assigneeExpanded = false;
                        }
                      });
                    },
                  ),
                  ],
                ),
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
        assignee: selectedAssignee?.name ??
            (kWorkspaceMembers.isNotEmpty
                ? kWorkspaceMembers.first.name
                : 'Unassigned'),
        priority: priority,
        status: status,
        siteId: selectedSiteId,
        parentTaskId: selectedParentTaskId,
        startDate: startDate,
        dueDate: dueDate,
      );
    }
    titleCtrl.dispose();
    assigneeSearchCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filteredAndSorted();
    final projects = ['ALL', ...widget.projects.map((p) => p.code)];
    final isMobile = MediaQuery.sizeOf(context).width < 980;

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
            if (isMobile) ...[
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SizeTransition(
                    sizeFactor: anim,
                    axis: Axis.horizontal,
                    axisAlignment: 0.0,
                    child: child,
                  ),
                ),
                child: _mobileFilterExpanded
                    ? SizedBox(
                        key: const ValueKey('tasks-filter-open'),
                        height: 36,
                        child: TextField(
                          controller: _searchCtrl,
                          autofocus: true,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.center,
                          style: const TextStyle(fontSize: 13),
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Filter tickets, keys, people...',
                            hintStyle: const TextStyle(
                                fontSize: 12.5, color: AppColors.textMuted),
                            prefixIcon:
                                const Icon(Icons.filter_list_rounded, size: 17),
                            prefixIconConstraints: const BoxConstraints(
                                minWidth: 34, minHeight: 34),
                            suffixIcon: IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.close_rounded, size: 17),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _mobileFilterExpanded = false;
                                });
                              },
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 0),
                          ),
                        ),
                      )
                    : Row(
                        key: const ValueKey('tasks-toolbar-closed'),
                        children: [
                          Tooltip(
                            message: 'Filter tasks',
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _mobileFilterExpanded = true),
                              borderRadius: BorderRadius.circular(5),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: _searchQuery.isNotEmpty
                                      ? AppColors.primarySoft
                                      : AppColors.surface,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: _searchQuery.isNotEmpty
                                        ? AppColors.primary
                                        : AppColors.border,
                                  ),
                                ),
                                child: Icon(
                                  Icons.filter_list_rounded,
                                  size: 18,
                                  color: _searchQuery.isNotEmpty
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (widget.lockedProjectCode == null)
                            SizedBox(
                              width: 96,
                              height: 36,
                              child: DropdownButtonFormField<String>(
                                initialValue: projects.contains(_projectFilter)
                                    ? _projectFilter
                                    : 'ALL',
                                isDense: true,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                ),
                                items: projects
                                    .map(
                                      (p) => DropdownMenuItem(
                                        value: p,
                                        child: Text(
                                          p == 'ALL' ? 'All' : p,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              const TextStyle(fontSize: 12.5),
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
                          const SizedBox(width: 8),
                          Tooltip(
                            message: 'Create task',
                            child: InkWell(
                              onTap: () => _showNewTaskDialog(
                                  initialStatus: _mobileStage),
                              borderRadius: BorderRadius.circular(5),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: const Icon(
                                  Icons.add_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              if (widget.statusFilter != null ||
                  widget.overdueOnly ||
                  widget.openOnly ||
                  widget.assigneeFilter != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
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
                        onDeleted: () =>
                            widget.onOverdueOnlyChanged?.call(false),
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
                        onDeleted: () =>
                            widget.onAssigneeFilterChanged?.call(null),
                        backgroundColor: AppColors.primarySoft,
                        labelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                  ],
                ),
              ],
            ] else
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
        const SizedBox(height: 12),

        // Mobile: Stage tabs (TO-DO, Progress, DONE, + active extra stages) instead of Board/List/Timeline
        if (isMobile) ...[
          _buildMobileStageTabs(rows),
          const SizedBox(height: 12),
          _buildMobileStageList(rows),
        ] else ...[
          // Desktop: Underline Board | List | Timeline tabs below filter bar
          Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                _ViewTab(
                  label: 'Board',
                  selected: _viewMode == TaskViewMode.board,
                  onTap: () => setState(() => _viewMode = TaskViewMode.board),
                ),
                _ViewTab(
                  label: 'List (${rows.length})',
                  selected: _viewMode == TaskViewMode.list,
                  onTap: () => setState(() => _viewMode = TaskViewMode.list),
                ),
                _ViewTab(
                  label: 'Timeline',
                  selected: _viewMode == TaskViewMode.timeline,
                  onTap: () => setState(() => _viewMode = TaskViewMode.timeline),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Main View: Kanban Board (default) OR Jira List OR Gantt Timeline
          if (_viewMode == TaskViewMode.board)
            TasksKanbanBoard(
              tasks: rows,
              options: _displayOptions,
              onOpenTask: widget.onSelectTask,
              onMoveTaskStatus: widget.onUpdateTaskStatus,
              onQuickCreateInStatus: (s) =>
                  _showNewTaskDialog(initialStatus: s),
            )
          else if (_viewMode == TaskViewMode.list)
            _buildListView(rows)
          else
            TimelinePanel(
              projects: _projectFilter == 'ALL'
                  ? widget.projects
                  : widget.projects
                      .where((p) => p.code == _projectFilter)
                      .toList(),
              tasks: rows,
              onOpenTask: widget.onSelectTask,
              onOpenProject: widget.onSelectProject,
            ),
        ],
          ],
        ),
      ),
    );
  }

  String _stageTabLabel(TaskStatus s) {
    return switch (s) {
      TaskStatus.todo => 'TO-DO',
      TaskStatus.inProgress => 'Progress',
      TaskStatus.blocked => 'Blocked',
      TaskStatus.inReview => 'In Review',
      TaskStatus.done => 'DONE',
    };
  }

  List<TaskStatus> _mobileStagesFor(List<WorkTask> rows) {
    final stages = <TaskStatus>[
      TaskStatus.todo,
      TaskStatus.inProgress,
      if (rows.any((t) => t.status == TaskStatus.blocked) ||
          _mobileStage == TaskStatus.blocked)
        TaskStatus.blocked,
      if (rows.any((t) => t.status == TaskStatus.inReview) ||
          _mobileStage == TaskStatus.inReview)
        TaskStatus.inReview,
      TaskStatus.done,
    ];
    return stages;
  }

  Widget _buildMobileStageTabs(List<WorkTask> rows) {
    final stages = _mobileStagesFor(rows);
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: stages.map((stage) {
            final count = rows.where((t) => t.status == stage).length;
            return _ViewTab(
              label: '${_stageTabLabel(stage)} ($count)',
              selected: _mobileStage == stage,
              onTap: () => setState(() => _mobileStage = stage),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMobileStageList(List<WorkTask> rows) {
    final stageTasks = rows.where((t) => t.status == _mobileStage).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stageTasks.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'No tasks in ${_stageTabLabel(_mobileStage)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textMuted,
              ),
            ),
          )
        else
          ...stageTasks.map(_buildMobileTaskCard),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => _showNewTaskDialog(initialStatus: _mobileStage),
          borderRadius: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_rounded, size: 17, color: AppColors.textSecondary),
                SizedBox(width: 6),
                Text(
                  'Create',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileTaskCard(WorkTask task) {
    final statusIcon = switch (task.status) {
      TaskStatus.todo => Icons.radio_button_unchecked_rounded,
      TaskStatus.inProgress => Icons.timelapse_rounded,
      TaskStatus.blocked => Icons.block_rounded,
      TaskStatus.inReview => Icons.visibility_outlined,
      TaskStatus.done => Icons.check_circle_rounded,
    };
    final statusColor = switch (task.status) {
      TaskStatus.todo => AppColors.textSecondary,
      TaskStatus.inProgress => AppColors.amber,
      TaskStatus.blocked => AppColors.alertRed,
      TaskStatus.inReview => AppColors.primary,
      TaskStatus.done => AppColors.emerald,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => widget.onSelectTask(task),
        borderRadius: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    task.code,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const Spacer(),
                  if (_displayOptions.showAssignees &&
                      task.collaborators.isNotEmpty)
                    AvatarStack(
                      members: task.collaborators,
                      maxVisible: 5,
                      radius: 13,
                      overlap: 8,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(statusIcon, size: 15, color: statusColor),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      task.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_displayOptions.showPriority)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: task.priority.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        task.priority.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: task.priority.color,
                        ),
                      ),
                    ),
                  if (_displayOptions.showProject)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        task.projectCode,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  if (task.siteName != null && task.siteName!.isNotEmpty)
                    Container(
                      constraints: const BoxConstraints(maxWidth: 170),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.emeraldTint,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_outlined,
                              size: 11, color: AppColors.emerald),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              task.siteName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.emerald,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_displayOptions.showDueDate)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: task.isOverdue
                            ? AppColors.alertRedTint
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        formatShortDate(task.dueDate),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: task.isOverdue
                              ? AppColors.alertRed
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListView(List<WorkTask> rows) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tableWidth =
              constraints.maxWidth > 1240 ? constraints.maxWidth : 1240.0;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: AppColors.surfaceSubtle,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11),
                    child: Row(
                      children: [
                        _SortableHeader(
                          label: 'CODE',
                          width: 92,
                          active: _sortColumn == TaskSortColumn.code,
                          asc: _sortAsc,
                          onTap: () => _toggleSort(TaskSortColumn.code),
                        ),
                        Expanded(
                          child: _SortableHeader(
                            label: 'NAME',
                            active: _sortColumn == TaskSortColumn.title,
                            asc: _sortAsc,
                            onTap: () => _toggleSort(TaskSortColumn.title),
                          ),
                        ),
                        const SizedBox(
                          width: 78,
                          child: Text(
                            'PROJECT',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(
                          width: 132,
                          child: Text(
                            'SITE',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(
                          width: 86,
                          child: Text(
                            'PRIORITY',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 122,
                          child: _SortableHeader(
                            label: 'STATUS',
                            active: _sortColumn == TaskSortColumn.status,
                            asc: _sortAsc,
                            onTap: () => _toggleSort(TaskSortColumn.status),
                          ),
                        ),
                        SizedBox(
                          width: 156,
                          child: _SortableHeader(
                            label: 'ASSIGNEE',
                            active: _sortColumn == TaskSortColumn.assignee,
                            asc: _sortAsc,
                            onTap: () => _toggleSort(TaskSortColumn.assignee),
                          ),
                        ),
                        const SizedBox(
                          width: 118,
                          child: Text(
                            'ASSIGNER',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(
                          width: 82,
                          child: Text(
                            'START',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 82,
                          child: _SortableHeader(
                            label: 'DUE',
                            active: _sortColumn == TaskSortColumn.dueDate,
                            asc: _sortAsc,
                            onTap: () => _toggleSort(TaskSortColumn.dueDate),
                          ),
                        ),
                        SizedBox(
                          width: 76,
                          child: _SortableHeader(
                            label: 'LOGGED',
                            active: _sortColumn == TaskSortColumn.elapsed,
                            asc: _sortAsc,
                            onTap: () => _toggleSort(TaskSortColumn.elapsed),
                          ),
                        ),
                      ],
                    ),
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
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var index = 0; index < rows.length; index++) ...[
                            if (index > 0) const Divider(),
                            _JiraTaskRow(
                              task: rows[index],
                              isSelected:
                                  rows[index].id == widget.selectedTaskId,
                              onTap: () => widget.onSelectTask(rows[index]),
                              onStatusChanged: (s) =>
                                  widget.onUpdateTaskStatus(rows[index], s),
                              onPriorityChanged: widget.onUpdateTaskPriority !=
                                      null
                                  ? (p) => widget.onUpdateTaskPriority!(
                                      rows[index], p)
                                  : null,
                              onDueDateChanged:
                                  widget.onUpdateTaskDueDate != null
                                      ? (d) => widget.onUpdateTaskDueDate!(
                                          rows[index], d)
                                      : null,
                              onElapsedMinutesChanged:
                                  widget.onUpdateTaskElapsedMinutes != null
                                      ? (m) => widget
                                          .onUpdateTaskElapsedMinutes!(
                                          rows[index], m)
                                      : null,
                              onToggleAssignee:
                                  widget.onToggleTaskAssignee != null
                                      ? (m) => widget.onToggleTaskAssignee!(
                                          rows[index], m)
                                      : null,
                              onTitleChanged: widget.onUpdateTaskTitle != null
                                  ? (title) => widget.onUpdateTaskTitle!(
                                      rows[index], title)
                                  : null,
                            ),
                          ],
                        ],
                      ),
                    ),
                  const Divider(),
                  InkWell(
                    onTap: () => _showNewTaskDialog(),
                    hoverColor: AppColors.primarySoft,
                    child: const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded,
                              size: 18, color: AppColors.primary),
                          SizedBox(width: 6),
                          Text(
                            'Create',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ViewTab extends StatelessWidget {
  const _ViewTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      hoverColor: AppColors.rowHover,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AppColors.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.textSecondary,
          ),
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
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(5),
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
    required this.onTap,
    required this.onStatusChanged,
    this.onPriorityChanged,
    this.onDueDateChanged,
    this.onElapsedMinutesChanged,
    this.onToggleAssignee,
    this.onTitleChanged,
  });

  final WorkTask task;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<TaskStatus> onStatusChanged;
  final ValueChanged<TaskPriority>? onPriorityChanged;
  final ValueChanged<DateTime>? onDueDateChanged;
  final ValueChanged<int>? onElapsedMinutesChanged;
  final ValueChanged<TeamMember>? onToggleAssignee;
  final ValueChanged<String>? onTitleChanged;

  Future<void> _editTitleDialog(BuildContext context) async {
    final ctrl = TextEditingController(text: task.title);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        title: Text('Rename ${task.code}'),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Task Name'),
            onSubmitted: (v) {
              if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(ctrl.text.trim());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated != null && updated != task.title) {
      onTitleChanged?.call(updated);
    }
  }

  Future<void> _editLoggedTimeDialog(BuildContext context) async {
    final hoursCtrl = TextEditingController(text: '1');
    final minsCtrl = TextEditingController(text: '0');
    final added = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        title: Text('Add Time — ${task.code}'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current logged: ${formatDurationHm(task.elapsedMinutes)}',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: hoursCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Add Hours'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: minsCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Add Minutes'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final h = int.tryParse(hoursCtrl.text.trim()) ?? 0;
              final m = int.tryParse(minsCtrl.text.trim()) ?? 0;
              final delta = (h * 60 + m).clamp(0, 100000);
              Navigator.of(ctx).pop(task.elapsedMinutes + delta);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    hoursCtrl.dispose();
    minsCtrl.dispose();
    if (added != null) onElapsedMinutesChanged?.call(added);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.rowSelected : AppColors.surface,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppColors.rowHover,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              SizedBox(
                width: 92,
                child: Text(
                  task.code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.tabular(
                    const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (onTitleChanged != null)
                        IconButton(
                          tooltip: 'Edit name',
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(4),
                          icon: const Icon(Icons.edit_outlined,
                              size: 13.5, color: AppColors.textMuted),
                          onPressed: () => _editTitleDialog(context),
                        ),
                      if (task.comments.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.chat_bubble_outline,
                            size: 12.5, color: AppColors.textMuted),
                        const SizedBox(width: 2),
                        Text(
                          '${task.comments.length}',
                          style: AppTypography.tabular(
                            const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                      if (task.totalAttachmentCount > 0) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.attach_file,
                            size: 13, color: AppColors.textMuted),
                        Text(
                          '${task.totalAttachmentCount}',
                          style: AppTypography.tabular(
                            const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 78,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      task.projectCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 132,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    task.siteName ?? 'In-house',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: task.siteName != null
                          ? AppColors.emerald
                          : AppColors.textMuted,
                      fontWeight: task.siteName != null
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 86,
                child: onPriorityChanged != null
                    ? PopupMenuButton<TaskPriority>(
                        tooltip: 'Change priority',
                        onSelected: onPriorityChanged,
                        itemBuilder: (_) => TaskPriority.values
                            .map(
                              (p) => PopupMenuItem<TaskPriority>(
                                value: p,
                                height: 36,
                                child: Row(
                                  children: [
                                    Icon(_priorityIcon(p),
                                        size: 15, color: p.color),
                                    const SizedBox(width: 6),
                                    Text(p.label,
                                        style: TextStyle(
                                            color: p.color,
                                            fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        child: Row(
                          children: [
                            Icon(_priorityIcon(task.priority),
                                size: 15, color: task.priority.color),
                            const SizedBox(width: 4),
                            Text(
                              task.priority.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: task.priority.color,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Row(
                        children: [
                          Icon(_priorityIcon(task.priority),
                              size: 15, color: task.priority.color),
                          const SizedBox(width: 4),
                          Text(
                            task.priority.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: task.priority.color,
                            ),
                          ),
                        ],
                      ),
              ),
              SizedBox(
                width: 122,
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
              SizedBox(
                width: 156,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: onToggleAssignee != null
                      ? PopupMenuButton<TeamMember>(
                          tooltip: 'Assign / unassign person',
                          onSelected: onToggleAssignee,
                          itemBuilder: (_) => kWorkspaceMembers.map((m) {
                            final assigned = task.collaborators.contains(m);
                            return PopupMenuItem<TeamMember>(
                              value: m,
                              height: 36,
                              child: Row(
                                children: [
                                  Icon(
                                    assigned
                                        ? Icons.check_box_rounded
                                        : Icons.check_box_outline_blank_rounded,
                                    size: 17,
                                    color: assigned
                                        ? AppColors.primary
                                        : AppColors.textMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(m.name,
                                        overflow: TextOverflow.ellipsis),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          child: Row(
                            children: [
                              if (task.collaborators.isNotEmpty) ...[
                                AvatarStack(
                                  members: task.collaborators,
                                  maxVisible: 2,
                                  radius: 10,
                                  overlap: 6,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  task.assignee,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            if (task.collaborators.isNotEmpty) ...[
                              AvatarStack(
                                members: task.collaborators,
                                maxVisible: 2,
                                radius: 10,
                                overlap: 6,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                task.assignee,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              SizedBox(
                width: 118,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    task.assignedBy ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 82,
                child: Text(
                  task.startDate != null
                      ? formatShortDate(task.startDate!)
                      : '—',
                  style: AppTypography.tabular(
                    const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 82,
                child: InkWell(
                  onTap: onDueDateChanged != null
                      ? () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: task.dueDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) onDueDateChanged!(picked);
                        }
                      : null,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      formatShortDate(task.dueDate),
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 12,
                          fontWeight: task.isOverdue
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: task.isOverdue
                              ? AppColors.alertRed
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 76,
                child: InkWell(
                  onTap: onElapsedMinutesChanged != null
                      ? () => _editLoggedTimeDialog(context)
                      : null,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      formatDurationHm(task.elapsedMinutes),
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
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
        borderRadius: BorderRadius.circular(5),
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

class _AssigneeSearchDropdown extends StatelessWidget {
  const _AssigneeSearchDropdown({
    required this.members,
    required this.selected,
    required this.searchController,
    required this.isExpanded,
    required this.onToggleExpand,
    required this.onSearchChanged,
    required this.onSelectMember,
  });

  final List<TeamMember> members;
  final TeamMember? selected;
  final TextEditingController searchController;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onSearchChanged;
  final ValueChanged<TeamMember> onSelectMember;

  @override
  Widget build(BuildContext context) {
    final query = searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? members
        : members
            .where((m) =>
                m.name.toLowerCase().contains(query) ||
                m.role.toLowerCase().contains(query) ||
                m.initials.toLowerCase().contains(query))
            .toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selected != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      selected!.initials,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    selected!.name,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => onSelectMember(selected!),
                    borderRadius: BorderRadius.circular(10),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          height: 40,
          child: TextField(
            controller: searchController,
            onTap: () {
              if (!isExpanded) onToggleExpand();
            },
            onChanged: (_) {
              if (!isExpanded) {
                onToggleExpand();
              } else {
                onSearchChanged();
              }
            },
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Type a name to search...',
              hintStyle: const TextStyle(
                fontSize: 13,
                color: AppColors.textMuted,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: AppColors.textMuted,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 38,
                minHeight: 38,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (query.isNotEmpty)
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged();
                      },
                    ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    tooltip: isExpanded ? 'Hide list' : 'Show list',
                    icon: Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: onToggleExpand,
                  ),
                ],
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 0,
              ),
              fillColor: AppColors.surface,
            ),
          ),
        ),
        if (isExpanded) ...[
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 210),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.borderStrong),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: filtered.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No members match "$query"',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (ctx, idx) {
                      final m = filtered[idx];
                      final isSelected = selected == m;
                      return InkWell(
                        onTap: () => onSelectMember(m),
                        hoverColor: AppColors.rowHover,
                        child: Container(
                          color: isSelected
                              ? AppColors.primarySoft.withValues(alpha: 0.65)
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 15,
                                backgroundColor: isSelected
                                    ? AppColors.primary
                                    : AppColors.primarySoft,
                                child: Text(
                                  m.initials,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      m.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      m.role,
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
                              const SizedBox(width: 8),
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 19,
                                color: isSelected
                                    ? AppColors.primary
                                    : AppColors.borderStrong,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ],
    );
  }
}
