import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';

class BoardDisplayOptions {
  const BoardDisplayOptions({
    this.showPriority = true,
    this.showProject = true,
    this.showDueDate = true,
    this.showAssignees = true,
    this.showEmptyColumns = true,
  });

  final bool showPriority;
  final bool showProject;
  final bool showDueDate;
  final bool showAssignees;
  final bool showEmptyColumns;

  BoardDisplayOptions copyWith({
    bool? showPriority,
    bool? showProject,
    bool? showDueDate,
    bool? showAssignees,
    bool? showEmptyColumns,
  }) {
    return BoardDisplayOptions(
      showPriority: showPriority ?? this.showPriority,
      showProject: showProject ?? this.showProject,
      showDueDate: showDueDate ?? this.showDueDate,
      showAssignees: showAssignees ?? this.showAssignees,
      showEmptyColumns: showEmptyColumns ?? this.showEmptyColumns,
    );
  }
}

/// Linear + Jira inspired clean Kanban Board:
/// - Status columns (Todo, In Progress, Blocked, In Review, Done)
/// - Drag & drop cards across columns to update status live
/// - Minimalist cards with Key, Status icon, Title, Priority bars, Due date, People avatars
/// - Clicking any card opens the dedicated full Task Detail Page
class TasksKanbanBoard extends StatefulWidget {
  const TasksKanbanBoard({
    super.key,
    required this.tasks,
    required this.options,
    required this.onOpenTask,
    required this.onMoveTaskStatus,
    this.onQuickCreateInStatus,
  });

  final List<WorkTask> tasks;
  final BoardDisplayOptions options;
  final ValueChanged<WorkTask> onOpenTask;
  final void Function(WorkTask task, TaskStatus newStatus) onMoveTaskStatus;
  final ValueChanged<TaskStatus>? onQuickCreateInStatus;

  @override
  State<TasksKanbanBoard> createState() => _TasksKanbanBoardState();
}

class _BoardStage {
  const _BoardStage({
    required this.id,
    required this.label,
    required this.color,
    required this.icon,
    this.status,
    this.isDefault = false,
  });

  final String id;
  final String label;
  final Color color;
  final IconData icon;
  final TaskStatus? status; // null => custom stage
  final bool isDefault;
}

class _TasksKanbanBoardState extends State<TasksKanbanBoard> {
  final ScrollController _horizontalScroll = ScrollController();

  late final List<_BoardStage> _stages = [
    _BoardStage(
      id: 'todo',
      label: 'TO-DO',
      color: AppColors.textSecondary,
      icon: Icons.radio_button_unchecked_rounded,
      status: TaskStatus.todo,
      isDefault: true,
    ),
    _BoardStage(
      id: 'inProgress',
      label: 'Progress',
      color: AppColors.amber,
      icon: Icons.timelapse_rounded,
      status: TaskStatus.inProgress,
      isDefault: true,
    ),
    _BoardStage(
      id: 'done',
      label: 'DONE',
      color: AppColors.emerald,
      icon: Icons.check_circle_rounded,
      status: TaskStatus.done,
      isDefault: true,
    ),
  ];

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  List<WorkTask> _tasksForStage(_BoardStage stage) {
    if (stage.status != null) {
      return widget.tasks
          .where((t) => t.customStage == null && t.status == stage.status)
          .toList();
    }
    return widget.tasks.where((t) => t.customStage == stage.id).toList();
  }

