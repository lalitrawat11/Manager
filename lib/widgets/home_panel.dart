import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';
import 'tasks_table_panel.dart';

/// Actionable Home page:
/// - Manager/Admin strip: overdue tasks per project + who's visiting which site today
/// - My tasks that are overdue or due today
/// - My upcoming site visits with an "Add visit" shortcut
/// - Items waiting on me (reviews and @mentions)
class HomePanel extends StatelessWidget {
  const HomePanel({
    super.key,
    required this.currentUser,
    required this.currentRole,
    required this.projects,
    required this.sites,
    required this.tasks,
    required this.isDesktop,
    required this.onOpenTask,
    required this.onOpenSite,
    required this.onOpenTasksFiltered,
    required this.onAddVisit,
  });

  final TeamMember currentUser;
  final OrgRole currentRole;
  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
  final bool isDesktop;
  final ValueChanged<WorkTask> onOpenTask;
  final ValueChanged<ProjectSite> onOpenSite;
  final void Function({
    String? projectCode,
    TaskStatus? status,
    bool overdueOnly,
    bool openOnly,
    String? assignee,
  }) onOpenTasksFiltered;
  final void Function(
    ProjectSite site, {
    required DateTime visitedAt,
    required String purpose,
    String? notes,
    required List<TeamMember> visitors,
  }) onAddVisit;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isMyTask(WorkTask t) =>
      t.assignee == currentUser.name || t.collaborators.contains(currentUser);

  List<WorkTask> _myDueOrOverdueTasks() {
    final list = tasks
        .where((t) => _isMyTask(t) && t.isOpen && (t.isOverdue || t.isDueToday))
        .toList();
    list.sort((a, b) {
      if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
      final dueCmp = a.dueDate.compareTo(b.dueDate);
      if (dueCmp != 0) return dueCmp;
      return b.priority.index.compareTo(a.priority.index);
    });
    return list;
  }

  List<_SiteVisitEntry> _todayVisits() {
    final now = DateTime.now();
    final entries = <_SiteVisitEntry>[];
    for (final site in sites) {
      for (final v in site.visits) {
        if (_isSameDay(v.visitedAt, now)) {
          entries.add(_SiteVisitEntry(site: site, visit: v));
        }
      }
    }
    entries.sort((a, b) => a.visit.visitedAt.compareTo(b.visit.visitedAt));
    return entries;
  }

  List<_SiteVisitEntry> _myUpcomingVisits() {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final entries = <_SiteVisitEntry>[];
    for (final site in sites) {
      for (final v in site.visits) {
        final isUpcoming = !v.visitedAt.isBefore(startOfToday);
        final involvesMe = v.visitors.contains(currentUser) ||
            site.assignedPeople.contains(currentUser);
        if (isUpcoming && involvesMe) {
          entries.add(_SiteVisitEntry(site: site, visit: v));
        }
      }
    }
    entries.sort((a, b) => a.visit.visitedAt.compareTo(b.visit.visitedAt));
    return entries;
  }

  List<_WaitingItem> _itemsWaitingOnMe() {
    final items = <_WaitingItem>[];
    final seenTaskIds = <String>{};
    final fullNameMention = '@${currentUser.name.toLowerCase()}';
    final firstName = currentUser.name.split(' ').first.toLowerCase();
    final firstNameMention = '@$firstName';

    // 1. Mentions in comments by others
    for (final task in tasks) {
      if (!task.isOpen) continue;
      for (final c in task.comments) {
        if (c.authorName == currentUser.name) continue;
        final text = commentPlainText(c);
        final lower = text.toLowerCase();
        if (lower.contains(fullNameMention) ||
            lower.contains(firstNameMention)) {
          items.add(
            _WaitingItem(
              task: task,
              kind: _WaitingKind.mention,
              actor: c.authorName,
              snippet: text,
              timestamp: c.createdAt,
            ),
          );
          seenTaskIds.add(task.id);
          break;
        }
      }
    }

    // 2. Tasks in review waiting on me
    for (final task in tasks) {
      if (task.status != TaskStatus.inReview) continue;
      if (seenTaskIds.contains(task.id)) continue;
      final isRelevant =
          _isMyTask(task) || currentRole.canManageProjectsAndSites;
      if (isRelevant) {
        items.add(
          _WaitingItem(
            task: task,
            kind: _WaitingKind.review,
            actor: task.assignee,
            snippet: 'Ready for review · ${task.projectCode}',
            timestamp: task.updatedAt,
          ),
        );
      }
    }

    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items;
  }

