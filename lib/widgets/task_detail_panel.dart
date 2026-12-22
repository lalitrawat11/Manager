import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'tasks_table_panel.dart';

/// Full dedicated Atlassian Jira / Linear style Task Detail Page:
/// - Breadcrumb header (`← Tasks / OPS-101`)
/// - Desktop 2-column layout: Left = Title, Description, Attachments, Rich-Text Comments;
///   Right = Properties sidebar (Status, Priority, Project, People working on it, Dates & Time)
/// - Mobile single-column stacked full screen
class TaskDetailPanel extends StatefulWidget {
  const TaskDetailPanel({
    super.key,
    required this.task,
    required this.onBack,
    required this.onStatusChanged,
    required this.onPriorityChanged,
    required this.onToggleCollaborator,
    required this.onAddComment,
    required this.onUpdateComment,
    required this.onDeleteComment,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
    this.onOpenProject,
    this.onOpenSite,
    this.backLabel = 'Tasks',
  });

  final WorkTask task;
  final VoidCallback onBack;
  final ValueChanged<TaskStatus> onStatusChanged;
  final ValueChanged<TaskPriority> onPriorityChanged;
  final ValueChanged<TeamMember> onToggleCollaborator;
  final ValueChanged<List<dynamic>> onAddComment;
  final void Function(String commentId, List<dynamic> deltaJson)
      onUpdateComment;
  final ValueChanged<String> onDeleteComment;
  final ValueChanged<AttachedDocument> onAddAttachment;
  final ValueChanged<String> onRemoveAttachment;
  final VoidCallback? onOpenProject;
  final VoidCallback? onOpenSite;
  final String backLabel;

  @override
  State<TaskDetailPanel> createState() => _TaskDetailPanelState();
}

class _TaskDetailPanelState extends State<TaskDetailPanel> {
  bool _isComposerOpen = false;
  bool _showMarkdownPreview = false;
  String? _editingCommentId;

  QuillController? _composerController;
  final FocusNode _composerFocusNode = FocusNode();
  final ScrollController _composerScrollController = ScrollController();

