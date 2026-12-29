import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';
import 'member_suggestion_input.dart';
import 'tasks_table_panel.dart';

/// Projects List Page:
/// - Admin / Manager: sees all projects + "New Project" button
/// - Employee: sees only projects they are assigned to (cannot create projects)
class ProjectsListView extends StatefulWidget {
  const ProjectsListView({
    super.key,
    required this.projects,
    required this.sites,
    required this.tasks,
    required this.currentRole,
    required this.onOpenProject,
    required this.onCreateProject,
  });

  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final OrgRole currentRole;
  final ValueChanged<ProjectItem> onOpenProject;
  final void Function({
    required String code,
    required String name,
    required String description,
    required ProjectStatus status,
    required List<TeamMember> members,
    Map<String, String> memberRoles,
    DateTime? startDate,
    DateTime? endDate,
  }) onCreateProject;

  @override
  State<ProjectsListView> createState() => _ProjectsListViewState();
}

class _ProjectsListViewState extends State<ProjectsListView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _nextProjectCodePreview() {
    var maxNum = 100;
    final reg = RegExp(r'^PRO-(\d+)$');
    for (final p in widget.projects) {
      final m = reg.firstMatch(p.code.trim().toUpperCase());
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    return 'PRO-${maxNum + 1}';
  }

