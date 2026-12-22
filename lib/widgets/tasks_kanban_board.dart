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
    required this.onQuickCreateInStatus,
  });

  final List<WorkTask> tasks;
  final BoardDisplayOptions options;
  final ValueChanged<WorkTask> onOpenTask;
  final void Function(WorkTask task, TaskStatus newStatus) onMoveTaskStatus;
  final ValueChanged<TaskStatus> onQuickCreateInStatus;

  @override
  State<TasksKanbanBoard> createState() => _TasksKanbanBoardState();
}

class _TasksKanbanBoardState extends State<TasksKanbanBoard> {
  final ScrollController _horizontalScroll = ScrollController();

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <TaskStatus, List<WorkTask>>{
      for (final s in TaskStatus.values) s: [],
    };
    for (final t in widget.tasks) {
      grouped[t.status]!.add(t);
    }

    final visibleStatuses = TaskStatus.values.where((s) {
      if (widget.options.showEmptyColumns) return true;
      return grouped[s]!.isNotEmpty;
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
            for (var i = 0; i < visibleStatuses.length; i++) ...[
              if (i > 0) const SizedBox(width: 14),
              _KanbanColumn(
                status: visibleStatuses[i],
                tasks: grouped[visibleStatuses[i]]!,
                options: widget.options,
                onOpenTask: widget.onOpenTask,
                onDropTask: (task) =>
                    widget.onMoveTaskStatus(task, visibleStatuses[i]),
                onQuickCreate: () =>
                    widget.onQuickCreateInStatus(visibleStatuses[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KanbanColumn extends StatelessWidget {
  const _KanbanColumn({
    required this.status,
    required this.tasks,
    required this.options,
    required this.onOpenTask,
    required this.onDropTask,
    required this.onQuickCreate,
  });

  final TaskStatus status;
  final List<WorkTask> tasks;
  final BoardDisplayOptions options;
  final ValueChanged<WorkTask> onOpenTask;
  final ValueChanged<WorkTask> onDropTask;
  final VoidCallback onQuickCreate;

  @override
  Widget build(BuildContext context) {
    return DragTarget<WorkTask>(
      onWillAcceptWithDetails: (details) => details.data.status != status,
      onAcceptWithDetails: (details) => onDropTask(details.data),
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return Container(
          width: 304,
          decoration: BoxDecoration(
            color: isHovered ? AppColors.primarySoft : AppColors.sidebarBg,
            borderRadius: BorderRadius.circular(1),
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
                      _statusIcon(status),
                      size: 16,
                      color: status.fgColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      status.label,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '${tasks.length}',
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Add task to ${status.label}',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                      icon: const Icon(Icons.add_rounded,
                          size: 18, color: AppColors.textSecondary),
                      onPressed: onQuickCreate,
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
                            borderRadius: BorderRadius.circular(1),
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
      borderRadius: BorderRadius.circular(1),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(1),
        hoverColor: AppColors.rowHover,
        child: Container(
          constraints: const BoxConstraints(minHeight: 142),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(1),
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
                          const TextStyle(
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
                          style: const TextStyle(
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
                          borderRadius: BorderRadius.circular(1),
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
                        borderRadius: BorderRadius.circular(1),
                      ),
                      child: Text(
                        task.projectCode,
                        style: const TextStyle(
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
                        borderRadius: BorderRadius.circular(1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_outlined,
                              size: 11, color: AppColors.emerald),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              task.siteName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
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
                        borderRadius: BorderRadius.circular(1),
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
                        const Icon(Icons.chat_bubble_outline_rounded,
                            size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 3),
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
                    ),
                  if (task.totalAttachmentCount > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.attach_file_rounded,
                            size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 2),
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