  @override
  void didUpdateWidget(covariant TaskDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.id != widget.task.id) {
      _closeComposer();
    }
  }

  @override
  void dispose() {
    _composerController?.dispose();
    _composerFocusNode.dispose();
    _composerScrollController.dispose();
    super.dispose();
  }

  void _openNewCommentComposer() {
    _composerController?.dispose();
    _composerController = QuillController.basic();
    setState(() {
      _editingCommentId = null;
      _isComposerOpen = true;
      _showMarkdownPreview = false;
    });
  }

  void _openEditCommentComposer(TaskComment comment) {
    _composerController?.dispose();
    _composerController = QuillController(
      document: Document.fromJson(comment.deltaJson),
      selection: const TextSelection.collapsed(offset: 0),
    );
    setState(() {
      _editingCommentId = comment.id;
      _isComposerOpen = true;
      _showMarkdownPreview = false;
    });
  }

  void _closeComposer() {
    _composerController?.dispose();
    _composerController = null;
    if (mounted) {
      setState(() {
        _isComposerOpen = false;
        _editingCommentId = null;
        _showMarkdownPreview = false;
      });
    }
  }

  void _submitComment() {
    final ctrl = _composerController;
    if (ctrl == null) return;
    if (ctrl.document.toPlainText().trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Comment cannot be empty.'),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    final ops = ctrl.document.toDelta().toJson();
    if (_editingCommentId != null) {
      widget.onUpdateComment(_editingCommentId!, ops);
    } else {
      widget.onAddComment(ops);
    }
    _closeComposer();
  }

  Future<void> _pickAndUploadDocuments() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return;

    for (final file in files) {
      final sizeBytes = file.lengthSync() ?? await file.length() ?? 0;
      final doc = AttachedDocument(
        id: 'upload-${DateTime.now().microsecondsSinceEpoch}-${file.name}',
        fileName: file.name,
        sizeBytes: sizeBytes,
        mimeType: _inferMime(file.extension),
        uploadedBy: 'Lalit Rawat',
        uploadedAt: DateTime.now(),
        uploadState: UploadState.requestingUrl,
        progress: 0.2,
      );
      widget.onAddAttachment(doc);
      unawaited(_simulatePresignedUpload(doc));
    }
  }

  Future<void> _simulatePresignedUpload(AttachedDocument doc) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    setState(() {
      doc.uploadState = UploadState.uploading;
      doc.progress = 0.65;
    });
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    setState(() {
      doc.uploadState = UploadState.ready;
      doc.progress = 1.0;
    });
  }

  String _inferMime(String? ext) {
    return switch ((ext ?? '').toLowerCase()) {
      'pdf' => 'application/pdf',
      'doc' || 'docx' => 'application/msword',
      'xls' || 'xlsx' || 'csv' => 'text/spreadsheet',
      'png' || 'jpg' || 'jpeg' || 'webp' => 'image/${ext!.toLowerCase()}',
      'txt' || 'md' => 'text/plain',
      _ => 'application/octet-stream',
    };
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Breadcrumb bar (Linear / Jira full issue page header)
            Container(
              color: AppColors.surface,
              padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 24 : 14, vertical: 10),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: widget.onBack,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: Text(widget.backLabel),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('/',
                        style: TextStyle(color: AppColors.textMuted)),
                  ),
                  Text(
                    task.projectCode,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('/',
                        style: TextStyle(color: AppColors.textMuted)),
                  ),
                  Text(
                    task.code,
                    style: AppTypography.tabular(
                      const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (isWide)
                    Text(
                      'Updated ${formatFullDateTime(task.updatedAt)} · v${task.version}',
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(),

            // Full Issue Page Body
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left main column: Title, Description, Attachments, Rich-Text Comments
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 32, vertical: 24),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 780),
                                child: _buildMainContent(task),
                              ),
                            ),
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        // Right Properties Sidebar (People working on it, Status, Dates & Time)
                        SizedBox(
                          width: 320,
                          child: Container(
                            color: AppColors.surface,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: _buildPropertiesSidebar(task),
                            ),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(1),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: _buildMainContent(task),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(1),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: _buildPropertiesSidebar(task),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMainContent(WorkTask task) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Ticket Title
        SelectionArea(
          child: Text(
            task.title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.3,
              letterSpacing: -0.3,
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Description
        const Text(
          'Description',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(1),
            border: Border.all(color: AppColors.border),
          ),
          child: SelectionArea(
            child: Text(
              task.description,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
                height: 1.55,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Attachments
        Row(
          children: [
            Expanded(
              child: Text(
                'Attachments (${task.attachments.length})',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _pickAndUploadDocuments,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.borderStrong),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              icon: const Icon(Icons.attach_file_rounded, size: 16),
              label: const Text('Attach file'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (task.attachments.isEmpty)
          InkWell(
            onTap: _pickAndUploadDocuments,
            borderRadius: BorderRadius.circular(1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(1),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                children: [
                  Icon(Icons.cloud_upload_outlined,
                      size: 18, color: AppColors.textMuted),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No files attached yet. Click to upload PDF, DOCX, XLSX, or screenshots.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: task.attachments.map((att) {
              final isReady = att.uploadState == UploadState.ready;
              return Container(
                constraints: const BoxConstraints(maxWidth: 260),
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(1),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _iconForMime(att.mimeType),
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            att.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            isReady
                                ? '${formatFileSize(att.sizeBytes)} · ${att.uploadedBy}'
                                : att.uploadState.label,
                            style: AppTypography.tabular(
                              TextStyle(
                                fontSize: 11,
                                color: isReady
                                    ? AppColors.textMuted
                                    : AppColors.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: () => widget.onRemoveAttachment(att.id),
                      borderRadius: BorderRadius.circular(1),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.close,
                            size: 14, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),

        const SizedBox(height: 26),
        const Divider(),
        const SizedBox(height: 20),

        // Jira Activity / Comments Section
        Text(
          'Comments (${task.comments.length})',
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 14),

        if (!_isComposerOpen)
          Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary,
                child: Text(
                  'LR',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: _openNewCommentComposer,
                  borderRadius: BorderRadius.circular(1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(1),
                      border: Border.all(color: AppColors.borderStrong),
                    ),
                    child: const Text(
                      'Add a comment...',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          _buildRichTextComposer(),

        const SizedBox(height: 18),

        if (task.comments.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No comments yet. Click "Add a comment..." above to start the thread.',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          )
        else
          ...task.comments.map(
            (comment) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _CommentItemCard(
                key: ValueKey(
                    '${comment.id}-${comment.updatedAt?.microsecondsSinceEpoch ?? 0}'),
                comment: comment,
                onEdit: () => _openEditCommentComposer(comment),
                onDelete: () => widget.onDeleteComment(comment.id),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPropertiesSidebar(WorkTask task) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'DETAILS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textMuted,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 14),

        // Status
        _SidebarPropRow(
          label: 'Status',
          child: PopupMenuButton<TaskStatus>(
            tooltip: 'Change status',
            onSelected: widget.onStatusChanged,
            itemBuilder: (_) => TaskStatus.values
                .map(
                  (s) => PopupMenuItem<TaskStatus>(
                    value: s,
                    height: 36,
                    child: JiraStatusLozenge(status: s),
                  ),
                )
                .toList(),
            child: JiraStatusLozenge(status: task.status, showCaret: true),
          ),
        ),
        const SizedBox(height: 12),

        // Priority
        _SidebarPropRow(
          label: 'Priority',
          child: PopupMenuButton<TaskPriority>(
            tooltip: 'Change priority',
            onSelected: widget.onPriorityChanged,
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(1),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    task.priority.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: task.priority.color,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.keyboard_arrow_down_rounded,
                      size: 15, color: task.priority.color),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Project
        _SidebarPropRow(
          label: 'Project',
          child: InkWell(
            onTap: widget.onOpenProject,
            borderRadius: BorderRadius.circular(1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(1),
              ),
              child: Text(
                '${task.projectCode} · ${task.projectName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Site (Optional — In-house if null)
        _SidebarPropRow(
          label: 'Site',
          child: task.siteName != null
              ? InkWell(
                  onTap: widget.onOpenSite,
                  borderRadius: BorderRadius.circular(1),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldTint,
                      borderRadius: BorderRadius.circular(1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 13, color: AppColors.emerald),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            task.siteName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(1),
                  ),
                  child: const Text(
                    'In-house (No site)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
        ),

        const SizedBox(height: 18),
        const Divider(),
        const SizedBox(height: 16),

        // People Working On It
        Row(
          children: [
            Expanded(
              child: Text(
                'PEOPLE WORKING (${task.collaborators.length})',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            PopupMenuButton<TeamMember>(
              tooltip: 'Add or remove member',
              onSelected: widget.onToggleCollaborator,
              itemBuilder: (_) => kWorkspaceMembers.map((m) {
                final assigned = task.collaborators.contains(m);
                return PopupMenuItem<TeamMember>(
                  value: m,
                  height: 38,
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
                        child: Text(
                          '${m.name} (${m.role})',
                          style: const TextStyle(fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.person_add_alt_1_outlined,
                        size: 15, color: AppColors.primary),
                    SizedBox(width: 4),
                    Text(
                      'Manage',
                      style: TextStyle(
                        fontSize: 12,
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
        const SizedBox(height: 10),
        if (task.collaborators.isEmpty)
          const Text(
            'Unassigned',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          )
        else
          ...task.collaborators.asMap().entries.map((entry) {
            final idx = entry.key;
            final member = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor:
                        idx == 0 ? AppColors.primary : AppColors.primarySoft,
                    child: Text(
                      member.initials,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: idx == 0 ? Colors.white : AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          idx == 0
                              ? 'Lead Assignee · ${member.role}'
                              : member.role,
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
            );
          }),

        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 16),

        // Dates & Time Section
        const Text(
          'DATES & TIME',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textMuted,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 12),
        _DateTimeMetaRow(
          icon: Icons.event_outlined,
          label: 'Due date',
          value: formatDateWithYear(task.dueDate),
          valueColor: task.isOverdue ? AppColors.alertRed : null,
        ),
        const SizedBox(height: 10),
        _DateTimeMetaRow(
          icon: Icons.timer_outlined,
          label: 'Time logged',
          value: formatDurationHm(task.elapsedMinutes),
        ),
        const SizedBox(height: 10),
        _DateTimeMetaRow(
          icon: Icons.add_circle_outline_rounded,
          label: 'Created',
          value: formatFullDateTime(task.createdAt),
        ),
        const SizedBox(height: 10),
        _DateTimeMetaRow(
          icon: Icons.update_rounded,
          label: 'Last updated',
          value: formatFullDateTime(task.updatedAt),
        ),
      ],
    );
  }

  Widget _buildRichTextComposer() {
    final ctrl = _composerController!;
    final ops = ctrl.document.toDelta().toJson();
    final markdownPreview = deltaJsonToMarkdown(ops);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(1),
        border: Border.all(color: AppColors.primary, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_showMarkdownPreview) ...[
            Container(
              color: AppColors.surfaceSubtle,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: QuillSimpleToolbar(
                controller: ctrl,
                config: const QuillSimpleToolbarConfig(
                  multiRowsDisplay: false,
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
            const Divider(),
          ],
          if (_showMarkdownPreview)
            Container(
              constraints: const BoxConstraints(minHeight: 110, maxHeight: 220),
              padding: const EdgeInsets.all(12),
              color: AppColors.surfaceSubtle,
              child: SingleChildScrollView(
                child: SelectableText(
                  markdownPreview.isEmpty
                      ? '(empty Markdown preview)'
                      : markdownPreview,
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: QuillEditor.basic(
                controller: ctrl,
                focusNode: _composerFocusNode,
                scrollController: _composerScrollController,
                config: const QuillEditorConfig(
                  placeholder:
                      'Write a comment... (Supports bold, lists, code, links & Hindi Unicode)',
                  autoFocus: true,
                  minHeight: 110,
                  maxHeight: 220,
                  padding: EdgeInsets.only(bottom: 12),
                ),
              ),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                FilledButton(
                  onPressed: _submitComment,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                  ),
                  child: Text(
                      _editingCommentId == null ? 'Save' : 'Update comment'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _closeComposer,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                  ),
                  child: const Text('Cancel'),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(
                      () => _showMarkdownPreview = !_showMarkdownPreview),
                  icon: Icon(
                    _showMarkdownPreview
                        ? Icons.edit_outlined
                        : Icons.code_rounded,
                    size: 15,
                  ),
                  label: Text(_showMarkdownPreview ? 'Editor' : 'MD'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconForMime(String mime) {
    if (mime.contains('pdf')) return Icons.picture_as_pdf_outlined;
    if (mime.contains('image')) return Icons.image_outlined;
    if (mime.contains('spreadsheet')) return Icons.table_chart_outlined;
    return Icons.insert_drive_file_outlined;
  }
}

class _SidebarPropRow extends StatelessWidget {
  const _SidebarPropRow({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _DateTimeMetaRow extends StatelessWidget {
  const _DateTimeMetaRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.textMuted),
        const SizedBox(width: 8),
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTypography.tabular(
              TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CommentItemCard extends StatefulWidget {
  const _CommentItemCard({
    super.key,
    required this.comment,
    required this.onEdit,
    required this.onDelete,
  });

  final TaskComment comment;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_CommentItemCard> createState() => _CommentItemCardState();
}

class _CommentItemCardState extends State<_CommentItemCard> {
  late QuillController _readOnlyController;
  final FocusNode _focusNode = FocusNode(canRequestFocus: false);
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _readOnlyController = QuillController(
      document: Document.fromJson(widget.comment.deltaJson),
      selection: const TextSelection.collapsed(offset: 0),
      readOnly: true,
    );
  }

  @override
  void dispose() {
    _readOnlyController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.comment;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: AppColors.primarySoft,
          child: Text(
            c.authorInitials,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 9),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(1),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      c.authorName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      formatCommentTimestamp(c.createdAt),
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    if (c.updatedAt != null)
                      const Text(
                        '(edited)',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                QuillEditor.basic(
                  controller: _readOnlyController,
                  focusNode: _focusNode,
                  scrollController: _scrollController,
                  config: const QuillEditorConfig(
                    scrollable: false,
                    showCursor: false,
                    enableInteractiveSelection: true,
                    padding: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    InkWell(
                      onTap: widget.onEdit,
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                        child: Text(
                          'Edit',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    InkWell(
                      onTap: widget.onDelete,
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                        child: Text(
                          'Delete',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