  Future<void> _showCreateProjectDialog() async {
    final codeCtrl = TextEditingController(text: _nextProjectCodePreview());
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final memberSearchCtrl = TextEditingController();
    var status = ProjectStatus.active;
    DateTime? startDate;
    DateTime? endDate;
    String? validationError;
    final selectedMembers = <TeamMember>{};
    final memberRoleValues = <String, String>{};
    var membersExpanded = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Open New Project'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: codeCtrl,
                          readOnly: true,
                          enabled: false,
                          decoration: InputDecoration(
                            labelText: 'Code',
                            filled: true,
                            fillColor: AppColors.surfaceSubtle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          maxLength: 200,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: 'Project Name *',
                            hintText: 'e.g. West Zone Grid Metering',
                            counterText: '',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Scope, deliverables, or client notes...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ProjectStatus>(
                    initialValue: status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: ProjectStatus.values
                        .map((s) =>
                            DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => status = v);
                    },
                  ),
                  const SizedBox(height: 12),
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
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate:
                                  endDate ?? startDate ?? DateTime.now(),
                              firstDate: startDate ?? DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setDialogState(() => endDate = d);
                          },
                          icon: const Icon(Icons.event_outlined, size: 15),
                          label: Text(
                            endDate == null
                                ? 'End Date'
                                : formatDateWithYear(endDate!),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (validationError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      validationError!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.alertRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Assign Team Members',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  MemberSuggestionInput(
                    members: kWorkspaceMembers,
                    selected: selectedMembers,
                    hintText: 'Type a name to add...',
                    onToggleMember: (member) {
                      setDialogState(() {
                        if (selectedMembers.contains(member)) {
                          selectedMembers.remove(member);
                          if (member.employeeId != null) {
                            memberRoleValues.remove(member.employeeId);
                          }
                        } else {
                          selectedMembers.add(member);
                        }
                      });
                    },
                  ),
                  if (selectedMembers.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Project Role (optional)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...selectedMembers.map((m) {
                      final key = m.employeeId ?? m.name;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 3,
                              child: SizedBox(
                                height: 34,
                                child: TextFormField(
                                  key: ValueKey('role-$key'),
                                  initialValue: memberRoleValues[key] ?? '',
                                  maxLength: 100,
                                  style: const TextStyle(fontSize: 12.5),
                                  onChanged: (v) =>
                                      memberRoleValues[key] = v.trim(),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    counterText: '',
                                    hintText: 'e.g. Project Lead, Engineer',
                                    hintStyle: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted),
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 8),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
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
                if (nameCtrl.text.trim().isEmpty) {
                  setDialogState(() =>
                      validationError = 'Project Name is required.');
                  return;
                }
                if (startDate != null &&
                    endDate != null &&
                    endDate!.isBefore(startDate!)) {
                  setDialogState(() =>
                      validationError = 'End date must be on or after start date.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Open Project'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      final cleanRoles = <String, String>{};
      for (final m in selectedMembers) {
        final eid = m.employeeId;
        if (eid != null) {
          final r = (memberRoleValues[eid] ?? '').trim();
          if (r.isNotEmpty) cleanRoles[eid] = r;
        }
      }
      widget.onCreateProject(
        code: codeCtrl.text.trim().toUpperCase(),
        name: nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
        status: status,
        members: selectedMembers.toList(),
        memberRoles: cleanRoles,
        startDate: startDate,
        endDate: endDate,
      );
    }
    codeCtrl.dispose();
    nameCtrl.dispose();
    descCtrl.dispose();
    memberSearchCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final filtered = widget.projects.where((p) {
      if (q.isEmpty) return true;
      return p.code.toLowerCase().contains(q) ||
          p.name.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q);
    }).toList();

    final canManage = widget.currentRole.canManageProjectsAndSites;
    final isMobile = MediaQuery.sizeOf(context).width < 980;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMobile)
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _searchCtrl,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    textAlignVertical: TextAlignVertical.center,
                    style: const TextStyle(fontSize: 13),
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Search projects...',
                      hintStyle: TextStyle(
                          fontSize: 12.5, color: AppColors.textMuted),
                      prefixIcon: const Icon(Icons.search_rounded, size: 17),
                      prefixIconConstraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      suffixIcon: _search.isNotEmpty
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.close, size: 15),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 0),
                    ),
                  ),
                ),
              ),
              if (canManage) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: 'New Project',
                  child: InkWell(
                    onTap: _showCreateProjectDialog,
                    borderRadius: BorderRadius.circular(5),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Icon(Icons.add_rounded,
                          size: 20, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ],
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search projects...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: _search.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              Text(
                canManage
                    ? '${filtered.length} projects (All org)'
                    : '${filtered.length} assigned projects',
                style: AppTypography.tabular(
                  TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              if (canManage)
                FilledButton.icon(
                  onPressed: _showCreateProjectDialog,
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('New Project'),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline_rounded,
                        size: 14, color: AppColors.textMuted),
                    SizedBox(width: 6),
                    Text(
                      'Only Admin / Manager can open projects',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'No projects assigned or matching your search.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final cols = w >= 1040
                        ? 3
                        : w >= 660
                            ? 2
                            : 1;
                    const gap = 14.0;
                    final cardWidth = (w - gap * (cols - 1)) / cols;

                    return SingleChildScrollView(
                      child: Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: filtered.map((project) {
                          final projectSites = widget.sites
                              .where((s) => s.projectId == project.id)
                              .toList();
                          final projectTasks = widget.tasks
                              .where((t) => t.projectId == project.id)
                              .toList();
                          final doneCount = projectTasks
                              .where((t) => t.status == TaskStatus.done)
                              .length;

                          return SizedBox(
                            width: cardWidth,
                            child: _ProjectCard(
                              project: project,
                              sitesCount: projectSites.length,
                              totalTasks: projectTasks.length,
                              doneTasks: doneCount,
                              onTap: () => widget.onOpenProject(project),
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.sitesCount,
    required this.totalTasks,
    required this.doneTasks,
    required this.onTap,
  });

  final ProjectItem project;
  final int sitesCount;
  final int totalTasks;
  final int doneTasks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pct = totalTasks == 0 ? 0.0 : doneTasks / totalTasks;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        hoverColor: AppColors.rowHover,
        child: Container(
          padding: const EdgeInsets.all(16),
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      project.code,
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: project.status.bgColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      project.status.label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: project.status.fgColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                project.description.isEmpty
                    ? 'No description added.'
                    : project.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: pct,
                minHeight: 5,
                borderRadius: BorderRadius.circular(5),
                backgroundColor: AppColors.surfaceSubtle,
                color: AppColors.primary,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _MiniStat(
                    icon: Icons.location_on_outlined,
                    text: '$sitesCount sites',
                  ),
                  const SizedBox(width: 12),
                  _MiniStat(
                    icon: Icons.check_box_outlined,
                    text: '$doneTasks/$totalTasks tasks',
                  ),
                  const Spacer(),
                  AvatarStack(
                    members: project.members,
                    maxVisible: 3,
                    radius: 11,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textMuted),
        const SizedBox(width: 4),
        Text(
          text,
          style: AppTypography.tabular(
            TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Full dedicated Project Detail Page showing connected Tasks, Sites, and People.
class ProjectDetailPage extends StatefulWidget {
  const ProjectDetailPage({
    super.key,
    required this.project,
    required this.sites,
    required this.tasks,
    required this.currentRole,
    required this.onBack,
    required this.onOpenSite,
    required this.onOpenTask,
    required this.onUpdateTaskStatus,
    required this.onCreateTaskInProject,
    required this.onCreateSiteInProject,
    required this.onToggleProjectMember,
    this.onUpdateProject,
    this.currentUser,
  });

  final ProjectItem project;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final OrgRole currentRole;
  final VoidCallback onBack;
  final ValueChanged<ProjectSite> onOpenSite;
  final ValueChanged<WorkTask> onOpenTask;
  final void Function(WorkTask task, TaskStatus newStatus) onUpdateTaskStatus;
  final void Function({
    required String title,
    String? description,
    required String projectCode,
    required String assignee,
    List<TeamMember> assignees,
    List<String> subtaskTitles,
    required TaskPriority priority,
    required TaskStatus status,
    String? siteId,
    String? parentTaskId,
    DateTime? startDate,
    DateTime? dueDate,
  }) onCreateTaskInProject;
  final VoidCallback onCreateSiteInProject;
  final ValueChanged<TeamMember> onToggleProjectMember;
  final Future<void> Function({
    required String name,
    required String description,
    required ProjectStatus status,
    DateTime? startDate,
    DateTime? endDate,
  })? onUpdateProject;
  final TeamMember? currentUser;

  @override
  State<ProjectDetailPage> createState() => _ProjectDetailPageState();
}

class _ProjectDetailPageState extends State<ProjectDetailPage> {
  int _tabIndex = 0; // 0 = Tasks, 1 = Sites, 2 = People

  Future<void> _showEditProjectDialog() async {
    final p = widget.project;
    final nameCtrl = TextEditingController(text: p.name);
    final descCtrl = TextEditingController(text: p.description);
    var status = p.status;
    DateTime? startDate = p.startDate;
    DateTime? endDate = p.dueDate;
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: Text('Edit Project (${p.code})'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Project Name *',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ProjectStatus>(
                    initialValue: status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: ProjectStatus.values
                        .map((s) =>
                            DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => status = v);
                    },
                  ),
                  const SizedBox(height: 12),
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
                              size: 14),
                          label: Text(startDate == null
                              ? 'Start Date'
                              : formatDateWithYear(startDate!)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate:
                                  endDate ?? startDate ?? DateTime.now(),
                              firstDate: startDate ?? DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setDialogState(() => endDate = d);
                          },
                          icon: const Icon(Icons.event_outlined, size: 14),
                          label: Text(endDate == null
                              ? 'End Date'
                              : formatDateWithYear(endDate!)),
                        ),
                      ),
                    ],
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.alertRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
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
                if (nameCtrl.text.trim().isEmpty) {
                  setDialogState(() => error = 'Project name is required.');
                  return;
                }
                if (startDate != null &&
                    endDate != null &&
                    endDate!.isBefore(startDate!)) {
                  setDialogState(() =>
                      error = 'End date must be on or after start date.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await widget.onUpdateProject?.call(
        name: nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
        status: status,
        startDate: startDate,
        endDate: endDate,
      );
    }
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final canManage = widget.currentRole.canManageProjectsAndSites;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Breadcrumb + Project Header
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TextButton.icon(
                    onPressed: widget.onBack,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 4),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: const Text('Projects'),
                  ),
                  Text(' / ',
                      style: TextStyle(color: AppColors.textMuted)),
                  Text(
                    p.code,
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (canManage && widget.onUpdateProject != null) ...[
                    OutlinedButton.icon(
                      onPressed: _showEditProjectDialog,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 14),
                      label: const Text('Edit', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: p.status.bgColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      p.status.label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: p.status.fgColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                p.name,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (p.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  p.description,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  _TabPill(
                    label: 'Tasks (${widget.tasks.length})',
                    selected: _tabIndex == 0,
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: 'Sites (${widget.sites.length})',
                    selected: _tabIndex == 1,
                    onTap: () => setState(() => _tabIndex = 1),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: 'People (${p.members.length})',
                    selected: _tabIndex == 2,
                    onTap: () => setState(() => _tabIndex = 2),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(),

        // Tab Body
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: switch (_tabIndex) {
              0 => TasksTablePanel(
                  tasks: widget.tasks,
                  sites: widget.sites,
                  projects: [p],
                  selectedTaskId: null,
                  statusFilter: null,
                  lockedProjectCode: p.code,
                  onStatusFilterChanged: (_) {},
                  onSelectTask: widget.onOpenTask,
                  onUpdateTaskStatus: widget.onUpdateTaskStatus,
                  onCreateTask: widget.onCreateTaskInProject,
                  currentUser: widget.currentUser,
                  canCreateTask: canManage,
                ),
              1 => _buildSitesTab(canManage: canManage),
              _ => _buildPeopleTab(canManage: canManage),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSitesTab({required bool canManage}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Project Sites (${widget.sites.length})',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            if (canManage)
              FilledButton.icon(
                onPressed: widget.onCreateSiteInProject,
                icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                label: const Text('Add Site'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: widget.sites.isEmpty
              ? Center(
                  child: Text(
                    'No sites linked to this project yet (in-house project).',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.separated(
                  itemCount: widget.sites.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final site = widget.sites[index];
                    final siteTasksCount = widget.tasks
                        .where((t) => t.siteId == site.id)
                        .length;
                    return Material(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(5),
                      child: InkWell(
                        onTap: () => widget.onOpenSite(site),
                        borderRadius: BorderRadius.circular(5),
                        hoverColor: AppColors.rowHover,
                        child: Container(
                          padding: const EdgeInsets.all(14),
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
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Icon(Icons.location_on_outlined,
                                    color: AppColors.primary, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      site.name,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${formatFullDateTime(site.scheduledAt)}${site.address != null ? ' · ${site.address}' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.tabular(
                                        TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              _MiniStat(
                                icon: Icons.people_outline,
                                text: '${site.assignedPeople.length}',
                              ),
                              const SizedBox(width: 12),
                              _MiniStat(
                                icon: Icons.directions_walk_rounded,
                                text: '${site.visits.length} visits',
                              ),
                              const SizedBox(width: 12),
                              _MiniStat(
                                icon: Icons.check_box_outlined,
                                text: '$siteTasksCount tasks',
                              ),
                              const SizedBox(width: 6),
                              Icon(Icons.chevron_right_rounded,
                                  color: AppColors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPeopleTab({required bool canManage}) {
    final members = widget.project.members;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'People Assigned to ${widget.project.code} (${members.length})',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (canManage)
                  PopupMenuButton<TeamMember>(
                    tooltip: 'Add or remove project members',
                    onSelected: widget.onToggleProjectMember,
                    itemBuilder: (_) => kWorkspaceMembers.map((m) {
                      final assigned = members.contains(m);
                      return PopupMenuItem<TeamMember>(
                        value: m,
                        child: Row(
                          children: [
                            Icon(
                              assigned
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded,
                              size: 18,
                              color: assigned
                                  ? AppColors.primary
                                  : AppColors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('${m.name} · ${m.orgRole.label}'),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person_add_alt_1_outlined,
                              size: 16, color: AppColors.primary),
                          SizedBox(width: 6),
                          Text(
                            'Manage People',
                            style: TextStyle(
                              fontSize: 12.5,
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
          const Divider(),
          Expanded(
            child: ListView.separated(
              itemCount: members.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final m = members[index];
                final isOwner = m == widget.project.owner;
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: isOwner
                            ? AppColors.primary
                            : AppColors.primarySoft,
                        child: Text(
                          m.initials,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isOwner ? Colors.white : AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              m.role,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          isOwner ? 'OWNER' : m.orgRole.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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

class _TeamMemberMultiSelectDropdown extends StatelessWidget {
  const _TeamMemberMultiSelectDropdown({
    required this.members,
    required this.selected,
    required this.searchController,
    required this.isExpanded,
    required this.onToggleExpand,
    required this.onSearchChanged,
    required this.onToggleMember,
  });

  final List<TeamMember> members;
  final Set<TeamMember> selected;
  final TextEditingController searchController;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onSearchChanged;
  final ValueChanged<TeamMember> onToggleMember;

  @override
  Widget build(BuildContext context) {
    final selectedList = members.where(selected.contains).toList();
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
        if (selectedList.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: selectedList.map((m) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        m.initials,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      m.name,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: () => onToggleMember(m),
                      borderRadius: BorderRadius.circular(10),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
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
              hintStyle: TextStyle(
                fontSize: 13,
                color: AppColors.textMuted,
              ),
              prefixIcon: Icon(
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
                      icon: Icon(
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
            constraints: const BoxConstraints(maxHeight: 220),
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
                      style: TextStyle(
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
                      final isSelected = selected.contains(m);
                      return InkWell(
                        onTap: () => onToggleMember(m),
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
                                      style: TextStyle(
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
