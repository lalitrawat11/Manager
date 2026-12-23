import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'tasks_table_panel.dart';

/// Dynamic pattern matcher:
/// - Supports multi-token queries (all whitespace-separated tokens must match)
/// - Supports `*` wildcard patterns (e.g. `ops*10`, `noida*plant`)
/// - Falls back safely to case-insensitive substring matching
bool matchesDynamicPattern(String query, List<String?> fields) {
  final trimmed = query.trim().toLowerCase();
  if (trimmed.isEmpty) return false;

  final haystack = fields
      .whereType<String>()
      .map((s) => s.toLowerCase())
      .join(' ');

  final tokens = trimmed.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  for (final token in tokens) {
    if (token.contains('*')) {
      final escaped = RegExp.escape(token).replaceAll(r'\*', '.*');
      if (!RegExp(escaped).hasMatch(haystack)) return false;
    } else {
      if (!haystack.contains(token)) return false;
    }
  }
  return true;
}

/// Top-bar dynamic search input that searches across Projects, Sites, Tasks, and People.
class GlobalSearchBar extends StatefulWidget {
  const GlobalSearchBar({
    super.key,
    required this.projects,
    required this.sites,
    required this.tasks,
    required this.onOpenProject,
    required this.onOpenSite,
    required this.onOpenTask,
    required this.onSelectPerson,
    this.maxWidth = 420,
  });

  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final ValueChanged<ProjectItem> onOpenProject;
  final ValueChanged<ProjectSite> onOpenSite;
  final ValueChanged<WorkTask> onOpenTask;
  final ValueChanged<TeamMember> onSelectPerson;
  final double maxWidth;

  @override
  State<GlobalSearchBar> createState() => _GlobalSearchBarState();
}

