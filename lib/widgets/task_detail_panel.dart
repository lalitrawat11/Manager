import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'member_suggestion_input.dart';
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
    this.onDueDateChanged,
    this.onElapsedMinutesChanged,
    this.onDescriptionChanged,
    this.onProjectChanged,
    this.projects = const [],
    this.onOpenAttachment,
    this.onOpenProject,
    this.onOpenSite,
    this.subtasks = const [],
    this.onOpenSubtask,
    this.onCreateSubtask,
    this.backLabel = 'Tasks',
    this.currentUserName = 'User',
    this.currentUserInitials = 'U',
    this.isModal = false,
  });

  final WorkTask task;
  final VoidCallback onBack;
  final ValueChanged<TaskStatus> onStatusChanged;
  final ValueChanged<TaskPriority> onPriorityChanged;
  final ValueChanged<TeamMember> onToggleCollaborator;
  final void Function(
    List<dynamic> deltaJson,
    List<AttachedDocument> attachments, {
    String? parentCommentId,
  }) onAddComment;
  final void Function(
    String commentId,
    List<dynamic> deltaJson,
    List<AttachedDocument> attachments,
  ) onUpdateComment;
  final ValueChanged<String> onDeleteComment;
  final ValueChanged<DateTime>? onDueDateChanged;
  final ValueChanged<int>? onElapsedMinutesChanged;
  final ValueChanged<String>? onDescriptionChanged;
  final ValueChanged<ProjectItem?>? onProjectChanged;
  final List<ProjectItem> projects;
  final ValueChanged<AttachedDocument>? onOpenAttachment;
  final VoidCallback? onOpenProject;
  final VoidCallback? onOpenSite;
  final List<WorkTask> subtasks;
  final ValueChanged<WorkTask>? onOpenSubtask;
  final ValueChanged<String>? onCreateSubtask;
  final String backLabel;
  final String currentUserName;
  final String currentUserInitials;
  final bool isModal;

  @override
  State<TaskDetailPanel> createState() => _TaskDetailPanelState();
}

class _TaskDetailPanelState extends State<TaskDetailPanel> {
  bool _isComposerOpen = false;
  bool _showMarkdownPreview = false;
  String? _editingCommentId;
  TaskComment? _replyingTo;
  List<AttachedDocument> _pendingAttachments = [];

  QuillController? _composerController;
  final FocusNode _composerFocusNode = FocusNode();
  final ScrollController _composerScrollController = ScrollController();
  final GlobalKey _composerKey = GlobalKey();

  // Inline click-to-edit Description state
  bool _isEditingDescription = false;
  QuillController? _descController;
  final FocusNode _descFocusNode = FocusNode();
  final ScrollController _descScrollController = ScrollController();

  // Inline Jira-style "Add subtask" state
  bool _isAddingSubtask = false;
  final TextEditingController _subtaskTitleCtrl = TextEditingController();