  Future<void> _showAddStageDialog() async {
    final nameCtrl = TextEditingController();
    final hasBlocked = _stages.any((s) => s.status == TaskStatus.blocked);
    final hasReview = _stages.any((s) => s.status == TaskStatus.inReview);
    final blockedCount =
        widget.tasks.where((t) => t.status == TaskStatus.blocked).length;
    final reviewCount =
        widget.tasks.where((t) => t.status == TaskStatus.inReview).length;

    final result = await showDialog<_BoardStage>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        title: const Text('Add Stage'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!hasBlocked || !hasReview) ...[
                Text(
                  'BUILT-IN STAGES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!hasBlocked)
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(ctx).pop(
                          _BoardStage(
                            id: 'blocked',
                            label: 'Blocked',
                            color: AppColors.alertRed,
                            icon: Icons.error_outline_rounded,
                            status: TaskStatus.blocked,
                          ),
                        ),
                        icon: Icon(Icons.error_outline_rounded,
                            size: 16, color: AppColors.alertRed),
                        label: Text(blockedCount > 0
                            ? 'Blocked ($blockedCount)'
                            : 'Blocked'),
                      ),
                    if (!hasReview)
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(ctx).pop(
                          _BoardStage(
                            id: 'inReview',
                            label: 'In Review',
                            color: AppColors.cyanBlue,
                            icon: Icons.visibility_outlined,
                            status: TaskStatus.inReview,
                          ),
                        ),
                        icon: Icon(Icons.visibility_outlined,
                            size: 16, color: AppColors.cyanBlue),
                        label: Text(reviewCount > 0
                            ? 'In Review ($reviewCount)'
                            : 'In Review'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: nameCtrl,
                autofocus: hasBlocked && hasReview,
                decoration: const InputDecoration(
                  labelText: 'Custom Stage Name',
                  hintText: 'e.g. QA Testing, Client Approval...',
                ),
                onSubmitted: (val) {
                  final trimmed = val.trim();
                  if (trimmed.isEmpty) return;
                  Navigator.of(ctx).pop(
                    _BoardStage(
                      id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
                      label: trimmed,
                      color: AppColors.primary,
                      icon: Icons.view_column_outlined,
                    ),
                  );
                },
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
              final trimmed = nameCtrl.text.trim();
              if (trimmed.isEmpty) return;
              Navigator.of(ctx).pop(
                _BoardStage(
                  id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
                  label: trimmed,
                  color: AppColors.primary,
                  icon: Icons.view_column_outlined,
                ),
              );
            },
            child: const Text('Add Stage'),
          ),
        ],
      ),
    );

    nameCtrl.dispose();
    if (result != null && mounted) {
      setState(() => _stages.add(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleStages = _stages.where((stage) {
      if (widget.options.showEmptyColumns || stage.isDefault) return true;
      return _tasksForStage(stage).isNotEmpty;
    }).toList();

    return Scrollbar(
      controller: _horizontalScroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _horizontalScroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < visibleStages.length; i++) ...[
              if (i > 0) const SizedBox(width: 14),
              _KanbanColumn(
                stage: visibleStages[i],
                tasks: _tasksForStage(visibleStages[i]),
                options: widget.options,
                onOpenTask: widget.onOpenTask,
                onDropTask: (task) {
                  final target = visibleStages[i];
                  if (target.status != null) {
                    setState(() => task.customStage = null);
                    widget.onMoveTaskStatus(task, target.status!);
                  } else {
                    setState(() => task.customStage = target.id);
                    if (task.status == TaskStatus.done) {
                      widget.onMoveTaskStatus(task, TaskStatus.inProgress);
                    }
                  }
                },
                onQuickCreate: widget.onQuickCreateInStatus != null
                    ? () => widget.onQuickCreateInStatus!(
                          visibleStages[i].status ?? TaskStatus.todo,
                        )
                    : null,
                onRemoveStage: visibleStages[i].isDefault
                    ? null
                    : () => setState(() {
                          for (final t in _tasksForStage(visibleStages[i])) {
                            t.customStage = null;
                          }
                          _stages.removeWhere((s) => s.id == visibleStages[i].id);
                        }),
              ),
            ],
            const SizedBox(width: 14),
            Tooltip(
              message: 'Add another stage',
              child: InkWell(
                onTap: _showAddStageDialog,
                borderRadius: BorderRadius.circular(5),
                hoverColor: AppColors.primarySoft,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.borderStrong),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 22,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KanbanColumn extends StatelessWidget {
  const _KanbanColumn({
    required this.stage,
    required this.tasks,
    required this.options,
    required this.onOpenTask,
    required this.onDropTask,
    this.onQuickCreate,
    this.onRemoveStage,
  });

  final _BoardStage stage;
  final List<WorkTask> tasks;
  final BoardDisplayOptions options;
  final ValueChanged<WorkTask> onOpenTask;
  final ValueChanged<WorkTask> onDropTask;
  final VoidCallback? onQuickCreate;
  final VoidCallback? onRemoveStage;

  @override
  Widget build(BuildContext context) {
    return DragTarget<WorkTask>(
      onWillAcceptWithDetails: (details) {
        if (stage.status != null) {
          return details.data.customStage != null ||
              details.data.status != stage.status;
        }
        return details.data.customStage != stage.id;
      },
      onAcceptWithDetails: (details) => onDropTask(details.data),
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return Container(
          width: 304,
          decoration: BoxDecoration(
            color: isHovered ? AppColors.primarySoft : AppColors.sidebarBg,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: isHovered ? AppColors.primary : AppColors.border,
              width: isHovered ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Clean Linear-style column header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                child: Row(
                  children: [
                    Icon(
                      stage.icon,
                      size: 16,
                      color: stage.color,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        stage.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '${tasks.length}',
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (onRemoveStage != null)
                      IconButton(
                        tooltip: 'Remove stage',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(6),
                        icon: Icon(Icons.close_rounded,
                            size: 16, color: AppColors.textMuted),
                        onPressed: onRemoveStage,
                      ),
                  ],
                ),
              ),
              const Divider(),

              // Full-height column cards (page scrolls vertically, no nested column scroll)
              if (tasks.isEmpty)
                SizedBox(
                  height: 96,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        isHovered ? 'Drop here to move' : 'No tickets',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isHovered
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var index = 0; index < tasks.length; index++) ...[
                        if (index > 0) const SizedBox(height: 9),
                        Draggable<WorkTask>(
                          data: tasks[index],
                          feedback: Material(
                            elevation: 6,
                            borderRadius: BorderRadius.circular(5),
                            child: SizedBox(
                              width: 284,
                              child: _KanbanCard(
                                task: tasks[index],
                                options: options,
                                onTap: () {},
                              ),
                            ),
                          ),
                          childWhenDragging: Opacity(
                            opacity: 0.35,
                            child: _KanbanCard(
                              task: tasks[index],
                              options: options,
                              onTap: () {},
                            ),
                          ),
                          child: _KanbanCard(
                            task: tasks[index],
                            options: options,
                            onTap: () => onOpenTask(tasks[index]),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // Bottom "+ Create" button inside each column (Admin / Manager only)
              if (onQuickCreate != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: InkWell(
                    onTap: onQuickCreate,
                    borderRadius: BorderRadius.circular(5),
                    hoverColor: AppColors.primarySoft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded,
                              size: 17, color: AppColors.textSecondary),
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
                ),
            ],
          ),
        );
      },
    );
  }
}

class _KanbanCard extends StatelessWidget {
  const _KanbanCard({
    required this.task,
    required this.options,
    required this.onTap,
  });

  final WorkTask task;
  final BoardDisplayOptions options;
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
          constraints: const BoxConstraints(minHeight: 142),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row 1: Ticket Key + People Avatars (Linear-style)
                  Row(
                    children: [
                      Text(
                        task.code,
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (options.showAssignees &&
                          task.collaborators.isNotEmpty)
                        AvatarStack(
                          members: task.collaborators,
                          maxVisible: 2,
                          radius: 14,
                          overlap: 8,
                        ),
                    ],
                  ),
                  const SizedBox(height: 11),

                  // Row 2: Status Icon + Crisp Title
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          _statusIcon(task.status),
                          size: 14,
                          color: task.status.fgColor,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            height: 1.38,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Row 3: Compact Metadata Footer (Priority, Project, Due Date, Comments)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (options.showPriority)
                    Tooltip(
                      message: 'Priority: ${task.priority.label}',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Icon(
                          _prioritySignalIcon(task.priority),
                          size: 13,
                          color: task.priority.color,
                        ),
                      ),
                    ),
                  if (options.showProject)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        task.projectCode,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  if (task.siteName != null)
                    Container(
                      constraints: const BoxConstraints(maxWidth: 130),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: AppColors.emeraldTint,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.location_on_outlined,
                              size: 11, color: AppColors.emerald),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              task.siteName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.emerald,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (options.showDueDate)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: task.isOverdue
                            ? AppColors.alertRedTint
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        formatShortDate(task.dueDate),
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 10.5,
                            fontWeight: task.isOverdue
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: task.isOverdue
                                ? AppColors.alertRed
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  if (task.comments.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded,
                            size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 3),
                        Text(
                          '${task.comments.length}',
                          style: AppTypography.tabular(
                            TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (task.totalAttachmentCount > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.attach_file_rounded,
                            size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 2),
                        Text(
                          '${task.totalAttachmentCount}',
                          style: AppTypography.tabular(
                            TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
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

IconData _statusIcon(TaskStatus status) {
  return switch (status) {
    TaskStatus.todo => Icons.radio_button_unchecked_rounded,
    TaskStatus.inProgress => Icons.timelapse_rounded,
    TaskStatus.blocked => Icons.error_outline_rounded,
    TaskStatus.inReview => Icons.visibility_outlined,
    TaskStatus.done => Icons.check_circle_rounded,
  };
}

IconData _prioritySignalIcon(TaskPriority priority) {
  return switch (priority) {
    TaskPriority.urgent => Icons.signal_cellular_alt_rounded,
    TaskPriority.high => Icons.signal_cellular_alt_rounded,
    TaskPriority.medium => Icons.signal_cellular_alt_2_bar_rounded,
    TaskPriority.low => Icons.signal_cellular_alt_1_bar_rounded,
  };
}
