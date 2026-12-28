import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'tasks_table_panel.dart';

/// Opens a Jira-style subtle-but-defined Create Task popup modal.
/// Works responsively on both desktop (2-column modal) and mobile (single-column modal).
Future<void> showCreateTaskModal({
  required BuildContext context,
  required List<ProjectItem> projects,
  required List<ProjectSite> sites,
  required List<WorkTask> existingTasks,
  required TeamMember currentUser,
  String? initialProjectCode,
  String? lockedProjectCode,
  TaskStatus initialStatus = TaskStatus.todo,
  required void Function({
    required String title,
    String? description,
    required String projectCode,
    required String assignee,
    required TaskPriority priority,
    required TaskStatus status,
    String? siteId,
    String? parentTaskId,
    DateTime? startDate,
    DateTime? dueDate,
  }) onCreateTask,
}) async {
  if (projects.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Create a project first before adding tasks.')),
    );
    return;
  }

  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();

  var selectedProjectCode = lockedProjectCode ??
      (initialProjectCode != null &&
              projects.any((p) => p.code == initialProjectCode)
          ? initialProjectCode
          : projects.first.code);
  String? selectedSiteId;
  String? selectedParentTaskId;
  var selectedAssignee = currentUser.name;
  var selectedPriority = TaskPriority.medium;
  var selectedStatus = initialStatus;
  DateTime? startDate;
  DateTime? dueDate = DateTime.now().add(const Duration(days: 3));
  String? validationError;

  final created = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final size = MediaQuery.sizeOf(ctx);
          final isWide = size.width >= 820;
          final proj = projects.firstWhere(
            (p) => p.code == selectedProjectCode,
            orElse: () => projects.first,
          );
          final projSites =
              sites.where((s) => s.projectId == proj.id).toList();
          if (selectedSiteId != null &&
              !projSites.any((s) => s.id == selectedSiteId)) {
            selectedSiteId = null;
          }
          final parentCandidates = existingTasks
              .where((t) => t.projectId == proj.id)
              .toList();
          if (selectedParentTaskId != null &&
              !parentCandidates.any((t) => t.id == selectedParentTaskId)) {
            selectedParentTaskId = null;
          }

          Widget buildLeftColumn() {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  maxLength: 250,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Task summary...',
                    hintStyle: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.symmetric(vertical: 4),
                  ),
                  onChanged: (_) {
                    if (validationError != null) {
                      setModalState(() => validationError = null);
                    }
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'Description',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: TextField(
                    controller: descCtrl,
                    minLines: 4,
                    maxLines: 8,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.textPrimary,
                      height: 1.45,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Add a description...',
                      hintStyle: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.textMuted,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.all(12),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Parent work item',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: selectedParentTaskId,
                  isDense: true,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.surfaceSubtle,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'None (Top-level task)',
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ),
                    ...parentCandidates.map(
                      (t) => DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text(
                          '${t.code} · ${t.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) =>
                      setModalState(() => selectedParentTaskId = v),
                ),
              ],
            );
          }

          Widget buildRightColumn() {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Status pill dropdown (Jira style)
                Align(
                  alignment: Alignment.centerLeft,
                  child: PopupMenuButton<TaskStatus>(
                    tooltip: 'Set initial status',
                    onSelected: (s) => setModalState(() => selectedStatus = s),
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
                      status: selectedStatus,
                      showCaret: true,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Bordered Jira-style Details card
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(14, 11, 14, 10),
                        child: Text(
                          'Details',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Assignee + "Assign to me"
                            _DetailFieldRow(
                              label: 'Assignee',
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  DropdownButtonFormField<String>(
                                    initialValue: kWorkspaceMembers.any(
                                            (m) => m.name == selectedAssignee)
                                        ? selectedAssignee
                                        : kWorkspaceMembers.first.name,
                                    isDense: true,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 7),
                                    ),
                                    items: kWorkspaceMembers
                                        .map(
                                          (m) => DropdownMenuItem(
                                            value: m.name,
                                            child: Text(
                                              m.name,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  const TextStyle(fontSize: 13),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) {
                                      if (v != null) {
                                        setModalState(
                                            () => selectedAssignee = v);
                                      }
                                    },
                                  ),
                                  if (selectedAssignee != currentUser.name) ...[
                                    const SizedBox(height: 4),
                                    InkWell(
                                      onTap: () => setModalState(() =>
                                          selectedAssignee = currentUser.name),
                                      child: Text(
                                        'Assign to me',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Priority
                            _DetailFieldRow(
                              label: 'Priority',
                              child: DropdownButtonFormField<TaskPriority>(
                                initialValue: selectedPriority,
                                isDense: true,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 7),
                                ),
                                items: TaskPriority.values
                                    .map(
                                      (p) => DropdownMenuItem(
                                        value: p,
                                        child: Text(
                                          p.label,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: p.color,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setModalState(() => selectedPriority = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Project
                            _DetailFieldRow(
                              label: 'Project',
                              child: lockedProjectCode != null
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: AppColors.primarySoft,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        '${proj.code} · ${proj.name}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    )
                                  : DropdownButtonFormField<String>(
                                      initialValue: selectedProjectCode,
                                      isDense: true,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                        contentPadding: EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 7),
                                      ),
                                      items: projects
                                          .map(
                                            (p) => DropdownMenuItem(
                                              value: p.code,
                                              child: Text(
                                                '${p.code} · ${p.name}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 13),
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (v) {
                                        if (v != null) {
                                          setModalState(
                                              () => selectedProjectCode = v);
                                        }
                                      },
                                    ),
                            ),
                            const SizedBox(height: 12),

                            // Site
                            _DetailFieldRow(
                              label: 'Site',
                              child: DropdownButtonFormField<String?>(
                                initialValue: selectedSiteId,
                                isDense: true,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 7),
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(
                                      'In-house (No site)',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                  ),
                                  ...projSites.map(
                                    (s) => DropdownMenuItem<String?>(
                                      value: s.id,
                                      child: Text(
                                        s.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setModalState(() => selectedSiteId = v),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Due date
                            _DetailFieldRow(
                              label: 'Due date',
                              child: InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: dueDate ??
                                        startDate ??
                                        DateTime.now(),
                                    firstDate: startDate ?? DateTime(2020),
                                    lastDate: DateTime(2035),
                                  );
                                  if (picked != null) {
                                    setModalState(() {
                                      dueDate = picked;
                                      validationError = null;
                                    });
                                  }
                                },
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.event_outlined,
                                          size: 14,
                                          color: AppColors.textSecondary),
                                      const SizedBox(width: 6),
                                      Text(
                                        dueDate == null
                                            ? 'None'
                                            : formatDateWithYear(dueDate!),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Start date
                            _DetailFieldRow(
                              label: 'Start date',
                              child: InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: startDate ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2035),
                                  );
                                  if (picked != null) {
                                    setModalState(() {
                                      startDate = picked;
                                      if (dueDate != null &&
                                          dueDate!.isBefore(picked)) {
                                        dueDate = picked;
                                      }
                                      validationError = null;
                                    });
                                  }
                                },
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.calendar_today_outlined,
                                          size: 13.5,
                                          color: AppColors.textSecondary),
                                      const SizedBox(width: 6),
                                      Text(
                                        startDate == null
                                            ? 'None'
                                            : formatDateWithYear(startDate!),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: startDate == null
                                              ? AppColors.textMuted
                                              : AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Reporter
                            _DetailFieldRow(
                              label: 'Reporter',
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: AppColors.primarySoft,
                                    child: Text(
                                      currentUser.initials,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      currentUser.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          return Dialog(
            backgroundColor: AppColors.surface,
            surfaceTintColor: Colors.transparent,
            insetPadding: EdgeInsets.symmetric(
              horizontal: isWide ? 40 : 12,
              vertical: isWide ? 28 : 16,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
              side: BorderSide(color: AppColors.border),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 960,
                maxHeight: size.height * 0.88,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Modal Header Bar (Breadcrumb + Close X)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 10, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Icon(
                            Icons.check_box_outlined,
                            size: 14,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          proj.code,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('/',
                              style: TextStyle(color: AppColors.textMuted)),
                        ),
                        Text(
                          'Create Task',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(ctx).pop(false),
                          icon: Icon(Icons.close_rounded,
                              size: 20, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // Scrollable Body
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(isWide ? 24 : 16),
                      child: isWide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 6, child: buildLeftColumn()),
                                const SizedBox(width: 28),
                                Expanded(flex: 4, child: buildRightColumn()),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                buildLeftColumn(),
                                const SizedBox(height: 20),
                                buildRightColumn(),
                              ],
                            ),
                    ),
                  ),

                  const Divider(height: 1),
                  // Footer Actions
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    child: Row(
                      children: [
                        if (validationError != null)
                          Expanded(
                            child: Text(
                              validationError!,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.alertRed,
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () {
                            if (titleCtrl.text.trim().isEmpty) {
                              setModalState(() =>
                                  validationError = 'Task summary is required.');
                              return;
                            }
                            if (startDate != null &&
                                dueDate != null &&
                                dueDate!.isBefore(startDate!)) {
                              setModalState(() => validationError =
                                  'Due date must be on or after start date.');
                              return;
                            }
                            Navigator.of(ctx).pop(true);
                          },
                          child: const Text('Create Task'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  if (created == true) {
    final desc = descCtrl.text.trim();
    onCreateTask(
      title: titleCtrl.text.trim(),
      description: desc.isEmpty ? null : desc,
      projectCode: selectedProjectCode,
      assignee: selectedAssignee,
      priority: selectedPriority,
      status: selectedStatus,
      siteId: selectedSiteId,
      parentTaskId: selectedParentTaskId,
      startDate: startDate,
      dueDate: dueDate,
    );
  }

  titleCtrl.dispose();
  descCtrl.dispose();
}

class _DetailFieldRow extends StatelessWidget {
  const _DetailFieldRow({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: child),
      ],
    );
  }
}
