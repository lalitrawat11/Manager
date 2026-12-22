import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Clean Confluence / Jira style rich-text editor + document uploader panel.
/// Used both inside the Task slide-over detail drawer and in the dedicated Docs workspace.
class RichTextDocsPanel extends StatefulWidget {
  const RichTextDocsPanel({
    super.key,
    required this.title,
    required this.subtitle,
    required this.documentKey,
    required this.initialDeltaJson,
    required this.attachments,
    required this.onSaveDelta,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
    this.onClose,
  });

  final String title;
  final String subtitle;
  final String documentKey;
  final List<dynamic>? initialDeltaJson;
  final List<AttachedDocument> attachments;
  final ValueChanged<List<dynamic>> onSaveDelta;
  final ValueChanged<AttachedDocument> onAddAttachment;
  final ValueChanged<String> onRemoveAttachment;
  final VoidCallback? onClose;

  @override
  State<RichTextDocsPanel> createState() => _RichTextDocsPanelState();
}

class _RichTextDocsPanelState extends State<RichTextDocsPanel> {
  late QuillController _controller;
  final FocusNode _editorFocusNode = FocusNode();
  final ScrollController _editorScrollController = ScrollController();

  bool _showMarkdownPreview = false;
  bool _hasUnsavedChanges = false;
  DateTime? _lastSavedAt;

  @override
  void initState() {
    super.initState();
    _initController(widget.initialDeltaJson);
  }

  @override
  void didUpdateWidget(covariant RichTextDocsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentKey != widget.documentKey) {
      _controller.removeListener(_onDocChange);
      _controller.dispose();
      _initController(widget.initialDeltaJson);
      _hasUnsavedChanges = false;
      _lastSavedAt = null;
    }
  }

  void _initController(List<dynamic>? deltaJson) {
    if (deltaJson != null && deltaJson.isNotEmpty) {
      _controller = QuillController(
        document: Document.fromJson(deltaJson),
        selection: const TextSelection.collapsed(offset: 0),
      );
    } else {
      _controller = QuillController.basic();
    }
    _controller.addListener(_onDocChange);
  }

  void _onDocChange() {
    if (!mounted) return;
    if (!_hasUnsavedChanges) {
      setState(() => _hasUnsavedChanges = true);
    } else if (_showMarkdownPreview) {
      setState(() {});
    }
  }

  void _saveDocument() {
    final ops = _controller.document.toDelta().toJson();
    widget.onSaveDelta(ops);
    setState(() {
      _hasUnsavedChanges = false;
      _lastSavedAt = DateTime.now();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Saved (Markdown + plain_text ready for DB).'),
        duration: Duration(seconds: 2),
      ),
    );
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
  void dispose() {
    _controller.removeListener(_onDocChange);
    _controller.dispose();
    _editorFocusNode.dispose();
    _editorScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ops = _controller.document.toDelta().toJson();
    final markdownPreview = deltaJsonToMarkdown(ops);
    final plainText = _controller.document.toPlainText().trim();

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
          // Clean Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip:
                      _showMarkdownPreview ? 'Back to Editor' : 'Markdown view',
                  onPressed: () => setState(
                      () => _showMarkdownPreview = !_showMarkdownPreview),
                  icon: Icon(
                    _showMarkdownPreview
                        ? Icons.edit_outlined
                        : Icons.code_rounded,
                    size: 19,
                    color: _showMarkdownPreview
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: _saveDocument,
                  style: FilledButton.styleFrom(
                    backgroundColor: _hasUnsavedChanges
                        ? AppColors.punchOrange
                        : AppColors.primary,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                  ),
                  child: Text(_hasUnsavedChanges ? 'Save' : 'Saved'),
                ),
                if (widget.onClose != null) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close,
                        size: 20, color: AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const Divider(),

          // Minimal clean formatting toolbar
          if (!_showMarkdownPreview) ...[
            Container(
              color: AppColors.surfaceSubtle,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: QuillSimpleToolbar(
                controller: _controller,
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

          // Spacious Rich-Text Canvas
          Expanded(
            child: _showMarkdownPreview
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: SelectionArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'MARKDOWN (content_md)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            markdownPreview.isEmpty
                                ? '(empty)'
                                : markdownPreview,
                            style: const TextStyle(fontSize: 13.5, height: 1.5),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'PLAIN TEXT (Postgres search_vector)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            plainText.isEmpty ? '(empty)' : plainText,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 14),
                    child: QuillEditor.basic(
                      controller: _controller,
                      focusNode: _editorFocusNode,
                      scrollController: _editorScrollController,
                      config: const QuillEditorConfig(
                        placeholder:
                            'Add description, notes, or paste formatted content...',
                        autoFocus: false,
                        expands: true,
                        padding: EdgeInsets.only(bottom: 24),
                      ),
                    ),
                  ),
          ),

          const Divider(),

          // Clean Compact Attachments Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Attachments (${widget.attachments.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (_lastSavedAt != null) ...[
                      Text(
                        'Saved ${formatTimeHm(_lastSavedAt)}',
                        style: AppTypography.tabular(
                          const TextStyle(
                            fontSize: 12,
                            color: AppColors.emerald,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    OutlinedButton.icon(
                      onPressed: _pickAndUploadDocuments,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.borderStrong),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
                      icon: const Icon(Icons.attach_file_rounded, size: 16),
                      label: const Text('Attach'),
                    ),
                  ],
                ),
                if (widget.attachments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: widget.attachments.map((att) {
                      final isReady = att.uploadState == UploadState.ready;
                      return Container(
                        constraints: const BoxConstraints(maxWidth: 260),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(1),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _iconForMime(att.mimeType),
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
                                    style: const TextStyle(
                                      fontSize: 12.5,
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
                ],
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
