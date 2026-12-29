import 'dart:convert';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'member_suggestion_input.dart';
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
    List<TeamMember> assignees,
    List<String> subtaskTitles,
    required TaskPriority priority,
    required TaskStatus status,
    String? siteId,
    String? parentTaskId,
    DateTime? startDate,
    DateTime? dueDate,
  }) onCreateTask,
}) async {
  final titleCtrl = TextEditingController();
  final descQuillCtrl = QuillController.basic();
  final descFocusNode = FocusNode();
  final descScrollCtrl = ScrollController();
  final subtaskCtrl = TextEditingController();
  final pendingSubtasks = <String>[];
  var isAddingSubtask = false;

  String? selectedProjectCode = lockedProjectCode ??
      (initialProjectCode != null &&
              projects.any((p) => p.code == initialProjectCode)
          ? initialProjectCode
          : (projects.isNotEmpty ? projects.first.code : null));
  String? selectedSiteId;
  String? selectedParentTaskId;
  final selectedAssignees = <TeamMember>{currentUser};
  var selectedPriority = TaskPriority.medium;
  var selectedStatus = initialStatus;
  DateTime? startDate;
  DateTime? dueDate = DateTime.now().add(const Duration(days: 3));
  String? validationError;
  var descEditorOpen = false;
  List<dynamic>? savedDescDelta;

  final created = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final size = MediaQuery.sizeOf(ctx);
          final isWide = size.width >= 820;
          final ProjectItem? proj = selectedProjectCode == null
              ? null
              : projects
                  .where((p) => p.code == selectedProjectCode)
                  .firstOrNull;
          final projSites = proj == null
              ? <ProjectSite>[]
              : sites.where((s) => s.projectId == proj.id).toList();
          if (selectedSiteId != null &&
              !projSites.any((s) => s.id == selectedSiteId)) {
            selectedSiteId = null;
          }
          final parentCandidates = proj == null
              ? existingTasks.where((t) => t.parentTaskId == null).toList()
              : existingTasks
                  .where((t) => t.projectId == proj.id && t.parentTaskId == null)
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
                const SizedBox(height: 6),
                if (!descEditorOpen)
                  InkWell(
                    onTap: () {
                      savedDescDelta = descQuillCtrl.document.toDelta().toJson();
                      setModalState(() => descEditorOpen = true);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        descFocusNode.requestFocus();
                      });
                    },
                    borderRadius: BorderRadius.circular(5),
                    hoverColor: AppColors.surfaceSubtle,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      child: Text(
                        descQuillCtrl.document.toPlainText().trim().isEmpty
                            ? 'Add a description...'
                            : descQuillCtrl.document.toPlainText().trim(),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: descQuillCtrl.document
                                  .toPlainText()
                                  .trim()
                                  .isEmpty
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.45),
                        width: 1.2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          color: AppColors.surfaceSubtle,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          child: QuillSimpleToolbar(
                            controller: descQuillCtrl,
                            config: const QuillSimpleToolbarConfig(
                              multiRowsDisplay: false,
                              toolbarSectionSpacing: 2,
                              toolbarIconAlignment: WrapAlignment.start,
                              buttonOptions: QuillSimpleToolbarButtonOptions(
                                base: QuillToolbarBaseButtonOptions(
                                    iconSize: 14),
                              ),
                              showFontFamily: false,
                              showFontSize: false,
                              showSubscript: false,
                              showSuperscript: false,
                              showSearchButton: false,
                              showAlignmentButtons: false,
                              showColorButton: false,
                              showBackgroundColorButton: false,
                              showStrikeThrough: false,
                              showIndent: false,
                              showInlineCode: true,
                              showCodeBlock: true,
                              showQuote: true,
                              showListCheck: true,
                              showHeaderStyle: true,
                              showLink: true,
                              showUndo: true,
                              showRedo: true,
                              showClearFormat: true,
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: QuillEditor.basic(
                            controller: descQuillCtrl,
                            focusNode: descFocusNode,
                            scrollController: descScrollCtrl,
                            config: QuillEditorConfig(
                              placeholder: 'Add a description...',
                              autoFocus: true,
                              minHeight: 100,
                              maxHeight: 200,
                              padding: const EdgeInsets.only(bottom: 8),
                              customStyles: DefaultStyles(
                                paragraph: DefaultTextBlockStyle(
                                  TextStyle(
                                    fontSize: 13.5,
                                    height: 1.45,
                                    color: AppColors.textPrimary,
                                  ),
                                  HorizontalSpacing.zero,
                                  VerticalSpacing.zero,
                                  VerticalSpacing.zero,
                                  null,
                                ),
                                placeHolder: DefaultTextBlockStyle(
                                  TextStyle(
                                    fontSize: 13.5,
                                    height: 1.45,
                                    color: AppColors.textMuted,
                                  ),
                                  HorizontalSpacing.zero,
                                  VerticalSpacing.zero,
                                  VerticalSpacing.zero,
                                  null,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(
                                height: 34,
                                child: FilledButton(
                                  onPressed: () {
                                    savedDescDelta = descQuillCtrl.document
                                        .toDelta()
                                        .toJson();
                                    descFocusNode.unfocus();
                                    setModalState(() => descEditorOpen = false);
                                  },
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14),
                                  ),
                                  child: const Text('Save',
                                      style: TextStyle(fontSize: 13)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 34,
                                child: OutlinedButton(
                                  onPressed: () {
                                    descQuillCtrl.document =
                                        savedDescDelta != null
                                            ? Document.fromJson(savedDescDelta!)
                                            : Document();
                                    descFocusNode.unfocus();
                                    setModalState(() => descEditorOpen = false);
                                  },
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14),
                                  ),
                                  child: const Text('Cancel',
                                      style: TextStyle(fontSize: 13)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 18),
                Text(
                  pendingSubtasks.isEmpty
                      ? 'Subtasks'
                      : 'Subtasks (${pendingSubtasks.length})',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (pendingSubtasks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < pendingSubtasks.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            child: Row(
                              children: [
                                Icon(Icons.subdirectory_arrow_right_rounded,
                                    size: 15, color: AppColors.textMuted),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    pendingSubtasks[i],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: () => setModalState(
                                      () => pendingSubtasks.removeAt(i)),
                                  borderRadius: BorderRadius.circular(5),
                                  child: Icon(Icons.close_rounded,
                                      size: 15, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                if (!isAddingSubtask)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      onTap: () => setModalState(() => isAddingSubtask = true),
                      borderRadius: BorderRadius.circular(5),
                      hoverColor: AppColors.surfaceSubtle,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        child: Text(
                          'Add subtask',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: TextField(
                            controller: subtaskCtrl,
                            autofocus: true,
                            expands: true,
                            maxLines: null,
                            minLines: null,
                            textAlignVertical: TextAlignVertical.center,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(fontSize: 13),
                            onSubmitted: (_) {
                              final t = subtaskCtrl.text.trim();
                              if (t.isNotEmpty) {
                                setModalState(() {
                                  pendingSubtasks.add(t);
                                  subtaskCtrl.clear();
                                });
                              }
                            },
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'What needs to be done?',
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 0),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 36,
                        child: FilledButton(
                          onPressed: () {
                            final t = subtaskCtrl.text.trim();
                            if (t.isEmpty) return;
                            setModalState(() {
                              pendingSubtasks.add(t);
                              subtaskCtrl.clear();
                              isAddingSubtask = false;
                            });
                          },
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: const Text('Add',
                              style: TextStyle(fontSize: 13)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        height: 36,
                        child: OutlinedButton(
                          onPressed: () {
                            subtaskCtrl.clear();
                            setModalState(() => isAddingSubtask = false);
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(fontSize: 13)),
                        ),
                      ),
                    ],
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
                    itemBuilder: (_) => kBoardActiveTaskStatuses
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
                        child: Builder(
                          builder: (_) {
                            final priorityIcon = switch (selectedPriority) {
                              TaskPriority.urgent =>
                                Icons.keyboard_double_arrow_up_rounded,
                              TaskPriority.high =>
                                Icons.keyboard_arrow_up_rounded,
                              TaskPriority.medium => Icons.drag_handle_rounded,
                              TaskPriority.low =>
                                Icons.keyboard_arrow_down_rounded,
                            };
                            final selectedSite = selectedSiteId == null
                                ? null
                                : projSites
                                    .where((s) => s.id == selectedSiteId)
                                    .firstOrNull;
                            final isMeAssigned =
                                selectedAssignees.contains(currentUser);

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Assignee (text-only input box with floating pop-out suggestions + Assign to me)
                                _DetailFieldRow(
                                  label: 'Assignee',
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      MemberSuggestionInput(
                                        members: kWorkspaceMembers,
                                        selected: selectedAssignees,
                                        singleSelect: false,
                                        dense: true,
                                        borderless: true,
                                        hintText: selectedAssignees.isEmpty
                                            ? 'Unassigned (type name...)'
                                            : 'Add assignee...',
                                        onToggleMember: (m) {
                                          setModalState(() {
                                            if (selectedAssignees.contains(m)) {
                                              selectedAssignees.remove(m);
                                            } else {
                                              selectedAssignees.add(m);
                                            }
                                          });
                                        },
                                      ),
                                      if (!isMeAssigned) ...[
                                        const SizedBox(height: 2),
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(left: 4),
                                          child: InkWell(
                                            onTap: () => setModalState(() =>
                                                selectedAssignees
                                                    .add(currentUser)),
                                            child: Text(
                                              'Assign to me',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // Priority (clickable text)
                                _DetailFieldRow(
                                  label: 'Priority',
                                  child: PopupMenuButton<TaskPriority>(
                                    tooltip: 'Change priority',
                                    onSelected: (p) => setModalState(
                                        () => selectedPriority = p),
                                    itemBuilder: (_) => TaskPriority.values
                                        .map(
                                          (p) => PopupMenuItem<TaskPriority>(
                                            value: p,
                                            height: 34,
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
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 3),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(priorityIcon,
                                              size: 16,
                                              color: selectedPriority.color),
                                          const SizedBox(width: 5),
                                          Text(
                                            selectedPriority.label,
                                            style: TextStyle(
                                              fontSize: 13,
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

                                // Project (clickable text when not locked; can be Unassigned)
                                _DetailFieldRow(
                                  label: 'Project',
                                  child: lockedProjectCode != null &&
                                          proj != null
                                      ? Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 4, vertical: 3),
                                          child: Text(
                                            '${proj.code} · ${proj.name}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        )
                                      : PopupMenuButton<String>(
                                          tooltip: 'Change project',
                                          onSelected: (code) {
                                            setModalState(() {
                                              if (code == '__unassigned__') {
                                                selectedProjectCode = null;
                                                selectedSiteId = null;
                                                return;
                                              }
                                              selectedProjectCode = code;
                                              final nextSites = sites
                                                  .where((s) =>
                                                      s.projectCode == code)
                                                  .toList();
                                              if (selectedSiteId != null &&
                                                  !nextSites.any((s) =>
                                                      s.id == selectedSiteId)) {
                                                selectedSiteId = null;
                                              }
                                            });
                                          },
                                          itemBuilder: (_) => [
                                            PopupMenuItem<String>(
                                              value: '__unassigned__',
                                              height: 36,
                                              child: Text(
                                                'Unassigned',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight:
                                                      selectedProjectCode ==
                                                              null
                                                          ? FontWeight.w600
                                                          : FontWeight.w400,
                                                  color: selectedProjectCode ==
                                                          null
                                                      ? AppColors.primary
                                                      : AppColors.textSecondary,
                                                ),
                                              ),
                                            ),
                                            if (projects.isNotEmpty)
                                              const PopupMenuDivider(),
                                            ...projects.map(
                                              (p) => PopupMenuItem<String>(
                                                value: p.code,
                                                height: 36,
                                                child: Text(
                                                  '${p.code} · ${p.name}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: p.code ==
                                                            selectedProjectCode
                                                        ? FontWeight.w600
                                                        : FontWeight.w400,
                                                    color: p.code ==
                                                            selectedProjectCode
                                                        ? AppColors.primary
                                                        : AppColors.textPrimary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 4, vertical: 3),
                                            child: Text(
                                              proj != null
                                                  ? '${proj.code} · ${proj.name}'
                                                  : 'Unassigned',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: proj != null
                                                    ? FontWeight.w500
                                                    : FontWeight.w400,
                                                color: proj != null
                                                    ? AppColors.primary
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                                const SizedBox(height: 12),

                                // Site (clickable text)
                                _DetailFieldRow(
                                  label: 'Site',
                                  child: PopupMenuButton<String>(
                                    tooltip: 'Change site',
                                    onSelected: (val) => setModalState(() =>
                                        selectedSiteId =
                                            val == '__none__' ? null : val),
                                    itemBuilder: (_) => [
                                      PopupMenuItem<String>(
                                        value: '__none__',
                                        height: 36,
                                        child: Text(
                                          'In-house (No site)',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: selectedSiteId == null
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                            color: selectedSiteId == null
                                                ? AppColors.primary
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      ...projSites.map(
                                        (s) => PopupMenuItem<String>(
                                          value: s.id,
                                          height: 36,
                                          child: Text(
                                            s.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight:
                                                  s.id == selectedSiteId
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                              color: s.id == selectedSiteId
                                                  ? AppColors.emerald
                                                  : AppColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 3),
                                      child: Text(
                                        selectedSite?.name ??
                                            'In-house (No site)',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: selectedSite != null
                                              ? FontWeight.w500
                                              : FontWeight.w400,
                                          color: selectedSite != null
                                              ? AppColors.emerald
                                              : AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // Due date (clickable value opens calendar)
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
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 3),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.calendar_today_outlined,
                                              size: 13.5,
                                              color: AppColors.textSecondary),
                                          const SizedBox(width: 6),
                                          Text(
                                            dueDate == null
                                                ? 'None'
                                                : formatDateWithYear(dueDate!),
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: dueDate == null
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

                                // Start date (clickable value opens calendar)
                                _DetailFieldRow(
                                  label: 'Start date',
                                  child: InkWell(
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: ctx,
                                        initialDate:
                                            startDate ?? DateTime.now(),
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
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 3),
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
                                                : formatDateWithYear(
                                                    startDate!),
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: startDate != null
                                                  ? FontWeight.w500
                                                  : FontWeight.w400,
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
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 3),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 11,
                                          backgroundColor:
                                              AppColors.primarySoft,
                                          child: Text(
                                            currentUser.initials,
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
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
                                ),
                              ],
                            );
                          },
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
                          proj?.code ?? 'Unassigned',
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
    final plain = descQuillCtrl.document.toPlainText().trim();
    final ops = descQuillCtrl.document.toDelta().toJson();
    final hasRichFormatting = ops.any((op) =>
        op is Map &&
        op['attributes'] is Map &&
        (op['attributes'] as Map).isNotEmpty);
    final desc = plain.isEmpty
        ? null
        : (hasRichFormatting ? jsonEncode(ops) : plain);
    final assigneeList = selectedAssignees.toList();
    if (subtaskCtrl.text.trim().isNotEmpty) {
      pendingSubtasks.add(subtaskCtrl.text.trim());
    }
    onCreateTask(
      title: titleCtrl.text.trim(),
      description: desc,
      projectCode: selectedProjectCode ?? '',
      assignee: assigneeList.isNotEmpty ? assigneeList.first.name : '',
      assignees: assigneeList,
      subtaskTitles: List<String>.from(pendingSubtasks),
      priority: selectedPriority,
      status: selectedStatus,
      siteId: selectedSiteId,
      parentTaskId: selectedParentTaskId,
      startDate: startDate,
      dueDate: dueDate,
    );
  }

  titleCtrl.dispose();
  descQuillCtrl.dispose();
  descFocusNode.dispose();
  descScrollCtrl.dispose();
  subtaskCtrl.dispose();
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: child),
      ],
    );
  }
}