  void _scrollComposerIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _composerKey.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: 0.9,
        );
      }
    });
  }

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
    _descController?.dispose();
    _descFocusNode.dispose();
    _descScrollController.dispose();
    _subtaskTitleCtrl.dispose();
    super.dispose();
  }

  void _openDescriptionEditor(WorkTask task) {
    _descController?.dispose();
    final raw = task.description.trim();
    Document doc = Document();
    if (raw.startsWith('[')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List && decoded.isNotEmpty) {
          doc = Document.fromJson(decoded);
        }
      } catch (_) {
        doc = Document()..insert(0, raw);
      }
    } else if (raw.isNotEmpty) {
      doc = Document()..insert(0, raw);
    }
    _descController = QuillController(
      document: doc,
      selection: TextSelection.collapsed(offset: doc.length - 1),
    );
    setState(() => _isEditingDescription = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _descFocusNode.requestFocus();
    });
  }

  void _closeDescriptionEditor() {
    _descController?.dispose();
    _descController = null;
    if (mounted) setState(() => _isEditingDescription = false);
  }

  void _saveDescriptionEditor() {
    final ctrl = _descController;
    if (ctrl == null) return;
    final plain = ctrl.document.toPlainText().trim();
    final ops = ctrl.document.toDelta().toJson();
    final hasRich = ops.any((op) =>
        op is Map &&
        op['attributes'] is Map &&
        (op['attributes'] as Map).isNotEmpty);
    final value = plain.isEmpty ? '' : (hasRich ? jsonEncode(ops) : plain);
    widget.onDescriptionChanged?.call(value);
    _closeDescriptionEditor();
  }

  void _submitInlineSubtask() {
    final title = _subtaskTitleCtrl.text.trim();
    if (title.isEmpty) return;
    widget.onCreateSubtask?.call(title);
    _subtaskTitleCtrl.clear();
    setState(() => _isAddingSubtask = false);
  }

  void _openNewCommentComposer({String? initialText}) {
    _composerController?.dispose();
    if (initialText != null && initialText.isNotEmpty) {
      final doc = Document()..insert(0, initialText);
      _composerController = QuillController(
        document: doc,
        selection: TextSelection.collapsed(offset: initialText.length),
      );
    } else {
      _composerController = QuillController.basic();
    }
    setState(() {
      _editingCommentId = null;
      _replyingTo = null;
      _pendingAttachments = [];
      _isComposerOpen = true;
      _showMarkdownPreview = false;
    });
  }

  void _openReplyComposer(TaskComment parent) {
    _composerController?.dispose();
    _composerController = QuillController.basic();
    setState(() {
      _editingCommentId = null;
      _replyingTo = parent;
      _pendingAttachments = [];
      _isComposerOpen = true;
      _showMarkdownPreview = false;
    });
    _scrollComposerIntoView();
  }

  void _openEditCommentComposer(TaskComment comment) {
    _composerController?.dispose();
    _composerController = QuillController(
      document: Document.fromJson(comment.deltaJson),
      selection: const TextSelection.collapsed(offset: 0),
    );
    setState(() {
      _editingCommentId = comment.id;
      _replyingTo = null;
      _pendingAttachments = List<AttachedDocument>.from(comment.attachments);
      _isComposerOpen = true;
      _showMarkdownPreview = false;
    });
    _scrollComposerIntoView();
  }

  void _closeComposer() {
    _composerController?.dispose();
    _composerController = null;
    if (mounted) {
      setState(() {
        _isComposerOpen = false;
        _editingCommentId = null;
        _replyingTo = null;
        _pendingAttachments = [];
        _showMarkdownPreview = false;
      });
    }
  }

  void _submitComment() {
    final ctrl = _composerController;
    if (ctrl == null) return;
    final hasText = ctrl.document.toPlainText().trim().isNotEmpty;
    if (!hasText && _pendingAttachments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a comment or attach a file before saving.'),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    final ops = ctrl.document.toDelta().toJson();
    final files = List<AttachedDocument>.from(_pendingAttachments);
    if (_editingCommentId != null) {
      widget.onUpdateComment(_editingCommentId!, ops, files);
    } else {
      widget.onAddComment(
        ops,
        files,
        parentCommentId: _replyingTo?.parentCommentId ?? _replyingTo?.id,
      );
    }
    _closeComposer();
  }

  Future<void> _pickAndUploadDocuments() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return;

    for (final file in files) {
      final bytes = await file.readAsBytes();
      final sizeBytes = file.lengthSync() ?? await file.length() ?? bytes.length;
      final doc = AttachedDocument(
        id: 'upload-${DateTime.now().microsecondsSinceEpoch}-${file.name}',
        fileName: file.name,
        sizeBytes: sizeBytes,
        mimeType: _inferMime(file.extension),
        uploadedBy: widget.currentUserName,
        uploadedAt: DateTime.now(),
        uploadState: UploadState.requestingUrl,
        progress: 0.2,
        bytes: bytes,
      );
      setState(() => _pendingAttachments.add(doc));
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
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Container(
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Breadcrumb bar (Jira modal / issue header)
          Container(
            color: AppColors.surface,
            padding: EdgeInsets.fromLTRB(
                isWide ? 22 : 14, 10, isWide ? 12 : 10, 10),
            child: Row(
              children: [
                if (!widget.isModal) ...[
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
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child:
                        Text('/', style: TextStyle(color: AppColors.textMuted)),
                  ),
                ] else ...[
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
                ],
                Text(
                  task.projectCode.isEmpty ? 'Unassigned' : task.projectCode,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5),
                  child:
                      Text('/', style: TextStyle(color: AppColors.textMuted)),
                ),
                Text(
                  task.code,
                  style: AppTypography.tabular(
                    TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Spacer(),
                if (isWide)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      'Updated ${formatFullDateTime(task.updatedAt)} · v${task.version}',
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                if (widget.isModal)
                  IconButton(
                    tooltip: 'Close',
                    onPressed: widget.onBack,
                    icon: Icon(Icons.close_rounded,
                        size: 20, color: AppColors.textSecondary),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Full Issue / Modal Body
          Expanded(
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Left main column: Title, Description, Subtasks, Activity/Comments
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 28, vertical: 22),
                          child: _buildMainContent(task),
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      // Right Properties Sidebar
                      SizedBox(
                        width: 340,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: _buildPropertiesSidebar(task),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeaderAndDescription(
                          task,
                          showStatusAboveDescription: true,
                        ),
                        const SizedBox(height: 18),
                        _buildPropertiesSidebar(
                          task,
                          includeStatusPicker: false,
                        ),
                        const SizedBox(height: 22),
                        const Divider(),
                        const SizedBox(height: 18),
                        _buildActivitySection(task),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(WorkTask task) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderAndDescription(task),
        const SizedBox(height: 22),
        const Divider(),
        const SizedBox(height: 18),
        _buildActivitySection(task),
      ],
    );
  }

  Widget _buildStatusDropdownPill(WorkTask task) {
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<TaskStatus>(
        tooltip: 'Change status',
        onSelected: widget.onStatusChanged,
        itemBuilder: (_) {
          final options = [
            ...kBoardActiveTaskStatuses,
            if (!kBoardActiveTaskStatuses.contains(task.status)) task.status,
          ];
          return options
              .map(
                (s) => PopupMenuItem<TaskStatus>(
                  value: s,
                  height: 36,
                  child: JiraStatusLozenge(status: s),
                ),
              )
              .toList();
        },
        child: JiraStatusLozenge(status: task.status, showCaret: true),
      ),
    );
  }

  Widget _buildHeaderAndDescription(
    WorkTask task, {
    bool showStatusAboveDescription = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Ticket Title
        SelectionArea(
          child: Text(
            task.title,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.3,
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (showStatusAboveDescription) ...[
          const SizedBox(height: 12),
          _buildStatusDropdownPill(task),
          const SizedBox(height: 16),
        ] else
          const SizedBox(height: 20),

        // Description (clean on page background — click to edit with rich text)
        Text(
          'Description',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        if (_isEditingDescription && _descController != null)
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: QuillSimpleToolbar(
                    controller: _descController!,
                    config: const QuillSimpleToolbarConfig(
                      multiRowsDisplay: false,
                      toolbarSectionSpacing: 2,
                      toolbarIconAlignment: WrapAlignment.start,
                      buttonOptions: QuillSimpleToolbarButtonOptions(
                        base: QuillToolbarBaseButtonOptions(iconSize: 14),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: QuillEditor.basic(
                    controller: _descController!,
                    focusNode: _descFocusNode,
                    scrollController: _descScrollController,
                    config: QuillEditorConfig(
                      placeholder: 'Add a description...',
                      autoFocus: true,
                      minHeight: 90,
                      maxHeight: 220,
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        height: 34,
                        child: FilledButton(
                          onPressed: _saveDescriptionEditor,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: const Text('Save',
                              style: TextStyle(fontSize: 13)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 34,
                        child: OutlinedButton(
                          onPressed: _closeDescriptionEditor,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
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
          )
        else
          InkWell(
            onTap: widget.onDescriptionChanged != null
                ? () => _openDescriptionEditor(task)
                : null,
            borderRadius: BorderRadius.circular(5),
            hoverColor: AppColors.surfaceSubtle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: _TaskDescriptionView(rawDescription: task.description),
            ),
          ),

        // Jira-style Subtasks section (always visible)
        const SizedBox(height: 20),
        Text(
          widget.subtasks.isEmpty
              ? 'Subtasks'
              : 'Subtasks (${widget.subtasks.length})',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        if (widget.subtasks.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: widget.subtasks.map((sub) {
                final isLast = sub == widget.subtasks.last;
                return Column(
                  children: [
                    InkWell(
                      onTap: widget.onOpenSubtask != null
                          ? () => widget.onOpenSubtask!(sub)
                          : null,
                      hoverColor: AppColors.rowHover,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        child: Row(
                          children: [
                            Text(
                              sub.code,
                              style: AppTypography.tabular(
                                TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                sub.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            JiraStatusLozenge(status: sub.status),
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
        ],
        if (widget.onCreateSubtask != null) ...[
          const SizedBox(height: 6),
          if (!_isAddingSubtask)
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: () => setState(() => _isAddingSubtask = true),
                borderRadius: BorderRadius.circular(5),
                hoverColor: AppColors.surfaceSubtle,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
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
                      controller: _subtaskTitleCtrl,
                      autofocus: true,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.center,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(fontSize: 13),
                      onSubmitted: (_) => _submitInlineSubtask(),
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'What needs to be done?',
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 36,
                  child: FilledButton(
                    onPressed: _submitInlineSubtask,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('Create', style: TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 36,
                  child: OutlinedButton(
                    onPressed: () {
                      _subtaskTitleCtrl.clear();
                      setState(() => _isAddingSubtask = false);
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Text('Cancel', style: TextStyle(fontSize: 13)),
                  ),
                ),
              ],
            ),
        ] else if (widget.subtasks.isEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'No subtasks',
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
        ],

      ],
    );
  }

  Widget _buildActivitySection(WorkTask task) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Jira Activity / Comments Section (subtle-but-defined bordered box)
        Text(
          'Activity',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35)),
              ),
              child: Text(
                'Comments (${task.comments.length})',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (!(_isComposerOpen &&
            _replyingTo == null &&
            _editingCommentId == null))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    widget.currentUserInitials,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => _openNewCommentComposer(),
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add a comment...',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final prompt in const [
                              'Who is working on this...?',
                              'Can I get more info...?',
                              'Status update...',
                            ])
                              InkWell(
                                onTap: () => _openNewCommentComposer(
                                    initialText: '$prompt '),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(5),
                                    border:
                                        Border.all(color: AppColors.border),
                                  ),
                                  child: Text(
                                    prompt,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textSecondary,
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
              ),
            ],
          )
        else
          _buildRichTextComposer(),

        const SizedBox(height: 18),

        if (task.comments.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No comments yet. Click "Add a comment..." above to start the thread.',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          )
        else
          ..._buildThreadedComments(task.comments),
      ],
    );
  }

  Widget _buildPropertiesSidebar(
    WorkTask task, {
    bool includeStatusPicker = true,
  }) {
    final me = kWorkspaceMembers
        .where((m) =>
            m.name.trim().toLowerCase() ==
            widget.currentUserName.trim().toLowerCase())
        .firstOrNull;
    final isMeAssigned = me != null && task.collaborators.contains(me);
    final reporterName = (task.assignedBy != null &&
            task.assignedBy!.trim().isNotEmpty)
        ? task.assignedBy!
        : widget.currentUserName;
    final reporterParts = reporterName.trim().split(RegExp(r'\s+'));
    final reporterInitials = reporterParts.length >= 2
        ? '${reporterParts.first[0]}${reporterParts.last[0]}'.toUpperCase()
        : reporterName
            .substring(0, reporterName.length >= 2 ? 2 : 1)
            .toUpperCase();

    final priorityIcon = switch (task.priority) {
      TaskPriority.urgent => Icons.keyboard_double_arrow_up_rounded,
      TaskPriority.high => Icons.keyboard_arrow_up_rounded,
      TaskPriority.medium => Icons.drag_handle_rounded,
      TaskPriority.low => Icons.keyboard_arrow_down_rounded,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (includeStatusPicker) ...[
          _buildStatusDropdownPill(task),
          const SizedBox(height: 14),
        ],

        // Clean Jira-style text-based Details card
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
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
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
                    // Assignee (text-only input box with floating pop-out suggestions + Assign to me)
                    _SidebarPropRow(
                      label: 'Assignee',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MemberSuggestionInput(
                            members: kWorkspaceMembers,
                            selected: task.collaborators.toSet(),
                            singleSelect: false,
                            dense: true,
                            borderless: true,
                            hintText: task.collaborators.isEmpty
                                ? 'Unassigned (type name...)'
                                : 'Add assignee...',
                            onToggleMember: widget.onToggleCollaborator,
                          ),
                          if (me != null && !isMeAssigned) ...[
                            const SizedBox(height: 2),
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: InkWell(
                                onTap: () => widget.onToggleCollaborator(me),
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(priorityIcon,
                                  size: 16, color: task.priority.color),
                              const SizedBox(width: 5),
                              Text(
                                task.priority.label,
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

                    // Project (clickable text to change or unassign)
                    _SidebarPropRow(
                      label: 'Project',
                      child: widget.onProjectChanged != null
                          ? PopupMenuButton<String>(
                              tooltip: 'Change project',
                              onSelected: (val) {
                                if (val == '__unassigned__') {
                                  widget.onProjectChanged!(null);
                                  return;
                                }
                                final chosen = widget.projects
                                    .where((p) => p.id == val)
                                    .firstOrNull;
                                if (chosen != null) {
                                  widget.onProjectChanged!(chosen);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem<String>(
                                  value: '__unassigned__',
                                  height: 36,
                                  child: Text(
                                    'Unassigned',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: task.projectCode.isEmpty
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: task.projectCode.isEmpty
                                          ? AppColors.primary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (widget.projects.isNotEmpty)
                                  const PopupMenuDivider(),
                                ...widget.projects.map(
                                  (p) => PopupMenuItem<String>(
                                    value: p.id,
                                    height: 36,
                                    child: Text(
                                      '${p.code} · ${p.name}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: p.id == task.projectId
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: p.id == task.projectId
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
                                  task.projectCode.isEmpty
                                      ? 'Unassigned'
                                      : '${task.projectCode} · ${task.projectName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: task.projectCode.isEmpty
                                        ? FontWeight.w400
                                        : FontWeight.w500,
                                    color: task.projectCode.isEmpty
                                        ? AppColors.textMuted
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                            )
                          : (task.projectCode.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 3),
                                  child: Text(
                                    'Unassigned',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                )
                              : InkWell(
                                  onTap: widget.onOpenProject,
                                  borderRadius: BorderRadius.circular(5),
                                  hoverColor: AppColors.surfaceSubtle,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 3),
                                    child: Text(
                                      '${task.projectCode} · ${task.projectName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                )),
                    ),
                    const SizedBox(height: 12),

                    // Site (clickable text if assigned)
                    _SidebarPropRow(
                      label: 'Site',
                      child: task.siteName != null
                          ? InkWell(
                              onTap: widget.onOpenSite,
                              borderRadius: BorderRadius.circular(5),
                              hoverColor: AppColors.surfaceSubtle,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 3),
                                child: Text(
                                  task.siteName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 3),
                              child: Text(
                                'None',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),

                    // Due date (clicking the date value opens calendar)
                    _SidebarPropRow(
                      label: 'Due date',
                      child: InkWell(
                        onTap: widget.onDueDateChanged != null
                            ? () => _pickDueDate(task)
                            : null,
                        borderRadius: BorderRadius.circular(5),
                        hoverColor: AppColors.surfaceSubtle,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 3),
                          child: Text(
                            formatDateWithYear(task.dueDate),
                            style: AppTypography.tabular(
                              TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: task.isOverdue
                                    ? AppColors.alertRed
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Start date
                    _SidebarPropRow(
                      label: 'Start date',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 3),
                        child: Text(
                          task.startDate != null
                              ? formatDateWithYear(task.startDate!)
                              : 'None',
                          style: AppTypography.tabular(
                            TextStyle(
                              fontSize: 13,
                              color: task.startDate != null
                                  ? AppColors.textPrimary
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Time logged (clicking value opens Log Time dialog)
                    _SidebarPropRow(
                      label: 'Time logged',
                      child: InkWell(
                        onTap: widget.onElapsedMinutesChanged != null
                            ? () => _showLogTimeDialog(task)
                            : null,
                        borderRadius: BorderRadius.circular(5),
                        hoverColor: AppColors.surfaceSubtle,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 3),
                          child: Text(
                            formatDurationHm(task.elapsedMinutes),
                            style: AppTypography.tabular(
                              TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Reporter
                    _SidebarPropRow(
                      label: 'Reporter',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 11,
                              backgroundColor: AppColors.primarySoft,
                              child: Text(
                                reporterInitials,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                reporterName,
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
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Created ${formatFullDateTime(task.createdAt)}',
                style: AppTypography.tabular(
                  TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Updated ${formatFullDateTime(task.updatedAt)}',
                style: AppTypography.tabular(
                  TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEditableDueDateRow(WorkTask task) {
    final canEdit = widget.onDueDateChanged != null;
    return Row(
      children: [
        Icon(Icons.event_outlined, size: 15, color: AppColors.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Due date (ETA)',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        InkWell(
          onTap: canEdit ? () => _pickDueDate(task) : null,
          borderRadius: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: task.isOverdue
                  ? AppColors.alertRedTint
                  : AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: task.isOverdue
                    ? AppColors.alertRed.withValues(alpha: 0.3)
                    : AppColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatDateWithYear(task.dueDate),
                  style: AppTypography.tabular(
                    TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: task.isOverdue
                          ? AppColors.alertRed
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(width: 5),
                  Icon(
                    Icons.edit_calendar_outlined,
                    size: 13,
                    color: task.isOverdue
                        ? AppColors.alertRed
                        : AppColors.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEditableTimeLoggedRow(WorkTask task) {
    final canEdit = widget.onElapsedMinutesChanged != null;
    return Row(
      children: [
        Icon(Icons.timer_outlined, size: 15, color: AppColors.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Time logged',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        InkWell(
          onTap: canEdit ? () => _showLogTimeDialog(task) : null,
          borderRadius: BorderRadius.circular(5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatDurationHm(task.elapsedMinutes),
                  style: AppTypography.tabular(
                    TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(width: 5),
                  Icon(
                    Icons.add_rounded,
                    size: 14,
                    color: AppColors.primary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickDueDate(WorkTask task) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: task.dueDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
      helpText: 'Update Due Date / ETA',
    );
    if (picked == null) return;
    widget.onDueDateChanged?.call(picked);
  }

  Future<void> _showLogTimeDialog(WorkTask task) async {
    var addMode = true;
    final hoursCtrl = TextEditingController(text: '1');
    final minsCtrl = TextEditingController(text: '0');

    int computeTargetMinutes() {
      final h = int.tryParse(hoursCtrl.text.trim()) ?? 0;
      final m = int.tryParse(minsCtrl.text.trim()) ?? 0;
      final entered = (h * 60 + m).clamp(0, 100000);
      return addMode ? task.elapsedMinutes + entered : entered;
    }

    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final preview = computeTargetMinutes();
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
            title: const Text('Update Time Logged'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current logged: ${formatDurationHm(task.elapsedMinutes)}',
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Add time'),
                        selected: addMode,
                        onSelected: (_) => setDialogState(() {
                          addMode = true;
                          hoursCtrl.text = '1';
                          minsCtrl.text = '0';
                        }),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Set total'),
                        selected: !addMode,
                        onSelected: (_) => setDialogState(() {
                          addMode = false;
                          hoursCtrl.text = '${task.elapsedMinutes ~/ 60}';
                          minsCtrl.text = '${task.elapsedMinutes % 60}';
                        }),
                      ),
                    ],
                  ),
                  if (addMode) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in const [
                          ('+15m', 0, 15),
                          ('+30m', 0, 30),
                          ('+1h', 1, 0),
                          ('+2h', 2, 0),
                          ('+4h', 4, 0),
                        ])
                          OutlinedButton(
                            onPressed: () {
                              setDialogState(() {
                                hoursCtrl.text = '${preset.$2}';
                                minsCtrl.text = '${preset.$3}';
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(preset.$1,
                                style: const TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: hoursCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Hours',
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: minsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Minutes',
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      'New total: ${formatDurationHm(preview)}',
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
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
                onPressed: () => Navigator.of(ctx).pop(computeTargetMinutes()),
                child: const Text('Save Time'),
              ),
            ],
          );
        },
      ),
    );

    hoursCtrl.dispose();
    minsCtrl.dispose();

    if (result != null) {
      widget.onElapsedMinutesChanged?.call(result);
    }
  }

  Widget _buildRichTextComposer() {
    final ctrl = _composerController!;
    final ops = ctrl.document.toDelta().toJson();
    final markdownPreview = deltaJsonToMarkdown(ops);

    return Container(
      key: _composerKey,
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
          if (_replyingTo != null) ...[
            Container(
              color: AppColors.primarySoft.withValues(alpha: 0.6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.reply_rounded,
                      size: 14, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Replying to ${_replyingTo!.authorName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _replyingTo = null),
                    borderRadius: BorderRadius.circular(5),
                    child: Icon(Icons.close_rounded,
                        size: 15, color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const Divider(),
          ],
          if (!_showMarkdownPreview) ...[
            Container(
              color: AppColors.surfaceSubtle,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: QuillSimpleToolbar(
                controller: ctrl,
                config: const QuillSimpleToolbarConfig(
                  multiRowsDisplay: false,
                  toolbarSectionSpacing: 2,
                  toolbarIconAlignment: WrapAlignment.start,
                  buttonOptions: QuillSimpleToolbarButtonOptions(
                    base: QuillToolbarBaseButtonOptions(iconSize: 14),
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
                config: QuillEditorConfig(
                  placeholder: 'Write a comment...',
                  autoFocus: true,
                  minHeight: 88,
                  maxHeight: 200,
                  padding: EdgeInsets.only(bottom: 8),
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
          if (_pendingAttachments.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _pendingAttachments.map((att) {
                  final isReady = att.uploadState == UploadState.ready;
                  return Container(
                    constraints: const BoxConstraints(maxWidth: 240),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_iconForMime(att.mimeType),
                            size: 15, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                att.fileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                isReady
                                    ? formatFileSize(att.sizeBytes)
                                    : att.uploadState.label,
                                style: AppTypography.tabular(
                                  TextStyle(
                                    fontSize: 10.5,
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
                          onTap: () => setState(() => _pendingAttachments
                              .removeWhere((a) => a.id == att.id)),
                          child: Icon(Icons.close,
                              size: 14, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const Divider(),
          Builder(
            builder: (ctx) {
              final isCompact = MediaQuery.sizeOf(ctx).width < 600;
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    FilledButton(
                      onPressed: _submitComment,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 12 : 14,
                          vertical: isCompact ? 7 : 9,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        _editingCommentId == null
                            ? 'Save'
                            : (isCompact ? 'Update' : 'Update comment'),
                        style: TextStyle(fontSize: isCompact ? 12.5 : 13),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: _closeComposer,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 10 : 12,
                          vertical: isCompact ? 7 : 9,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(fontSize: isCompact ? 12.5 : 13),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (isCompact)
                      Tooltip(
                        message: 'Attach file',
                        child: InkWell(
                          onTap: _pickAndUploadDocuments,
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Icon(
                              Icons.attach_file_rounded,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: _pickAndUploadDocuments,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 9),
                        ),
                        icon: const Icon(Icons.attach_file_rounded, size: 15),
                        label: const Text('Attach file'),
                      ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => setState(
                          () => _showMarkdownPreview = !_showMarkdownPreview),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 6 : 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(
                        _showMarkdownPreview
                            ? Icons.edit_outlined
                            : Icons.code_rounded,
                        size: 15,
                      ),
                      label: Text(
                        _showMarkdownPreview ? 'Editor' : 'MD',
                        style: TextStyle(fontSize: isCompact ? 12 : 13),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _buildThreadedComments(List<TaskComment> comments) {
    final ids = comments.map((c) => c.id).toSet();
    final roots = comments
        .where(
            (c) => c.parentCommentId == null || !ids.contains(c.parentCommentId))
        .toList();
    final repliesByRoot = <String, List<TaskComment>>{};
    for (final c in comments) {
      if (c.parentCommentId != null && ids.contains(c.parentCommentId)) {
        repliesByRoot.putIfAbsent(c.parentCommentId!, () => []).add(c);
      }
    }
    for (final list in repliesByRoot.values) {
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }

    bool isOwnComment(TaskComment c) =>
        c.authorName.trim().toLowerCase() ==
        widget.currentUserName.trim().toLowerCase();

    return roots.map((root) {
      final replies = repliesByRoot[root.id] ?? const <TaskComment>[];
      final isReplyingToThread = _isComposerOpen &&
          _replyingTo != null &&
          (_replyingTo!.parentCommentId ?? _replyingTo!.id) == root.id;
      final isEditingRoot = _isComposerOpen && _editingCommentId == root.id;
      final rootOwn = isOwnComment(root);

      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CommentItemCard(
              key: ValueKey(
                  '${root.id}-${root.updatedAt?.microsecondsSinceEpoch ?? 0}'),
              comment: root,
              onReply: () => _openReplyComposer(root),
              onEdit: rootOwn ? () => _openEditCommentComposer(root) : null,
              onDelete:
                  rootOwn ? () => widget.onDeleteComment(root.id) : null,
              onOpenAttachment: widget.onOpenAttachment,
            ),
            if (isEditingRoot) ...[
              const SizedBox(height: 8),
              _buildRichTextComposer(),
            ],
            if (replies.isNotEmpty || isReplyingToThread)
              Padding(
                padding: const EdgeInsets.only(left: 26, top: 8),
                child: Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: AppColors.borderStrong, width: 2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...replies.map((reply) {
                        final replyOwn = isOwnComment(reply);
                        final isEditingReply =
                            _isComposerOpen && _editingCommentId == reply.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _CommentItemCard(
                                key: ValueKey(
                                    '${reply.id}-${reply.updatedAt?.microsecondsSinceEpoch ?? 0}'),
                                comment: reply,
                                isReply: true,
                                onReply: () => _openReplyComposer(reply),
                                onEdit: replyOwn
                                    ? () => _openEditCommentComposer(reply)
                                    : null,
                                onDelete: replyOwn
                                    ? () => widget.onDeleteComment(reply.id)
                                    : null,
                                onOpenAttachment: widget.onOpenAttachment,
                              ),
                              if (isEditingReply) ...[
                                const SizedBox(height: 8),
                                _buildRichTextComposer(),
                              ],
                            ],
                          ),
                        );
                      }),
                      if (isReplyingToThread)
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 4),
                          child: _buildRichTextComposer(),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }).toList();
  }

  IconData _iconForMime(String mime) {
    if (mime.contains('pdf')) return Icons.picture_as_pdf_outlined;
    if (mime.contains('image')) return Icons.image_outlined;
    if (mime.contains('spreadsheet')) return Icons.table_chart_outlined;
    return Icons.insert_drive_file_outlined;
  }
}

class _TaskDescriptionView extends StatefulWidget {
  const _TaskDescriptionView({required this.rawDescription});

  final String rawDescription;

  @override
  State<_TaskDescriptionView> createState() => _TaskDescriptionViewState();
}

class _TaskDescriptionViewState extends State<_TaskDescriptionView> {
  QuillController? _ctrl;
  final FocusNode _focusNode = FocusNode(canRequestFocus: false);
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant _TaskDescriptionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawDescription != widget.rawDescription) {
      _ctrl?.dispose();
      _ctrl = null;
      _initController();
    }
  }

  void _initController() {
    final raw = widget.rawDescription.trim();
    if (raw.startsWith('[')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List && decoded.isNotEmpty) {
          _ctrl = QuillController(
            document: Document.fromJson(decoded),
            selection: const TextSelection.collapsed(offset: 0),
            readOnly: true,
          );
        }
      } catch (_) {
        _ctrl = null;
      }
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ctrl != null) {
      return QuillEditor.basic(
        controller: _ctrl!,
        focusNode: _focusNode,
        scrollController: _scrollController,
        config: QuillEditorConfig(
          scrollable: false,
          showCursor: false,
          enableInteractiveSelection: true,
          padding: EdgeInsets.zero,
          customStyles: DefaultStyles(
            paragraph: DefaultTextBlockStyle(
              TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.textPrimary,
              ),
              HorizontalSpacing.zero,
              VerticalSpacing.zero,
              VerticalSpacing.zero,
              null,
            ),
          ),
        ),
      );
    }

    final raw = widget.rawDescription.trim();
    return Text(
      raw.isEmpty ? 'Add a description...' : raw,
      style: TextStyle(
        fontSize: 13.5,
        color: raw.isEmpty ? AppColors.textMuted : AppColors.textPrimary,
        height: 1.5,
      ),
    );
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 78,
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
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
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
            style: TextStyle(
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
    required this.onReply,
    this.onEdit,
    this.onDelete,
    this.onOpenAttachment,
    this.isReply = false,
  });

  final TaskComment comment;
  final VoidCallback onReply;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final ValueChanged<AttachedDocument>? onOpenAttachment;
  final bool isReply;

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
          radius: widget.isReply ? 13 : 15,
          backgroundColor: AppColors.primarySoft,
          child: Text(
            c.authorInitials,
            style: TextStyle(
              fontSize: widget.isReply ? 10 : 11,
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
              borderRadius: BorderRadius.circular(5),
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
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      formatCommentTimestamp(c.createdAt),
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    if (c.updatedAt != null)
                      Text(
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
                  config: QuillEditorConfig(
                    scrollable: false,
                    showCursor: false,
                    enableInteractiveSelection: true,
                    padding: EdgeInsets.zero,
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
                    ),
                  ),
                ),
                if (c.attachments.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: c.attachments.map((att) {
                      return InkWell(
                        onTap: widget.onOpenAttachment != null
                            ? () => widget.onOpenAttachment!(att)
                            : null,
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 260),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                att.mimeType.contains('pdf')
                                    ? Icons.picture_as_pdf_outlined
                                    : att.mimeType.contains('image')
                                        ? Icons.image_outlined
                                        : Icons.description_outlined,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      att.fileName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      formatFileSize(att.sizeBytes),
                                      style: AppTypography.tabular(
                                        TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.onOpenAttachment != null) ...[
                                const SizedBox(width: 6),
                                Icon(Icons.open_in_new_rounded,
                                    size: 13, color: AppColors.textMuted),
                              ],
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    InkWell(
                      onTap: widget.onReply,
                      child: Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                        child: Text(
                          'Reply',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    if (widget.onEdit != null) ...[
                      const SizedBox(width: 12),
                      InkWell(
                        onTap: widget.onEdit,
                        child: Padding(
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
                    ],
                    if (widget.onDelete != null) ...[
                      const SizedBox(width: 12),
                      InkWell(
                        onTap: widget.onDelete,
                        child: Padding(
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