class _GlobalSearchBarState extends State<GlobalSearchBar> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlay;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocus);
  }

  @override
  void dispose() {
    _removeOverlay();
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (_focusNode.hasFocus && _ctrl.text.trim().isNotEmpty) {
      _showOrUpdateOverlay();
    } else if (!_focusNode.hasFocus) {
      Future.delayed(const Duration(milliseconds: 140), () {
        if (mounted && !_focusNode.hasFocus) {
          _removeOverlay();
        }
      });
    }
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  void _clearAndClose() {
    _ctrl.clear();
    _removeOverlay();
    _focusNode.unfocus();
    setState(() {});
  }

  void _showOrUpdateOverlay() {
    if (_ctrl.text.trim().isEmpty) {
      _removeOverlay();
      return;
    }
    if (_overlay == null) {
      _overlay = OverlayEntry(builder: _buildOverlay);
      Overlay.of(context).insert(_overlay!);
    } else {
      _overlay!.markNeedsBuild();
    }
  }

  Widget _buildOverlay(BuildContext context) {
    final query = _ctrl.text.trim();

    final matchedProjects = widget.projects
        .where((p) => matchesDynamicPattern(query, [
              p.code,
              p.name,
              p.description,
              p.status.label,
              p.owner.name,
              ...p.members.map((m) => m.name),
            ]))
        .take(5)
        .toList();

    final matchedSites = widget.sites
        .where((s) => matchesDynamicPattern(query, [
              s.name,
              s.code,
              s.projectCode,
              s.projectName,
              s.address,
              s.clientName,
              s.status.label,
              s.inCharge?.name,
              ...s.assignedPeople.map((m) => m.name),
              ...s.visits.map((v) => v.purpose),
            ]))
        .take(5)
        .toList();

    final matchedTasks = widget.tasks
        .where((t) => matchesDynamicPattern(query, [
              t.code,
              t.title,
              t.description,
              t.assignee,
              t.projectCode,
              t.projectName,
              t.siteName,
              t.status.label,
              t.priority.label,
              if (t.isOverdue) 'overdue',
              if (t.isDueToday) 'today',
              ...t.collaborators.map((m) => m.name),
            ]))
        .take(8)
        .toList();

    final matchedPeople = kWorkspaceMembers
        .where((m) => matchesDynamicPattern(query, [
              m.name,
              m.initials,
              m.role,
              m.orgRole.label,
            ]))
        .take(5)
        .toList();

    final totalHits = matchedProjects.length +
        matchedSites.length +
        matchedTasks.length +
        matchedPeople.length;

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              _removeOverlay();
              _focusNode.unfocus();
            },
          ),
        ),
        CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 40),
          child: Material(
            elevation: 10,
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(5),
            child: Container(
              width: widget.maxWidth.clamp(320.0, 520.0),
              constraints: const BoxConstraints(maxHeight: 440),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: AppColors.borderStrong),
              ),
              child: totalHits == 0
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'No matches for "$query"',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (matchedProjects.isNotEmpty) ...[
                            _GroupLabel('PROJECTS (${matchedProjects.length})'),
                            ...matchedProjects.map(
                              (p) => _ResultTile(
                                icon: Icons.folder_outlined,
                                iconColor: AppColors.primary,
                                code: p.code,
                                title: p.name,
                                subtitle: p.status.label,
                                onTap: () {
                                  _clearAndClose();
                                  widget.onOpenProject(p);
                                },
                              ),
                            ),
                          ],
                          if (matchedSites.isNotEmpty) ...[
                            if (matchedProjects.isNotEmpty) const Divider(),
                            _GroupLabel('SITES (${matchedSites.length})'),
                            ...matchedSites.map(
                              (s) => _ResultTile(
                                icon: Icons.location_on_outlined,
                                iconColor: AppColors.emerald,
                                code: s.projectCode,
                                title: s.name,
                                subtitle: s.address ?? s.projectName,
                                onTap: () {
                                  _clearAndClose();
                                  widget.onOpenSite(s);
                                },
                              ),
                            ),
                          ],
                          if (matchedTasks.isNotEmpty) ...[
                            if (matchedProjects.isNotEmpty ||
                                matchedSites.isNotEmpty)
                              const Divider(),
                            _GroupLabel('TASKS (${matchedTasks.length})'),
                            ...matchedTasks.map(
                              (t) => _ResultTile(
                                icon: Icons.check_box_outlined,
                                iconColor: t.isOverdue
                                    ? AppColors.alertRed
                                    : AppColors.textSecondary,
                                code: t.code,
                                title: t.title,
                                subtitle:
                                    '${t.assignee}${t.siteName != null ? ' · ${t.siteName}' : ''}',
                                trailing: JiraStatusLozenge(status: t.status),
                                onTap: () {
                                  _clearAndClose();
                                  widget.onOpenTask(t);
                                },
                              ),
                            ),
                          ],
                          if (matchedPeople.isNotEmpty) ...[
                            if (matchedProjects.isNotEmpty ||
                                matchedSites.isNotEmpty ||
                                matchedTasks.isNotEmpty)
                              const Divider(),
                            _GroupLabel('PEOPLE (${matchedPeople.length})'),
                            ...matchedPeople.map(
                              (m) => _ResultTile(
                                icon: Icons.person_outline_rounded,
                                iconColor: AppColors.cyanBlue,
                                code: m.initials,
                                title: m.name,
                                subtitle: '${m.role} · ${m.orgRole.label}',
                                onTap: () {
                                  _clearAndClose();
                                  widget.onSelectPerson(m);
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.maxWidth),
              child: SizedBox(
                height: 34,
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focusNode,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  textAlignVertical: TextAlignVertical.center,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText:
                        'Search tasks, projects, sites, people… (supports *)',
                    hintStyle: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                    suffixIcon: _ctrl.text.isNotEmpty
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.close_rounded,
                                size: 16, color: AppColors.textMuted),
                            onPressed: _clearAndClose,
                          )
                        : null,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                    fillColor: AppColors.surfaceSubtle,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _showOrUpdateOverlay();
                  },
                  onSubmitted: (_) => _showOrUpdateOverlay(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Search',
            child: InkWell(
              onTap: () {
                _focusNode.requestFocus();
                _showOrUpdateOverlay();
              },
              borderRadius: BorderRadius.circular(5),
              hoverColor: AppColors.rowHover,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.icon,
    required this.iconColor,
    required this.code,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String code;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      hoverColor: AppColors.rowHover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                code,
                style: AppTypography.tabular(
                  const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