  Future<void> _showQuickAddVisitDialog(BuildContext context) async {
    if (sites.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a site first to log a visit.')),
      );
      return;
    }

    var selectedSite = sites.first;
    final purposeCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var visitedAt = DateTime.now().add(const Duration(hours: 2));
    final visitors = <TeamMember>{
      currentUser,
      ...selectedSite.assignedPeople.take(2),
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(1)),
          title: const Text('Add Site Visit'),
          content: SizedBox(
            width: 450,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedSite.id,
                    decoration: const InputDecoration(labelText: 'Site *'),
                    items: sites
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(
                              '${s.name} (${s.projectCode})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      final next = sites.firstWhere((s) => s.id == id);
                      setDialogState(() {
                        selectedSite = next;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: purposeCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Visit Purpose *',
                      hintText: 'e.g. Sensor calibration & client sign-off',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: visitedAt,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2032),
                            );
                            if (d == null) return;
                            setDialogState(() {
                              visitedAt = DateTime(d.year, d.month, d.day,
                                  visitedAt.hour, visitedAt.minute);
                            });
                          },
                          icon: const Icon(Icons.calendar_today_outlined,
                              size: 16),
                          label: Text(formatDateWithYear(visitedAt)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final t = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay.fromDateTime(visitedAt),
                            );
                            if (t == null) return;
                            setDialogState(() {
                              visitedAt = DateTime(
                                  visitedAt.year,
                                  visitedAt.month,
                                  visitedAt.day,
                                  t.hour,
                                  t.minute);
                            });
                          },
                          icon:
                              const Icon(Icons.access_time_rounded, size: 16),
                          label: Text(formatTimeHm(visitedAt)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      hintText: 'Key items to verify on site...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Visitors',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: kWorkspaceMembers.map((m) {
                      final selected = visitors.contains(m);
                      return FilterChip(
                        label: Text(m.name),
                        selected: selected,
                        onSelected: (v) {
                          setDialogState(() {
                            if (v) {
                              visitors.add(m);
                            } else {
                              visitors.remove(m);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (purposeCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Add Visit'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      onAddVisit(
        selectedSite,
        visitedAt: visitedAt,
        purpose: purposeCtrl.text.trim(),
        notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
        visitors: visitors.isEmpty ? [currentUser] : visitors.toList(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dueTasks = _myDueOrOverdueTasks();
    final upcomingVisits = _myUpcomingVisits();
    final waitingItems = _itemsWaitingOnMe();
    final todayVisits = _todayVisits();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Greeting header
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome back, ${currentUser.name.split(' ').first}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatDateWithYear(DateTime.now())} · ${currentUser.role}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showQuickAddVisitDialog(context),
                    icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                    label: const Text('Add Visit'),
                  ),
                ],
              ),

              // Manager / Admin operational strip
              if (currentRole.canManageProjectsAndSites) ...[
                const SizedBox(height: 16),
                _buildManagerStrip(todayVisits),
              ],

              const SizedBox(height: 18),

              // Main 2-column (desktop) or stacked (mobile) layout
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        children: [
                          _buildDueTasksCard(dueTasks),
                          const SizedBox(height: 16),
                          _buildWaitingOnMeCard(waitingItems),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 4,
                      child: _buildUpcomingVisitsCard(context, upcomingVisits),
                    ),
                  ],
                )
              else
                Column(
                  children: [
                    _buildDueTasksCard(dueTasks),
                    const SizedBox(height: 16),
                    _buildUpcomingVisitsCard(context, upcomingVisits),
                    const SizedBox(height: 16),
                    _buildWaitingOnMeCard(waitingItems),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildManagerStrip(List<_SiteVisitEntry> todayVisits) {
    final overdueByProject = <ProjectItem, int>{};
    for (final p in projects) {
      final count =
          tasks.where((t) => t.projectId == p.id && t.isOverdue).length;
      if (count > 0) overdueByProject[p] = count;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(1),
        border: Border.all(color: AppColors.border),
      ),
      child: isDesktop
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: _buildOverduePerProjectBlock(overdueByProject),
                  ),
                  const VerticalDivider(width: 28),
                  Expanded(
                    flex: 5,
                    child: _buildVisitingTodayBlock(todayVisits),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildOverduePerProjectBlock(overdueByProject),
                const Divider(height: 20),
                _buildVisitingTodayBlock(todayVisits),
              ],
            ),
    );
  }

  Widget _buildOverduePerProjectBlock(Map<ProjectItem, int> overdueByProject) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                size: 15, color: AppColors.alertRed),
            SizedBox(width: 6),
            Text(
              'OVERDUE PER PROJECT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (overdueByProject.isEmpty)
          const Text(
            'No overdue tasks across projects.',
            style: TextStyle(fontSize: 12.5, color: AppColors.emerald),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: overdueByProject.entries.map((entry) {
              final p = entry.key;
              final count = entry.value;
              return InkWell(
                onTap: () => onOpenTasksFiltered(
                  projectCode: p.code,
                  overdueOnly: true,
                  openOnly: false,
                ),
                borderRadius: BorderRadius.circular(1),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.alertRedTint,
                    borderRadius: BorderRadius.circular(1),
                    border: Border.all(
                      color: AppColors.alertRed.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        p.code,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$count overdue',
                        style: AppTypography.tabular(
                          const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.alertRed,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildVisitingTodayBlock(List<_SiteVisitEntry> todayVisits) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.location_on_outlined,
                size: 15, color: AppColors.primary),
            SizedBox(width: 6),
            Text(
              'VISITING SITES TODAY',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (todayVisits.isEmpty)
          const Text(
            'No site visits scheduled today.',
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: todayVisits.map((entry) {
              return InkWell(
                onTap: () => onOpenSite(entry.site),
                borderRadius: BorderRadius.circular(1),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(1),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AvatarStack(
                        members: entry.visit.visitors,
                        maxVisible: 3,
                        radius: 9.5,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        entry.site.name,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        formatTimeHm(entry.visit.visitedAt),
                        style: AppTypography.tabular(
                          const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildDueTasksCard(List<WorkTask> dueTasks) {
    final overdueCount = dueTasks.where((t) => t.isOverdue).length;
    final todayCount = dueTasks.length - overdueCount;

    return _SectionCard(
      title: 'My Tasks — Overdue & Due Today',
      badgeText: '${dueTasks.length}',
      badgeColor: overdueCount > 0 ? AppColors.alertRed : AppColors.primary,
      badgeBg:
          overdueCount > 0 ? AppColors.alertRedTint : AppColors.primarySoft,
      subtitle: overdueCount > 0 || todayCount > 0
          ? '$overdueCount overdue · $todayCount due today'
          : null,
      trailing: TextButton(
        onPressed: () => onOpenTasksFiltered(
          assignee: currentUser.name,
          overdueOnly: false,
          openOnly: true,
        ),
        child: const Text('All my tasks →'),
      ),
      child: dueTasks.isEmpty
          ? const _EmptyRow(
              icon: Icons.check_circle_outline_rounded,
              message: 'No overdue or due-today tasks. You are caught up.',
            )
          : Column(
              children: dueTasks.take(10).map((task) {
                final isLast = task == dueTasks.take(10).last;
                return Column(
                  children: [
                    InkWell(
                      onTap: () => onOpenTask(task),
                      hoverColor: AppColors.rowHover,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 11),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 68,
                              child: Text(
                                task.code,
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    task.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  if (task.siteName != null)
                                    Text(
                                      task.siteName!,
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
                            JiraStatusLozenge(status: task.status),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: task.isOverdue
                                    ? AppColors.alertRedTint
                                    : AppColors.amberTint,
                                borderRadius: BorderRadius.circular(1),
                              ),
                              child: Text(
                                task.isOverdue
                                    ? 'Overdue · ${formatShortDate(task.dueDate)}'
                                    : 'Due Today',
                                style: AppTypography.tabular(
                                  TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: task.isOverdue
                                        ? AppColors.alertRed
                                        : AppColors.amber,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isLast) const Divider(),
                  ],
                );
              }).toList(),
            ),
    );
  }

  Widget _buildUpcomingVisitsCard(
      BuildContext context, List<_SiteVisitEntry> visits) {
    final now = DateTime.now();
    return _SectionCard(
      title: 'My Upcoming Site Visits',
      badgeText: '${visits.length}',
      badgeColor: AppColors.primary,
      badgeBg: AppColors.primarySoft,
      trailing: TextButton.icon(
        onPressed: () => _showQuickAddVisitDialog(context),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text('Add visit'),
      ),
      child: visits.isEmpty
          ? const _EmptyRow(
              icon: Icons.event_available_outlined,
              message: 'No upcoming site visits assigned to you.',
            )
          : Column(
              children: visits.map((entry) {
                final isLast = entry == visits.last;
                final isToday = _isSameDay(entry.visit.visitedAt, now);
                return Column(
                  children: [
                    InkWell(
                      onTap: () => onOpenSite(entry.site),
                      hoverColor: AppColors.rowHover,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isToday
                                        ? AppColors.emeraldTint
                                        : AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                  child: Text(
                                    isToday
                                        ? 'TODAY · ${formatTimeHm(entry.visit.visitedAt)}'
                                        : '${formatShortDate(entry.visit.visitedAt)} · ${formatTimeHm(entry.visit.visitedAt)}',
                                    style: AppTypography.tabular(
                                      TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: isToday
                                            ? AppColors.emerald
                                            : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  entry.site.projectCode,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                const Spacer(),
                                AvatarStack(
                                  members: entry.visit.visitors,
                                  maxVisible: 4,
                                  radius: 9.5,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              entry.site.name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.visit.purpose,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isLast) const Divider(),
                  ],
                );
              }).toList(),
            ),
    );
  }

  Widget _buildWaitingOnMeCard(List<_WaitingItem> items) {
    return _SectionCard(
      title: 'Waiting on Me',
      badgeText: '${items.length}',
      badgeColor: AppColors.cyanBlue,
      badgeBg: AppColors.cyanBlueTint,
      subtitle: 'Reviews & @mentions needing your attention',
      child: items.isEmpty
          ? const _EmptyRow(
              icon: Icons.inbox_outlined,
              message: 'No pending reviews or mentions.',
            )
          : Column(
              children: items.take(8).map((item) {
                final isLast = item == items.take(8).last;
                final isMention = item.kind == _WaitingKind.mention;
                return Column(
                  children: [
                    InkWell(
                      onTap: () => onOpenTask(item.task),
                      hoverColor: AppColors.rowHover,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 11),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isMention
                                    ? AppColors.punchOrangeTint
                                    : AppColors.cyanBlueTint,
                                borderRadius: BorderRadius.circular(1),
                              ),
                              child: Text(
                                isMention ? 'MENTION' : 'REVIEW',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isMention
                                      ? AppColors.punchOrange
                                      : AppColors.cyanBlue,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        item.task.code,
                                        style: AppTypography.tabular(
                                          const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          item.task.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isMention
                                        ? '${item.actor}: ${item.snippet}'
                                        : '${item.actor} · ${item.snippet}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatShortDate(item.timestamp),
                              style: AppTypography.tabular(
                                const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isLast) const Divider(),
                  ],
                );
              }).toList(),
            ),
    );
  }
}

class _SiteVisitEntry {
  const _SiteVisitEntry({required this.site, required this.visit});
  final ProjectSite site;
  final SiteVisit visit;
}

enum _WaitingKind { review, mention }

class _WaitingItem {
  const _WaitingItem({
    required this.task,
    required this.kind,
    required this.actor,
    required this.snippet,
    required this.timestamp,
  });

  final WorkTask task;
  final _WaitingKind kind;
  final String actor;
  final String snippet;
  final DateTime timestamp;
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.badgeText,
    required this.badgeColor,
    required this.badgeBg,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String badgeText;
  final Color badgeColor;
  final Color badgeBg;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(1),
                            ),
                            child: Text(
                              badgeText,
                              style: AppTypography.tabular(
                                TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          const Divider(),
          child,
        ],
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
