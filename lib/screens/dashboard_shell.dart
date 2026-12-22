import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
// TODO(attendance): Uncomment AttendancePanel import once Attendance module is confirmed.
// import '../widgets/attendance_panel.dart';
import '../widgets/kpi_strip.dart';
import '../widgets/projects_panel.dart';
import '../widgets/sites_panel.dart';
import '../widgets/task_detail_panel.dart';
import '../widgets/tasks_table_panel.dart';

enum NavSection {
  home('Home', Icons.home_outlined, Icons.home_rounded),
  projects('Projects', Icons.folder_outlined, Icons.folder_rounded),
  sites('Sites', Icons.location_on_outlined, Icons.location_on_rounded),
  tasks('Tasks', Icons.view_kanban_outlined, Icons.view_kanban_rounded);
  // TODO(attendance): Uncomment once Attendance module is confirmed.
  // attendance('Attendance', Icons.schedule_outlined, Icons.schedule_rounded);

  const NavSection(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Connected Linear + Atlassian Jira Workspace Shell:
/// - 4 clean sections: Home, Projects, Sites, Tasks
/// - Projects -> Sites (with multiple Visits) -> Tasks (Site + In-house) are linked
/// - Built-in Role Switcher (Admin / Manager / Employee) to preview RBAC live
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  NavSection _section = NavSection.home;
  late List<ProjectItem> _projects;
  late List<ProjectSite> _sites;
  late List<WorkTask> _tasks;

  // Live preview role switcher (Admin / Manager / Employee)
  OrgRole _currentRole = OrgRole.admin;

  ProjectItem? _openedProject;
  ProjectSite? _openedSite;
  WorkTask? _openedTask;
  TaskStatus? _statusFilter;
  DateTime _lastPolledAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    final seed = MockSeedData.generateWorkspace();
    _projects = seed.projects;
    _sites = seed.sites;
    _tasks = seed.tasks;
  }

  TeamMember get _currentUser {
    return switch (_currentRole) {
      OrgRole.admin => kWorkspaceMembers[0], // Lalit Rawat (Admin)
      OrgRole.manager => kWorkspaceMembers[1], // Priya Verma (Manager)
      OrgRole.employee => kWorkspaceMembers[2], // Aarav Sharma (Employee)
    };
  }

  List<ProjectItem> get _visibleProjects {
    if (_currentRole.canManageProjectsAndSites) return _projects;
    final me = _currentUser;
    return _projects.where((p) => p.members.contains(me)).toList();
  }

  List<ProjectSite> get _visibleSites {
    if (_currentRole.canManageProjectsAndSites) return _sites;
    final me = _currentUser;
    final myProjectIds = _visibleProjects.map((p) => p.id).toSet();
    return _sites
        .where((s) =>
            myProjectIds.contains(s.projectId) ||
            s.assignedPeople.contains(me))
        .toList();
  }

  List<WorkTask> get _visibleTasks {
    if (_currentRole.canManageProjectsAndSites) return _tasks;
    final me = _currentUser;
    final myProjectIds = _visibleProjects.map((p) => p.id).toSet();
    return _tasks
        .where((t) =>
            myProjectIds.contains(t.projectId) ||
            t.assignee == me.name ||
            t.collaborators.contains(me))
        .toList();
  }

  void _switchRole(OrgRole role) {
    setState(() {
      _currentRole = role;
      _openedProject = null;
      _openedSite = null;
      _openedTask = null;
    });
  }

  void _refreshPoll() {
    setState(() => _lastPolledAt = DateTime.now());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Synced latest updates.'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _createProject({
    required String code,
    required String name,
    required String description,
    required ProjectStatus status,
    required List<TeamMember> members,
  }) {
    final now = DateTime.now();
    final project = ProjectItem(
      id: 'proj-${now.microsecondsSinceEpoch}',
      code: code,
      name: name,
      description: description,
      status: status,
      owner: _currentUser,
      createdAt: now,
      members: members.isEmpty ? [_currentUser] : members,
    );
    setState(() => _projects = [project, ..._projects]);
  }

  void _toggleProjectMember(ProjectItem project, TeamMember member) {
    setState(() {
      if (project.members.contains(member)) {
        project.members.remove(member);
      } else {
        project.members.add(member);
      }
    });
  }

  void _createSite({
    required String projectId,
    required String name,
    required DateTime scheduledAt,
    String? code,
    String? address,
    String? clientName,
    String? contactInfo,
    TeamMember? inCharge,
    required List<TeamMember> assignedPeople,
  }) {
    final proj = _projects.firstWhere((p) => p.id == projectId);
    final site = ProjectSite(
      id: 'site-${DateTime.now().microsecondsSinceEpoch}',
      projectId: proj.id,
      projectCode: proj.code,
      projectName: proj.name,
      name: name,
      scheduledAt: scheduledAt,
      code: code,
      address: address,
      clientName: clientName,
      contactInfo: contactInfo,
      inCharge: inCharge,
      assignedPeople: assignedPeople,
    );
    setState(() => _sites = [site, ..._sites]);
  }

  void _toggleSiteMember(ProjectSite site, TeamMember member) {
    setState(() {
      if (site.assignedPeople.contains(member)) {
        site.assignedPeople.remove(member);
      } else {
        site.assignedPeople.add(member);
      }
    });
  }

  void _addSiteVisit(
    ProjectSite site, {
    required DateTime visitedAt,
    required String purpose,
    String? notes,
    required List<TeamMember> visitors,
  }) {
    final visit = SiteVisit(
      id: 'visit-${DateTime.now().microsecondsSinceEpoch}',
      visitedAt: visitedAt,
      purpose: purpose,
      notes: notes,
      visitors: visitors,
      loggedBy: _currentUser.name,
    );
    setState(() => site.visits.insert(0, visit));
  }

  void _updateTaskStatus(WorkTask task, TaskStatus status) {
    setState(() {
      task.status = status;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
  }

  void _updateTaskPriority(WorkTask task, TaskPriority priority) {
    setState(() {
      task.priority = priority;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
  }

  void _toggleCollaborator(WorkTask task, TeamMember member) {
    setState(() {
      if (task.collaborators.contains(member)) {
        task.collaborators.remove(member);
      } else {
        task.collaborators.add(member);
      }
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
  }

  void _addComment(WorkTask task, List<dynamic> deltaJson) {
    final now = DateTime.now();
    setState(() {
      task.comments.insert(
        0,
        TaskComment(
          id: 'cmt-${now.microsecondsSinceEpoch}',
          authorName: _currentUser.name,
          authorInitials: _currentUser.initials,
          createdAt: now,
          deltaJson: deltaJson,
        ),
      );
      task.updatedAt = now;
      task.version += 1;
    });
  }

  void _updateComment(
      WorkTask task, String commentId, List<dynamic> deltaJson) {
    final now = DateTime.now();
    setState(() {
      final idx = task.comments.indexWhere((c) => c.id == commentId);
      if (idx != -1) {
        task.comments[idx].deltaJson = deltaJson;
        task.comments[idx].updatedAt = now;
        task.updatedAt = now;
        task.version += 1;
      }
    });
  }

  void _deleteComment(WorkTask task, String commentId) {
    setState(() {
      task.comments.removeWhere((c) => c.id == commentId);
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
  }

  void _createTask({
    required String title,
    required String projectCode,
    required String assignee,
    required TaskPriority priority,
    required TaskStatus status,
    String? siteId,
  }) {
    final now = DateTime.now();
    final proj = _projects.firstWhere(
      (p) => p.code == projectCode,
      orElse: () => _projects.first,
    );
    final site = siteId == null
        ? null
        : _sites.where((s) => s.id == siteId).firstOrNull;
    final owner = kWorkspaceMembers.firstWhere(
      (m) => m.name == assignee,
      orElse: () => _currentUser,
    );
    final newTask = WorkTask(
      id: 'new-${now.microsecondsSinceEpoch}',
      code: '${proj.code}-${101 + _tasks.length}',
      projectId: proj.id,
      projectCode: proj.code,
      projectName: proj.name,
      siteId: site?.id,
      siteName: site?.name,
      title: title,
      description: site != null
          ? 'Site task for ${site.name} under ${proj.name}.'
          : 'In-house task under ${proj.name}.',
      assignee: owner.name,
      status: status,
      priority: priority,
      elapsedMinutes: 0,
      createdAt: now,
      updatedAt: now,
      dueDate: now.add(const Duration(days: 3)),
      isOverdue: false,
      version: 1,
      collaborators: [owner],
    );
    setState(() => _tasks = [newTask, ..._tasks]);
  }

  void _openProjectPage(ProjectItem project, {required bool isDesktop}) {
    if (isDesktop) {
      setState(() {
        _section = NavSection.projects;
        _openedProject = project;
        _openedSite = null;
        _openedTask = null;
      });
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            backgroundColor: AppColors.pageBg,
            body: SafeArea(
              child: ProjectDetailPage(
                project: project,
                sites:
                    _visibleSites.where((s) => s.projectId == project.id).toList(),
                tasks:
                    _visibleTasks.where((t) => t.projectId == project.id).toList(),
                currentRole: _currentRole,
                onBack: () => Navigator.of(ctx).pop(),
                onOpenSite: (s) => _openSitePage(s, isDesktop: false),
                onOpenTask: (t) => _openTaskPage(t, isDesktop: false),
                onUpdateTaskStatus: (t, s) {
                  _updateTaskStatus(t, s);
                  setPageState(() {});
                },
                onCreateTaskInProject: ({
                  required title,
                  required projectCode,
                  required assignee,
                  required priority,
                  required status,
                  siteId,
                }) {
                  _createTask(
                    title: title,
                    projectCode: projectCode,
                    assignee: assignee,
                    priority: priority,
                    status: status,
                    siteId: siteId,
                  );
                  setPageState(() {});
                },
                onCreateSiteInProject: () => showCreateSiteDialog(
                  context: ctx,
                  projects: [project],
                  lockedProjectId: project.id,
                  onCreateSite: ({
                    required projectId,
                    required name,
                    required scheduledAt,
                    code,
                    address,
                    clientName,
                    contactInfo,
                    inCharge,
                    required assignedPeople,
                  }) {
                    _createSite(
                      projectId: projectId,
                      name: name,
                      scheduledAt: scheduledAt,
                      code: code,
                      address: address,
                      clientName: clientName,
                      contactInfo: contactInfo,
                      inCharge: inCharge,
                      assignedPeople: assignedPeople,
                    );
                    setPageState(() {});
                  },
                ),
                onToggleProjectMember: (m) {
                  _toggleProjectMember(project, m);
                  setPageState(() {});
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openSitePage(ProjectSite site, {required bool isDesktop}) {
    if (isDesktop) {
      setState(() {
        _openedSite = site;
        _openedTask = null;
      });
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            backgroundColor: AppColors.pageBg,
            body: SafeArea(
              child: SiteDetailPage(
                site: site,
                siteTasks:
                    _visibleTasks.where((t) => t.siteId == site.id).toList(),
                currentRole: _currentRole,
                onBack: () => Navigator.of(ctx).pop(),
                onOpenProject: () {
                  final proj = _projects.firstWhere((p) => p.id == site.projectId);
                  _openProjectPage(proj, isDesktop: false);
                },
                onOpenTask: (t) => _openTaskPage(t, isDesktop: false),
                onUpdateTaskStatus: (t, s) {
                  _updateTaskStatus(t, s);
                  setPageState(() {});
                },
                onToggleSiteMember: (m) {
                  _toggleSiteMember(site, m);
                  setPageState(() {});
                },
                onAddVisit: ({
                  required visitedAt,
                  required purpose,
                  notes,
                  required visitors,
                }) {
                  _addSiteVisit(
                    site,
                    visitedAt: visitedAt,
                    purpose: purpose,
                    notes: notes,
                    visitors: visitors,
                  );
                  setPageState(() {});
                },
                onCreateSiteTask: ({
                  required title,
                  required assignee,
                  required priority,
                }) {
                  _createTask(
                    title: title,
                    projectCode: site.projectCode,
                    assignee: assignee,
                    priority: priority,
                    status: TaskStatus.todo,
                    siteId: site.id,
                  );
                  setPageState(() {});
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openTaskPage(WorkTask task, {required bool isDesktop}) {
    if (isDesktop) {
      setState(() => _openedTask = task);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            backgroundColor: AppColors.pageBg,
            body: SafeArea(
              child: TaskDetailPanel(
                task: task,
                backLabel: _section.label,
                onBack: () => Navigator.of(ctx).pop(),
                onOpenProject: () {
                  final proj = _projects.firstWhere((p) => p.id == task.projectId);
                  _openProjectPage(proj, isDesktop: false);
                },
                onOpenSite: task.siteId == null
                    ? null
                    : () {
                        final site =
                            _sites.firstWhere((s) => s.id == task.siteId);
                        _openSitePage(site, isDesktop: false);
                      },
                onStatusChanged: (s) {
                  _updateTaskStatus(task, s);
                  setPageState(() {});
                },
                onPriorityChanged: (p) {
                  _updateTaskPriority(task, p);
                  setPageState(() {});
                },
                onToggleCollaborator: (m) {
                  _toggleCollaborator(task, m);
                  setPageState(() {});
                },
                onAddComment: (ops) {
                  _addComment(task, ops);
                  setPageState(() {});
                },
                onUpdateComment: (id, ops) {
                  _updateComment(task, id, ops);
                  setPageState(() {});
                },
                onDeleteComment: (id) {
                  _deleteComment(task, id);
                  setPageState(() {});
                },
                onAddAttachment: (att) {
                  setState(() => task.attachments.insert(0, att));
                  setPageState(() {});
                },
                onRemoveAttachment: (id) {
                  setState(
                      () => task.attachments.removeWhere((a) => a.id == id));
                  setPageState(() {});
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 980;
        final mainPage = _buildMainSection(isDesktop: isDesktop);

        if (isDesktop) {
          return Scaffold(
            backgroundColor: AppColors.pageBg,
            body: Row(
              children: [
                _JiraSidebar(
                  selected: _section,
                  currentUser: _currentUser,
                  currentRole: _currentRole,
                  onSwitchRole: _switchRole,
                  onSelect: (s) => setState(() {
                    _section = s;
                    _openedProject = null;
                    _openedSite = null;
                    _openedTask = null;
                  }),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _buildDesktopBody(mainPage)),
              ],
            ),
          );
        }

        // Clean Mobile Layout
        return Scaffold(
          backgroundColor: AppColors.pageBg,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            elevation: 0,
            scrolledUnderElevation: 0,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1),
            ),
            titleSpacing: 16,
            title: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(1),
                  ),
                  child: const Icon(Icons.layers_rounded,
                      color: Colors.white, size: 17),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _section == NavSection.home ? 'WorkOps' : _section.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              PopupMenuButton<OrgRole>(
                tooltip: 'Switch role preview',
                onSelected: _switchRole,
                itemBuilder: (_) => OrgRole.values
                    .map(
                      (r) => PopupMenuItem(
                        value: r,
                        child: Text(
                          r == _currentRole ? '✓ ${r.label}' : r.label,
                          style: TextStyle(
                            fontWeight: r == _currentRole
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(1),
                  ),
                  child: Text(
                    _currentRole.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _refreshPoll,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          body: mainPage,
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: NavigationBar(
              selectedIndex: _section.index,
              height: 64,
              backgroundColor: AppColors.surface,
              indicatorColor: AppColors.primarySoft,
              onDestinationSelected: (i) =>
                  setState(() => _section = NavSection.values[i]),
              destinations: NavSection.values
                  .map(
                    (s) => NavigationDestination(
                      icon: Icon(s.icon, color: AppColors.textSecondary),
                      selectedIcon:
                          Icon(s.selectedIcon, color: AppColors.primary),
                      label: s.label,
                    ),
                  )
                  .toList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopBody(Widget mainPage) {
    if (_openedTask != null) {
      final t = _openedTask!;
      return TaskDetailPanel(
        task: t,
        backLabel: _openedSite != null
            ? _openedSite!.name
            : _openedProject != null
                ? _openedProject!.code
                : _section.label,
        onBack: () => setState(() => _openedTask = null),
        onOpenProject: () {
          final proj = _projects.firstWhere((p) => p.id == t.projectId);
          _openProjectPage(proj, isDesktop: true);
        },
        onOpenSite: t.siteId == null
            ? null
            : () {
                final site = _sites.firstWhere((s) => s.id == t.siteId);
                _openSitePage(site, isDesktop: true);
              },
        onStatusChanged: (s) => _updateTaskStatus(t, s),
        onPriorityChanged: (p) => _updateTaskPriority(t, p),
        onToggleCollaborator: (m) => _toggleCollaborator(t, m),
        onAddComment: (ops) => _addComment(t, ops),
        onUpdateComment: (id, ops) => _updateComment(t, id, ops),
        onDeleteComment: (id) => _deleteComment(t, id),
        onAddAttachment: (att) => setState(() => t.attachments.insert(0, att)),
        onRemoveAttachment: (id) =>
            setState(() => t.attachments.removeWhere((a) => a.id == id)),
      );
    }

    if (_openedSite != null) {
      final site = _openedSite!;
      return SiteDetailPage(
        site: site,
        siteTasks: _visibleTasks.where((t) => t.siteId == site.id).toList(),
        currentRole: _currentRole,
        backLabel: _openedProject != null ? _openedProject!.code : 'Sites',
        onBack: () => setState(() => _openedSite = null),
        onOpenProject: () {
          final proj = _projects.firstWhere((p) => p.id == site.projectId);
          _openProjectPage(proj, isDesktop: true);
        },
        onOpenTask: (t) => _openTaskPage(t, isDesktop: true),
        onUpdateTaskStatus: _updateTaskStatus,
        onToggleSiteMember: (m) => _toggleSiteMember(site, m),
        onAddVisit: ({
          required visitedAt,
          required purpose,
          notes,
          required visitors,
        }) =>
            _addSiteVisit(
          site,
          visitedAt: visitedAt,
          purpose: purpose,
          notes: notes,
          visitors: visitors,
        ),
        onCreateSiteTask: ({
          required title,
          required assignee,
          required priority,
        }) =>
            _createTask(
          title: title,
          projectCode: site.projectCode,
          assignee: assignee,
          priority: priority,
          status: TaskStatus.todo,
          siteId: site.id,
        ),
      );
    }

    if (_openedProject != null) {
      final proj = _openedProject!;
      return ProjectDetailPage(
        project: proj,
        sites: _visibleSites.where((s) => s.projectId == proj.id).toList(),
        tasks: _visibleTasks.where((t) => t.projectId == proj.id).toList(),
        currentRole: _currentRole,
        onBack: () => setState(() => _openedProject = null),
        onOpenSite: (s) => _openSitePage(s, isDesktop: true),
        onOpenTask: (t) => _openTaskPage(t, isDesktop: true),
        onUpdateTaskStatus: _updateTaskStatus,
        onCreateTaskInProject: _createTask,
        onCreateSiteInProject: () => showCreateSiteDialog(
          context: context,
          projects: [proj],
          lockedProjectId: proj.id,
          onCreateSite: _createSite,
        ),
        onToggleProjectMember: (m) => _toggleProjectMember(proj, m),
      );
    }

    return Column(
      children: [
        _CleanTopBar(
          section: _section,
          lastPolledAt: _lastPolledAt,
          onRefresh: _refreshPoll,
        ),
        const Divider(),
        Expanded(child: mainPage),
      ],
    );
  }

  Widget _buildMainSection({required bool isDesktop}) {
    final pad = EdgeInsets.all(isDesktop ? 24 : 16);

    switch (_section) {
      case NavSection.home:
        return _buildHomePage(pad: pad, isDesktop: isDesktop);

      case NavSection.projects:
        return Padding(
          padding: pad,
          child: ProjectsListView(
            projects: _visibleProjects,
            sites: _visibleSites,
            tasks: _visibleTasks,
            currentRole: _currentRole,
            onOpenProject: (p) => _openProjectPage(p, isDesktop: isDesktop),
            onCreateProject: _createProject,
          ),
        );

      case NavSection.sites:
        return Padding(
          padding: pad,
          child: SitesListView(
            sites: _visibleSites,
            projects: _visibleProjects,
            tasks: _visibleTasks,
            currentRole: _currentRole,
            onOpenSite: (s) => _openSitePage(s, isDesktop: isDesktop),
            onCreateSite: _createSite,
          ),
        );

      case NavSection.tasks:
        return Padding(
          padding: pad,
          child: TasksTablePanel(
            tasks: _visibleTasks,
            projects: _visibleProjects,
            sites: _visibleSites,
            selectedTaskId: _openedTask?.id,
            statusFilter: _statusFilter,
            onStatusFilterChanged: (s) => setState(() => _statusFilter = s),
            onSelectTask: (t) => _openTaskPage(t, isDesktop: isDesktop),
            onUpdateTaskStatus: _updateTaskStatus,
            onCreateTask: _createTask,
          ),
        );
    }
  }

  Widget _buildHomePage({
    required EdgeInsets pad,
    required bool isDesktop,
  }) {
    final tasks = _visibleTasks;
    final inProgressCount =
        tasks.where((t) => t.status == TaskStatus.inProgress).length;
    final overdueCount = tasks.where((t) => t.isOverdue).length;
    final blockedCount =
        tasks.where((t) => t.status == TaskStatus.blocked).length;
    final inReviewCount =
        tasks.where((t) => t.status == TaskStatus.inReview).length;
    final completedTasks =
        tasks.where((t) => t.status == TaskStatus.done).toList();
    final avgMinutes = completedTasks.isEmpty
        ? 0
        : completedTasks.fold<int>(0, (sum, t) => sum + t.elapsedMinutes) ~/
            completedTasks.length;

    final topTasks =
        tasks.where((t) => t.status != TaskStatus.done).take(7).toList();

    return SingleChildScrollView(
      padding: pad,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // TODO(attendance): Re-enable CheckInHeroCard here once Attendance is confirmed.

              KpiHighlightRow(
                inProgressCount: inProgressCount,
                overdueCount: overdueCount,
                blockedCount: blockedCount,
                inReviewCount: inReviewCount,
                completedCount: completedTasks.length,
                totalTasks: tasks.length,
                avgCompletionMinutes: avgMinutes,
                onTapInProgress: () => setState(() {
                  _statusFilter = TaskStatus.inProgress;
                  _section = NavSection.tasks;
                }),
                onTapOverdue: () => setState(() {
                  _statusFilter = TaskStatus.blocked;
                  _section = NavSection.tasks;
                }),
                onTapInReview: () => setState(() {
                  _statusFilter = TaskStatus.inReview;
                  _section = NavSection.tasks;
                }),
                onTapCompleted: () => setState(() {
                  _statusFilter = TaskStatus.done;
                  _section = NavSection.tasks;
                }),
              ),
              const SizedBox(height: 22),

              Container(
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
                      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'My Active Tasks',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => _section = NavSection.tasks),
                            child: const Text('Open Board →'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(),
                    ...topTasks.map(
                      (task) => Column(
                        children: [
                          InkWell(
                            onTap: () =>
                                _openTaskPage(task, isDesktop: isDesktop),
                            hoverColor: AppColors.rowHover,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 13),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 74,
                                    child: Text(
                                      task.code,
                                      style: AppTypography.tabular(
                                        const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      task.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (isDesktop && task.siteName != null) ...[
                                    const SizedBox(width: 10),
                                    Container(
                                      constraints:
                                          const BoxConstraints(maxWidth: 160),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.emeraldTint,
                                        borderRadius: BorderRadius.circular(1),
                                      ),
                                      child: Text(
                                        task.siteName!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.emerald,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 10),
                                  JiraStatusLozenge(status: task.status),
                                  if (isDesktop) ...[
                                    const SizedBox(width: 16),
                                    SizedBox(
                                      width: 64,
                                      child: Text(
                                        formatShortDate(task.dueDate),
                                        textAlign: TextAlign.right,
                                        style: AppTypography.tabular(
                                          TextStyle(
                                            fontSize: 12.5,
                                            color: task.isOverdue
                                                ? AppColors.alertRed
                                                : AppColors.textMuted,
                                            fontWeight: task.isOverdue
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (task != topTasks.last) const Divider(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Light Atlassian Jira style navigation sidebar with Role Switcher for RBAC testing.
class _JiraSidebar extends StatelessWidget {
  const _JiraSidebar({
    required this.selected,
    required this.currentUser,
    required this.currentRole,
    required this.onSwitchRole,
    required this.onSelect,
  });

  final NavSection selected;
  final TeamMember currentUser;
  final OrgRole currentRole;
  final ValueChanged<OrgRole> onSwitchRole;
  final ValueChanged<NavSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 226,
      color: AppColors.sidebarBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(1),
                  ),
                  child: const Icon(Icons.layers_rounded,
                      color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'WorkOps',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Text(
              'WORKSPACE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(height: 4),
          ...NavSection.values.map((section) {
            final isSelected = section == selected;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Material(
                color: isSelected ? AppColors.primarySoft : Colors.transparent,
                borderRadius: BorderRadius.circular(1),
                child: InkWell(
                  borderRadius: BorderRadius.circular(1),
                  hoverColor: AppColors.primarySoft.withValues(alpha: 0.6),
                  onTap: () => onSelect(section),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          isSelected ? section.selectedIcon : section.icon,
                          size: 19,
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            section.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.primary
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: PopupMenuButton<OrgRole>(
              tooltip: 'Switch role (Admin / Manager / Employee)',
              onSelected: onSwitchRole,
              itemBuilder: (_) => OrgRole.values
                  .map(
                    (r) => PopupMenuItem<OrgRole>(
                      value: r,
                      child: Text(
                        r == currentRole
                            ? '✓ Preview as ${r.label}'
                            : 'Preview as ${r.label}',
                        style: TextStyle(
                          fontWeight: r == currentRole
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(1),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        currentUser.initials,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentUser.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Role: ${currentRole.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.unfold_more_rounded,
                        size: 16, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CleanTopBar extends StatelessWidget {
  const _CleanTopBar({
    required this.section,
    required this.lastPolledAt,
    required this.onRefresh,
  });

  final NavSection section;
  final DateTime lastPolledAt;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Text(
            section.label,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          Text(
            'Synced ${formatTimeHm(lastPolledAt)}',
            style: AppTypography.tabular(
              const TextStyle(
                fontSize: 12.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Refresh',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded,
                size: 19, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
