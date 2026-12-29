import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../services/api_client.dart';
import '../services/browser_helpers.dart';
import '../theme/app_theme.dart';
// TODO(attendance): Uncomment AttendancePanel & KpiStrip imports once Attendance module is confirmed.
// import '../widgets/attendance_panel.dart';
// import '../widgets/kpi_strip.dart';
import '../widgets/admin_team_panel.dart';
import '../widgets/calendar_panel.dart';
import '../widgets/create_task_modal.dart';
import '../widgets/global_search_bar.dart';
import '../widgets/home_panel.dart';
import '../widgets/projects_panel.dart';
import '../widgets/reports_panel.dart';
import '../widgets/sites_panel.dart';
import '../widgets/task_detail_panel.dart';
import '../widgets/tasks_table_panel.dart';

enum NavSection {
  home('Home', Icons.home_outlined, Icons.home_rounded),
  projects('Projects', Icons.folder_outlined, Icons.folder_rounded),
  tasks('Tasks', Icons.view_kanban_outlined, Icons.view_kanban_rounded),
  sites('Sites', Icons.location_on_outlined, Icons.location_on_rounded),
  calendar('Calendar', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
  reports('Reports', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  team('Team', Icons.groups_outlined, Icons.groups_rounded);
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
  const DashboardShell({
    super.key,
    this.apiClient,
    this.session,
    this.onSignOut,
  });

  final ApiClient? apiClient;
  final AuthSession? session;
  final VoidCallback? onSignOut;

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
  String? _projectFilter;
  bool _overdueOnly = false;
  bool _openOnly = false;
  String? _assigneeFilter;
  DateTime _lastPolledAt = DateTime.now();

  // Collapsible navbar state: starts hidden behind burger icon until opened/pinned
  bool _isNavPinned = false;
  bool _isNavOpen = false;

  void _openTasksFiltered({
    String? projectCode,
    TaskStatus? status,
    bool overdueOnly = false,
    bool openOnly = false,
    String? assignee,
  }) {
    setState(() {
      _section = NavSection.tasks;
      _openedProject = null;
      _openedSite = null;
      _openedTask = null;
      _projectFilter = projectCode;
      _statusFilter = status;
      _overdueOnly = overdueOnly;
      _openOnly = openOnly;
      _assigneeFilter = assignee;
    });
  }

  bool get _isLiveApi => widget.apiClient != null && widget.session != null;
  bool _loadingServer = false;
  Timer? _pollTimer;
  List<Map<String, dynamic>> _notifications = [];
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    if (_isLiveApi) {
      final s = widget.session!;
      _currentRole = s.isAdmin
          ? OrgRole.admin
          : s.isManager
              ? OrgRole.manager
              : OrgRole.employee;
      _projects = [];
      _sites = [];
      _tasks = [];
      _loadFromServer();
      _pollTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) {
          if (mounted && !_loadingServer) _loadFromServer();
        },
      );
    } else {
      kWorkspaceMembers = List<TeamMember>.from(kDefaultMockMembers);
      final seed = MockSeedData.generateWorkspace();
      _projects = seed.projects;
      _sites = seed.sites;
      _tasks = seed.tasks;
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadFromServer({bool showToast = false}) async {
    final api = widget.apiClient;
    if (api == null) return;
    setState(() => _loadingServer = true);
    try {
      final rawEmployees = await api.fetchEmployees();
      if (rawEmployees.isNotEmpty) {
        kWorkspaceMembers = rawEmployees.map((e) {
          final first = (e['first_name'] as String?) ?? '';
          final last = (e['last_name'] as String?) ?? '';
          final fullName = '$first $last'.trim();
          final initials = (first.isNotEmpty && last.isNotEmpty)
              ? '${first[0]}${last[0]}'.toUpperCase()
              : (fullName.length >= 2
                  ? fullName.substring(0, 2).toUpperCase()
                  : fullName.toUpperCase());
          return TeamMember(
            employeeId: e['employee_id'] as String?,
            name: fullName.isEmpty ? (e['employee_code'] as String) : fullName,
            initials: initials,
            role: (e['designation'] as String?) ?? 'Member',
            orgRole: OrgRole.employee,
          );
        }).toList();
      }

      final rawProjects = await api.fetchProjects();
      final rawSites = await api.fetchSites();
      final rawTasks = await api.fetchTasks();

      List<TeamMember> parseMembers(dynamic rawList) {
        final list = (rawList as List?) ?? const [];
        return list.map((a) {
          final m = a as Map<String, dynamic>;
          final empId = m['employee_id'] as String?;
          final existing = empId == null
              ? null
              : kWorkspaceMembers
                  .where((w) => w.employeeId == empId)
                  .firstOrNull;
          if (existing != null) return existing;
          final first = (m['first_name'] as String?) ?? '';
          final last = (m['last_name'] as String?) ?? '';
          final fullName = '$first $last'.trim();
          final initials = (first.isNotEmpty && last.isNotEmpty)
              ? '${first[0]}${last[0]}'.toUpperCase()
              : (fullName.length >= 2
                  ? fullName.substring(0, 2).toUpperCase()
                  : 'U');
          return TeamMember(
            employeeId: empId,
            name: fullName.isEmpty ? 'User' : fullName,
            initials: initials,
            role: (m['designation'] as String?) ?? 'Member',
            orgRole: OrgRole.employee,
          );
        }).toList();
      }

      final loadedProjects = rawProjects.map((j) {
        final members = parseMembers(j['members']);
        return ProjectItem(
          id: j['project_id'] as String,
          code: j['project_code'] as String,
          name: j['project_name'] as String,
          description: (j['description'] as String?) ?? '',
          status: _parseProjectStatus(j['project_status'] as String?),
          owner: members.isNotEmpty ? members.first : _currentUser,
          createdAt: DateTime.tryParse((j['created_at'] as String?) ?? '') ??
              DateTime.now(),
          startDate: j['start_date'] != null
              ? DateTime.tryParse(j['start_date'] as String)
              : null,
          dueDate: j['end_date'] != null
              ? DateTime.tryParse(j['end_date'] as String)
              : null,
          members: members,
        );
      }).toList();

      final loadedSites = <ProjectSite>[];
      for (final j in rawSites) {
        final siteId = j['site_id'] as String;
        final rawVisits = await api.fetchSiteVisits(siteId);
        final visits = rawVisits.map((v) {
          final visitors = parseMembers(v['visitors']);
          return SiteVisit(
            id: v['visit_id'] as String,
            visitedAt: DateTime.tryParse((v['visited_at'] as String?) ?? '') ??
                DateTime.now(),
            purpose: (v['purpose'] as String?) ?? '',
            notes: v['notes'] as String?,
            visitors: visitors,
            loggedBy: _currentUser.name,
          );
        }).toList();

        loadedSites.add(
          ProjectSite(
            id: siteId,
            projectId: j['project_id'] as String,
            projectCode: (j['project_code'] as String?) ?? '',
            projectName: (j['project_name'] as String?) ?? '',
            code: j['site_code'] as String?,
            name: j['site_name'] as String,
            scheduledAt:
                DateTime.tryParse((j['scheduled_at'] as String?) ?? '') ??
                    DateTime.tryParse((j['created_at'] as String?) ?? '') ??
                    DateTime.now(),
            address: j['address'] as String?,
            city: j['city'] as String?,
            state: j['state'] as String?,
            postalCode: j['postal_code'] as String?,
            country: j['country'] as String?,
            latitude: (j['latitude'] as num?)?.toDouble(),
            longitude: (j['longitude'] as num?)?.toDouble(),
            clientName: j['client_name'] as String?,
            contactInfo: j['contact_info'] as String?,
            status: _parseSiteStatus(j['site_status'] as String?),
            assignedPeople: parseMembers(j['members']),
            visits: visits,
          ),
        );
      }

      final loadedTasks = rawTasks.map((j) {
        final now = DateTime.now();
        final assignees = parseMembers(j['assignees']);

        return WorkTask(
          id: j['task_id'] as String,
          code: j['task_code'] as String,
          projectId: j['project_id'] as String,
          projectCode: (j['project_code'] as String?) ?? '',
          projectName: (j['project_name'] as String?) ?? '',
          siteId: j['site_id'] as String?,
          siteName: j['site_name'] as String?,
          parentTaskId: j['parent_task_id'] as String?,
          title: j['title'] as String,
          description: (j['description'] as String?) ?? '',
          assignee: assignees.isNotEmpty ? assignees.first.name : 'Unassigned',
          assignedBy: ((j['created_by_name'] as String?) ?? '').isNotEmpty
              ? j['created_by_name'] as String
              : null,
          status: _parseTaskStatus(j['task_status'] as String?),
          priority: _parseTaskPriority(j['priority'] as String?),
          elapsedMinutes: (j['elapsed_minutes'] as int?) ?? 0,
          createdAt:
              DateTime.tryParse((j['created_at'] as String?) ?? '') ?? now,
          updatedAt:
              DateTime.tryParse((j['updated_at'] as String?) ?? '') ?? now,
          startDate: j['start_date'] != null
              ? DateTime.tryParse(j['start_date'] as String)
              : null,
          dueDate: j['due_date'] != null
              ? (DateTime.tryParse(j['due_date'] as String) ?? now)
              : now.add(const Duration(days: 3)),
          version: (j['version'] as int?) ?? 1,
          collaborators: assignees,
        );
      }).toList();

      Map<String, dynamic>? notifData;
      try {
        notifData = await api.fetchNotifications();
      } catch (_) {}

      if (!mounted) return;
      final refreshedProject = _openedProject == null
          ? null
          : loadedProjects
              .where((p) => p.id == _openedProject!.id)
              .firstOrNull;
      final refreshedSite = _openedSite == null
          ? null
          : loadedSites.where((s) => s.id == _openedSite!.id).firstOrNull;
      final refreshedTask = _openedTask == null
          ? null
          : loadedTasks.where((t) => t.id == _openedTask!.id).firstOrNull;
      if (refreshedTask != null && _openedTask != null) {
        refreshedTask.comments
          ..clear()
          ..addAll(_openedTask!.comments);
      }

      setState(() {
        _projects = loadedProjects;
        _sites = loadedSites;
        _tasks = loadedTasks;
        if (_openedProject != null) _openedProject = refreshedProject;
        if (_openedSite != null) _openedSite = refreshedSite;
        if (_openedTask != null) _openedTask = refreshedTask;
        if (notifData != null) {
          _unreadNotifications = (notifData['unread_count'] as int?) ?? 0;
          _notifications = List<Map<String, dynamic>>.from(
              (notifData['notifications'] as List?) ?? const []);
        }
        _lastPolledAt = DateTime.now();
      });
      if (refreshedTask != null) {
        unawaited(_loadTaskComments(refreshedTask));
      }
      if (showToast) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Synced with PostgreSQL server.'),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sync failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingServer = false);
    }
  }

  ProjectStatus _parseProjectStatus(String? s) => switch (s) {
        'active' => ProjectStatus.active,
        'on_hold' => ProjectStatus.onHold,
        'completed' => ProjectStatus.completed,
        'cancelled' => ProjectStatus.cancelled,
        _ => ProjectStatus.planned,
      };

  SiteStatus _parseSiteStatus(String? s) => switch (s) {
        'on_hold' || 'suspended' => SiteStatus.onHold,
        'completed' => SiteStatus.completed,
        _ => SiteStatus.active,
      };

  TaskStatus _parseTaskStatus(String? s) => switch (s) {
        'in_progress' => TaskStatus.inProgress,
        'blocked' => TaskStatus.blocked,
        'in_review' => TaskStatus.inReview,
        'completed' => TaskStatus.done,
        _ => TaskStatus.todo,
      };

  String _toApiTaskStatus(TaskStatus s) => switch (s) {
        TaskStatus.todo => 'open',
        TaskStatus.inProgress => 'in_progress',
        TaskStatus.blocked => 'blocked',
        TaskStatus.inReview => 'in_review',
        TaskStatus.done => 'completed',
      };

  TaskPriority _parseTaskPriority(String? s) => switch (s) {
        'low' => TaskPriority.low,
        'high' => TaskPriority.high,
        'critical' || 'urgent' => TaskPriority.urgent,
        _ => TaskPriority.medium,
      };

  String _toApiPriority(TaskPriority p) => switch (p) {
        TaskPriority.low => 'low',
        TaskPriority.medium => 'medium',
        TaskPriority.high => 'high',
        TaskPriority.urgent => 'critical',
      };

  String _toApiProjectStatus(ProjectStatus s) => switch (s) {
        ProjectStatus.planned => 'planned',
        ProjectStatus.active => 'active',
        ProjectStatus.onHold => 'on_hold',
        ProjectStatus.completed => 'completed',
        ProjectStatus.cancelled => 'cancelled',
      };

  String _formatIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  TeamMember get _currentUser {
    if (_isLiveApi) {
      final s = widget.session!;
      if (s.employeeId != null) {
        final matched = kWorkspaceMembers
            .where((m) => m.employeeId == s.employeeId)
            .firstOrNull;
        if (matched != null) {
          return TeamMember(
            employeeId: matched.employeeId,
            name: matched.name,
            initials: matched.initials,
            role: matched.role,
            orgRole: _currentRole,
          );
        }
      }
      final parts = s.fullName.trim().split(RegExp(r'\s+'));
      final initials = parts.length >= 2
          ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
          : s.username.substring(0, s.username.length >= 2 ? 2 : 1).toUpperCase();
      return TeamMember(
        employeeId: s.employeeId,
        name: s.fullName,
        initials: initials,
        role: _currentRole.label,
        orgRole: _currentRole,
      );
    }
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
    if (_isLiveApi) {
      _loadFromServer(showToast: true);
      return;
    }
    setState(() => _lastPolledAt = DateTime.now());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Synced latest updates.'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  Future<void> _showMobileSearchDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        title: const Text('Search Workspace'),
        content: SizedBox(
          width: 340,
          child: GlobalSearchBar(
            maxWidth: 320,
            projects: _visibleProjects,
            sites: _visibleSites,
            tasks: _visibleTasks,
            onOpenProject: (p) {
              Navigator.of(ctx).pop();
              _openProjectPage(p, isDesktop: false);
            },
            onOpenSite: (s) {
              Navigator.of(ctx).pop();
              _openSitePage(s, isDesktop: false);
            },
            onOpenTask: (t) {
              Navigator.of(ctx).pop();
              _openTaskPage(t, isDesktop: false);
            },
            onSelectPerson: (m) {
              Navigator.of(ctx).pop();
              _openTasksFiltered(
                assignee: m.name,
                openOnly: false,
                overdueOnly: false,
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showQuickCreateTaskDialog() async {
    await showCreateTaskModal(
      context: context,
      projects: _visibleProjects,
      sites: _visibleSites,
      existingTasks: _visibleTasks,
      currentUser: _currentUser,
      onCreateTask: _createTask,
    );
  }

  void _createProject({
    required String code,
    required String name,
    required String description,
    required ProjectStatus status,
    required List<TeamMember> members,
    Map<String, String> memberRoles = const {},
    DateTime? startDate,
    DateTime? endDate,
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
      dueDate: endDate,
      members: members.isEmpty ? [_currentUser] : members,
    );
    setState(() => _projects = [project, ..._projects]);
    if (_isLiveApi) {
      final memberIds = members
          .map((m) => m.employeeId)
          .whereType<String>()
          .toList();
      widget.apiClient!
          .createProject(
            projectCode: '',
            projectName: name,
            description: description,
            startDate: startDate != null ? _formatIsoDate(startDate) : null,
            endDate: endDate != null ? _formatIsoDate(endDate) : null,
            projectStatus: _toApiProjectStatus(status),
            memberIds: memberIds,
            memberRoles: memberRoles,
          )
          .then((_) => _loadFromServer())
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Create project failed: $e')));
        }
      });
    }
  }

  void _toggleProjectMember(ProjectItem project, TeamMember member) {
    final removing = project.members.contains(member);
    setState(() {
      if (removing) {
        project.members.remove(member);
      } else {
        project.members.add(member);
      }
    });
    if (_isLiveApi && member.employeeId != null) {
      widget.apiClient!
          .toggleProjectMember(
            projectId: project.id,
            employeeId: member.employeeId!,
            remove: removing,
          )
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update project member: $e')));
        }
      });
    }
  }

  void _createSite({
    required String projectId,
    required String name,
    required DateTime scheduledAt,
    String? code,
    String? address,
    String? city,
    String? state,
    String? postalCode,
    String? country,
    double? latitude,
    double? longitude,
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
    if (_isLiveApi) {
      final providedCode = (code != null && code.trim().isNotEmpty)
          ? code.trim().toUpperCase()
          : '';
      widget.apiClient!
          .createSite({
            'project_id': proj.id,
            'site_code': providedCode,
            'site_name': name,
            'address': address,
            'city': city,
            'state': state,
            'postal_code': postalCode,
            'country': country,
            'latitude': latitude,
            'longitude': longitude,
            'client_name': clientName,
            'contact_info': contactInfo,
            'in_charge_employee_id': inCharge?.employeeId,
            'member_ids': assignedPeople
                .map((m) => m.employeeId)
                .whereType<String>()
                .toList(),
            'scheduled_at': scheduledAt.toUtc().toIso8601String(),
            'site_status': 'active',
          })
          .then((_) => _loadFromServer())
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Create site failed: $e')));
        }
      });
    }
  }

  void _toggleSiteMember(ProjectSite site, TeamMember member) {
    final removing = site.assignedPeople.contains(member);
    setState(() {
      if (removing) {
        site.assignedPeople.remove(member);
      } else {
        site.assignedPeople.add(member);
      }
    });
    if (_isLiveApi && member.employeeId != null) {
      widget.apiClient!
          .toggleSiteMember(
            siteId: site.id,
            employeeId: member.employeeId!,
            remove: removing,
          )
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update site member: $e')));
        }
      });
    }
  }

  Future<void> _openAttachment(AttachedDocument att) async {
    try {
      final bytes = att.bytes ??
          (_isLiveApi
              ? await widget.apiClient!.downloadAttachmentBytes(att.id)
              : null);
      if (bytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('File data unavailable.')),
          );
        }
        return;
      }

      // In-app zoomable preview for images (works seamlessly on both mobile & web)
      if (att.mimeType.startsWith('image/') && mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            backgroundColor: AppColors.surface,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            att.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 4,
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return;
      }

      final opened = openBytesInBrowser(bytes, att.fileName, att.mimeType);
      if (!opened && mounted) {
        final savedPath = saveBytesToLocalFile(bytes, att.fileName);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              savedPath != null
                  ? 'Saved ${att.fileName} (${formatFileSize(bytes.length)}) to $savedPath'
                  : 'Downloaded ${att.fileName} (${formatFileSize(bytes.length)})',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open attachment: $e')),
        );
      }
    }
  }

  Future<void> _showProfileDialog() async {
    final myTasks = _visibleTasks.where((t) {
      return t.assignee == _currentUser.name ||
          t.collaborators.any((m) => m.name == _currentUser.name);
    }).toList();
    final openCount = myTasks.where((t) => t.isOpen).length;
    final doneCount =
        myTasks.where((t) => t.status == TaskStatus.done).length;
    final email = widget.session?.email ?? '-';
    final username = widget.session?.username ?? '-';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        contentPadding: const EdgeInsets.all(22),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      _currentUser.initials,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentUser.name,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            _currentRole.label.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              _profileInfoRow('Username', username),
              const SizedBox(height: 8),
              _profileInfoRow('Email', email),
              const SizedBox(height: 8),
              _profileInfoRow('Designation', _currentUser.role),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _profileStatBox('Projects', '${_visibleProjects.length}'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _profileStatBox('Open Tasks', '$openCount'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _profileStatBox('Completed', '$doneCount'),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          if (_isLiveApi)
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                _showChangePasswordDialog();
              },
              icon: const Icon(Icons.lock_reset_rounded, size: 15),
              label: const Text('Change Password'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _profileInfoRow(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _profileStatBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: AppTypography.tabular(TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            )),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    if (!_isLiveApi) return;
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Change Password'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: currentCtrl,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Current Password *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: newCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password *',
                    hintText: 'Minimum 8 characters',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Confirm New Password *'),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      error!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.alertRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (currentCtrl.text.isEmpty || newCtrl.text.length < 8) {
                        setDialogState(() => error =
                            'Enter current password and a new password (min 8 chars).');
                        return;
                      }
                      if (newCtrl.text != confirmCtrl.text) {
                        setDialogState(
                            () => error = 'New passwords do not match.');
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await widget.apiClient!.changePassword(
                          currentPassword: currentCtrl.text,
                          newPassword: newCtrl.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Password updated successfully.')),
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          error = '$e';
                        });
                      }
                    },
              child: const Text('Update Password'),
            ),
          ],
        ),
      ),
    );

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _updateProject(
    ProjectItem project, {
    required String name,
    required String description,
    required ProjectStatus status,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_isLiveApi) {
      try {
        await widget.apiClient!.patchProject(project.id, {
          'project_name': name,
          'description': description,
          'project_status': _toApiProjectStatus(status),
          if (startDate != null) 'start_date': _formatIsoDate(startDate),
          if (endDate != null) 'end_date': _formatIsoDate(endDate),
        });
        await _loadFromServer();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update project: $e')));
        }
      }
    }
  }

  Future<void> _updateSite(
    ProjectSite site, {
    required String name,
    String? address,
    String? city,
    String? state,
    String? clientName,
    String? contactInfo,
    required SiteStatus status,
    required DateTime scheduledAt,
  }) async {
    if (_isLiveApi) {
      try {
        await widget.apiClient!.patchSite(site.id, {
          'site_name': name,
          'address': address ?? '',
          'city': city ?? '',
          'state': state ?? '',
          'client_name': clientName ?? '',
          'contact_info': contactInfo ?? '',
          'site_status': switch (status) {
            SiteStatus.active => 'active',
            SiteStatus.onHold => 'suspended',
            SiteStatus.completed => 'completed',
          },
          'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        });
        await _loadFromServer();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update site: $e')));
        }
      }
    }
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
    if (_isLiveApi) {
      widget.apiClient!
          .createSiteVisit(
            siteId: site.id,
            visitedAt: visitedAt,
            purpose: purpose,
            notes: notes,
            visitorIds: visitors
                .map((m) => m.employeeId)
                .whereType<String>()
                .toList(),
          )
          .then((_) => _loadFromServer())
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Save visit failed: $e')));
        }
      });
    }
  }

  void _updateTaskTitle(WorkTask task, String newTitle) {
    setState(() {
      task.title = newTitle;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!.patchTask(task.id, {
        'title': newTitle,
      }).catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Rename failed: $e')));
        }
        return <String, dynamic>{};
      });
    }
  }

  void _updateTaskDescription(WorkTask task, String newDescription) {
    final prevVersion = task.version;
    setState(() {
      task.description = newDescription;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!.patchTask(task.id, {
        'description': newDescription,
        'version': prevVersion,
      }).catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update description: $e')));
        }
        return <String, dynamic>{};
      });
    }
  }

  void _updateTaskProject(WorkTask task, ProjectItem? project) {
    final prevVersion = task.version;
    setState(() {
      task.projectId = project?.id ?? '';
      task.projectCode = project?.code ?? '';
      task.projectName = project?.name ?? 'Unassigned';
      task.siteId = null;
      task.siteName = null;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!.patchTask(task.id, {
        'project_id': project?.id ?? '',
        'version': prevVersion,
      }).catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update project: $e')));
        }
        return <String, dynamic>{};
      });
    }
  }

  void _updateTaskStatus(WorkTask task, TaskStatus status) {
    setState(() {
      task.status = status;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!.patchTask(task.id, {
        'task_status': _toApiTaskStatus(status),
      }).catchError((_) => <String, dynamic>{});
    }
  }

  void _updateTaskPriority(WorkTask task, TaskPriority priority) {
    setState(() {
      task.priority = priority;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!.patchTask(task.id, {
        'priority': _toApiPriority(priority),
      }).catchError((_) => <String, dynamic>{});
    }
  }

  void _updateTaskDueDate(WorkTask task, DateTime newDueDate) {
    setState(() {
      task.dueDate = newDueDate;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!.patchTask(task.id, {
        'due_date': _formatIsoDate(newDueDate),
      }).catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Update ETA failed: $e')));
        }
        return <String, dynamic>{};
      });
    }
  }

  void _updateTaskElapsedMinutes(WorkTask task, int newElapsedMinutes) {
    setState(() {
      task.elapsedMinutes = newElapsedMinutes;
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!
          .updateTaskTime(taskId: task.id, totalMinutes: newElapsedMinutes)
          .catchError((_) => newElapsedMinutes);
    }
  }

  void _toggleCollaborator(WorkTask task, TeamMember member) {
    final removing = task.collaborators.contains(member);
    setState(() {
      if (removing) {
        task.collaborators.remove(member);
      } else {
        task.collaborators.add(member);
      }
      task.assignee = task.collaborators.isNotEmpty
          ? task.collaborators.first.name
          : 'Unassigned';
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi && member.employeeId != null) {
      widget.apiClient!
          .toggleTaskAssignee(
            taskId: task.id,
            employeeId: member.employeeId!,
            remove: removing,
          )
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to update assignee: $e')));
        }
      });
    }
  }

  void _addComment(
    WorkTask task,
    List<dynamic> deltaJson,
    List<AttachedDocument> attachments, {
    String? parentCommentId,
  }) {
    final now = DateTime.now();
    final localComment = TaskComment(
      id: 'cmt-${now.microsecondsSinceEpoch}',
      parentCommentId: parentCommentId,
      authorName: _currentUser.name,
      authorInitials: _currentUser.initials,
      createdAt: now,
      deltaJson: deltaJson,
      attachments: attachments,
    );
    setState(() {
      task.comments.insert(0, localComment);
      task.updatedAt = now;
      task.version += 1;
    });

    if (_isLiveApi) {
      final plainText = commentPlainText(localComment);
      final textToSend = plainText.isEmpty ? '(attachment)' : plainText;
      final lowerText = textToSend.toLowerCase();
      final mentionedIds = kWorkspaceMembers
          .where((m) {
            if (m.employeeId == null) return false;
            final first = m.name.split(' ').first.toLowerCase();
            return lowerText.contains('@${m.name.toLowerCase()}') ||
                lowerText.contains('@$first');
          })
          .map((m) => m.employeeId!)
          .toList();
      widget.apiClient!
          .addComment(
        taskId: task.id,
        commentText: textToSend,
        contentDelta: deltaJson,
        parentCommentId: parentCommentId,
        mentionEmployeeIds: mentionedIds,
      )
          .then((created) async {
        final realCommentId = created['comment_id'] as String?;
        if (realCommentId != null) {
          for (final att in attachments) {
            if (att.bytes != null) {
              await widget.apiClient!.uploadCommentAttachment(
                taskId: task.id,
                commentId: realCommentId,
                fileName: att.fileName,
                bytes: att.bytes!,
              );
            }
          }
          await _loadTaskComments(task);
        }
      }).catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Save comment failed: $e')));
        }
      });
    }
  }

  void _updateComment(
    WorkTask task,
    String commentId,
    List<dynamic> deltaJson,
    List<AttachedDocument> attachments,
  ) {
    final now = DateTime.now();
    TaskComment? edited;
    setState(() {
      final idx = task.comments.indexWhere((c) => c.id == commentId);
      if (idx != -1) {
        task.comments[idx].deltaJson = deltaJson;
        task.comments[idx].attachments = attachments;
        task.comments[idx].updatedAt = now;
        edited = task.comments[idx];
        task.updatedAt = now;
        task.version += 1;
      }
    });

    if (_isLiveApi && edited != null) {
      final plainText = commentPlainText(edited!);
      widget.apiClient!
          .updateComment(
            taskId: task.id,
            commentId: commentId,
            commentText: plainText.isEmpty ? '(attachment)' : plainText,
            contentDelta: deltaJson,
          )
          .catchError((_) => <String, dynamic>{});
    }
  }

  void _deleteComment(WorkTask task, String commentId) {
    setState(() {
      task.comments.removeWhere(
          (c) => c.id == commentId || c.parentCommentId == commentId);
      task.updatedAt = DateTime.now();
      task.version += 1;
    });
    if (_isLiveApi) {
      widget.apiClient!
          .deleteComment(taskId: task.id, commentId: commentId)
          .catchError((_) {});
    }
  }

  Future<void> _loadTaskComments(WorkTask task) async {
    if (!_isLiveApi) return;
    try {
      final rawComments = await widget.apiClient!.fetchTaskComments(task.id);
      final parsed = rawComments.map((c) {
        final author = (c['author_name'] as String?) ?? 'User';
        final parts = author.trim().split(RegExp(r'\s+'));
        final initials = parts.length >= 2
            ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
            : author.substring(0, author.length >= 2 ? 2 : 1).toUpperCase();
        final rawDelta = c['content_delta'];
        final delta = rawDelta is List && rawDelta.isNotEmpty
            ? rawDelta
            : [
                {'insert': '${c['comment_text'] ?? ''}\n'}
              ];
        final rawAtts = (c['attachments'] as List?) ?? const [];
        final atts = rawAtts.map((a) {
          final m = a as Map<String, dynamic>;
          return AttachedDocument(
            id: m['attachment_id'] as String,
            fileName: (m['file_name'] as String?) ?? 'file',
            sizeBytes: (m['file_size_bytes'] as int?) ?? 0,
            mimeType: (m['mime_type'] as String?) ?? 'application/octet-stream',
            uploadedBy: author,
            uploadedAt:
                DateTime.tryParse((m['uploaded_at'] as String?) ?? '') ??
                    DateTime.now(),
          );
        }).toList();

        return TaskComment(
          id: c['comment_id'] as String,
          parentCommentId: c['parent_comment_id'] as String?,
          authorName: author,
          authorInitials: initials,
          createdAt: DateTime.tryParse((c['created_at'] as String?) ?? '') ??
              DateTime.now(),
          deltaJson: delta,
          attachments: atts,
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        task.comments
          ..clear()
          ..addAll(parsed);
      });
    } catch (_) {}
  }

  void _createTask({
    required String title,
    String? description,
    required String projectCode,
    required String assignee,
    List<TeamMember> assignees = const [],
    List<String> subtaskTitles = const [],
    required TaskPriority priority,
    required TaskStatus status,
    String? siteId,
    String? parentTaskId,
    DateTime? startDate,
    DateTime? dueDate,
  }) {
    final now = DateTime.now();
    final ProjectItem? proj = projectCode.trim().isEmpty
        ? null
        : _projects.where((p) => p.code == projectCode).firstOrNull;
    final site = siteId == null
        ? null
        : _sites.where((s) => s.id == siteId).firstOrNull;
    final List<TeamMember> resolvedAssignees;
    if (assignees.isNotEmpty) {
      resolvedAssignees = assignees;
    } else if (assignee.trim().isNotEmpty) {
      final matched = kWorkspaceMembers
          .where((m) => m.name == assignee)
          .firstOrNull;
      resolvedAssignees = matched != null ? [matched] : const <TeamMember>[];
    } else {
      resolvedAssignees = const <TeamMember>[];
    }
    final ownerName = resolvedAssignees.isNotEmpty
        ? resolvedAssignees.first.name
        : 'Unassigned';
    final effectiveDue = dueDate ?? now.add(const Duration(days: 3));
    final trimmedDesc = description?.trim();
    var maxTaskNum = 100;
    final taskCodeReg = RegExp(r'^TASK-(\d+)$');
    for (final t in _tasks) {
      final m = taskCodeReg.firstMatch(t.code.trim().toUpperCase());
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maxTaskNum) maxTaskNum = n;
      }
    }
    final defaultDesc = site != null && proj != null
        ? 'Site task for ${site.name} under ${proj.name}.'
        : (proj != null ? 'In-house task under ${proj.name}.' : '');
    final newTask = WorkTask(
      id: 'new-${now.microsecondsSinceEpoch}',
      code: 'TASK-${maxTaskNum + 1}',
      projectId: proj?.id ?? '',
      projectCode: proj?.code ?? '',
      projectName: proj?.name ?? 'Unassigned',
      siteId: site?.id,
      siteName: site?.name,
      parentTaskId: parentTaskId,
      title: title,
      description:
          (trimmedDesc != null && trimmedDesc.isNotEmpty) ? trimmedDesc : defaultDesc,
      assignee: ownerName,
      assignedBy: _currentUser.name,
      status: status,
      priority: priority,
      elapsedMinutes: 0,
      createdAt: now,
      updatedAt: now,
      startDate: startDate,
      dueDate: effectiveDue,
      version: 1,
      collaborators: resolvedAssignees,
    );
    final localSubtasks = [
      for (var i = 0; i < subtaskTitles.length; i++)
        WorkTask(
          id: 'new-sub-${now.microsecondsSinceEpoch}-$i',
          code: 'TASK-${maxTaskNum + 2 + i}',
          projectId: proj?.id ?? '',
          projectCode: proj?.code ?? '',
          projectName: proj?.name ?? 'Unassigned',
          siteId: site?.id,
          siteName: site?.name,
          parentTaskId: newTask.id,
          title: subtaskTitles[i],
          description: '',
          assignee: ownerName,
          assignedBy: _currentUser.name,
          status: TaskStatus.todo,
          priority: priority,
          elapsedMinutes: 0,
          createdAt: now,
          updatedAt: now,
          startDate: startDate,
          dueDate: effectiveDue,
          version: 1,
          collaborators: resolvedAssignees,
        ),
    ];
    setState(() => _tasks = [newTask, ...localSubtasks, ..._tasks]);
    if (_isLiveApi) {
      final assigneeIds = resolvedAssignees
          .map((m) => m.employeeId)
          .whereType<String>()
          .toList();
      widget.apiClient!
          .createTask({
            if (proj != null) 'project_id': proj.id,
            if (site != null) 'site_id': site.id,
            if (parentTaskId != null) 'parent_task_id': parentTaskId,
            'task_code': '',
            'title': title,
            'description': newTask.description,
            'priority': _toApiPriority(priority),
            'task_status': _toApiTaskStatus(status),
            if (startDate != null) 'start_date': _formatIsoDate(startDate),
            'due_date': _formatIsoDate(effectiveDue),
            if (assigneeIds.isNotEmpty) 'assignee_ids': assigneeIds,
          })
          .then((created) async {
            final createdId = created['task_id'] as String?;
            if (createdId != null && subtaskTitles.isNotEmpty) {
              for (final subTitle in subtaskTitles) {
                await widget.apiClient!.createTask({
                  if (proj != null) 'project_id': proj.id,
                  if (site != null) 'site_id': site.id,
                  'parent_task_id': createdId,
                  'task_code': '',
                  'title': subTitle,
                  'description': '',
                  'priority': _toApiPriority(priority),
                  'task_status': 'open',
                  if (startDate != null) 'start_date': _formatIsoDate(startDate),
                  'due_date': _formatIsoDate(effectiveDue),
                  if (assigneeIds.isNotEmpty) 'assignee_ids': assigneeIds,
                });
              }
            }
            await _loadFromServer();
          })
          .catchError((e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Create task failed: $e')));
        }
      });
    }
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
                currentUser: _currentUser,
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
                  description,
                  required projectCode,
                  required assignee,
                  assignees = const [],
                  subtaskTitles = const [],
                  required priority,
                  required status,
                  siteId,
                  parentTaskId,
                  startDate,
                  dueDate,
                }) {
                  _createTask(
                    title: title,
                    description: description,
                    projectCode: projectCode,
                    assignee: assignee,
                    assignees: assignees,
                    subtaskTitles: subtaskTitles,
                    priority: priority,
                    status: status,
                    siteId: siteId,
                    parentTaskId: parentTaskId,
                    startDate: startDate,
                    dueDate: dueDate,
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
                    city,
                    state,
                    postalCode,
                    country,
                    latitude,
                    longitude,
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
                      city: city,
                      state: state,
                      postalCode: postalCode,
                      country: country,
                      latitude: latitude,
                      longitude: longitude,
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
                onUpdateProject: ({
                  required name,
                  required description,
                  required status,
                  startDate,
                  endDate,
                }) async {
                  await _updateProject(
                    project,
                    name: name,
                    description: description,
                    status: status,
                    startDate: startDate,
                    endDate: endDate,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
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
                onUpdateSite: ({
                  required name,
                  address,
                  city,
                  state,
                  clientName,
                  contactInfo,
                  required status,
                  required scheduledAt,
                }) async {
                  await _updateSite(
                    site,
                    name: name,
                    address: address,
                    city: city,
                    state: state,
                    clientName: clientName,
                    contactInfo: contactInfo,
                    status: status,
                    scheduledAt: scheduledAt,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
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
      VoidCallback? refreshModal;
      if (_isLiveApi) {
        _loadTaskComments(task).then((_) => refreshModal?.call());
      }
      showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.42),
        builder: (ctx) {
          final size = MediaQuery.sizeOf(ctx);
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              refreshModal = () {
                if (ctx.mounted) setModalState(() {});
              };
              return Dialog(
                backgroundColor: AppColors.surface,
                surfaceTintColor: Colors.transparent,
                insetPadding:
                    const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                  side: BorderSide(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: 1080,
                  height: size.height * 0.88,
                  child: TaskDetailPanel(
                    task: task,
                    isModal: true,
                    backLabel: _section.label,
                    currentUserName: _currentUser.name,
                    currentUserInitials: _currentUser.initials,
                    onBack: () => Navigator.of(ctx).pop(),
                    onOpenProject: () {
                      Navigator.of(ctx).pop();
                      final proj =
                          _projects.firstWhere((p) => p.id == task.projectId);
                      _openProjectPage(proj, isDesktop: true);
                    },
                    onOpenSite: task.siteId == null
                        ? null
                        : () {
                            Navigator.of(ctx).pop();
                            final site =
                                _sites.firstWhere((s) => s.id == task.siteId);
                            _openSitePage(site, isDesktop: true);
                          },
                    onStatusChanged: (s) {
                      _updateTaskStatus(task, s);
                      setModalState(() {});
                    },
                    onPriorityChanged: (p) {
                      _updateTaskPriority(task, p);
                      setModalState(() {});
                    },
                    onToggleCollaborator: (m) {
                      _toggleCollaborator(task, m);
                      setModalState(() {});
                    },
                    onAddComment: (ops, files, {parentCommentId}) {
                      _addComment(task, ops, files,
                          parentCommentId: parentCommentId);
                      setModalState(() {});
                    },
                    onUpdateComment: (id, ops, files) {
                      _updateComment(task, id, ops, files);
                      setModalState(() {});
                    },
                    onDeleteComment: (id) {
                      _deleteComment(task, id);
                      setModalState(() {});
                    },
                    onDueDateChanged: (d) {
                      _updateTaskDueDate(task, d);
                      setModalState(() {});
                    },
                    onElapsedMinutesChanged: (mins) {
                      _updateTaskElapsedMinutes(task, mins);
                      setModalState(() {});
                    },
                    onDescriptionChanged: (desc) {
                      _updateTaskDescription(task, desc);
                      setModalState(() {});
                    },
                    projects: _projects,
                    onProjectChanged: (proj) {
                      _updateTaskProject(task, proj);
                      setModalState(() {});
                    },
                    onOpenAttachment: _openAttachment,
                    subtasks: _tasks
                        .where((sub) => sub.parentTaskId == task.id)
                        .toList(),
                    onOpenSubtask: (sub) {
                      Navigator.of(ctx).pop();
                      _openTaskPage(sub, isDesktop: true);
                    },
                    onCreateSubtask: _currentRole.canManageProjectsAndSites
                        ? (title) {
                            _createTask(
                              title: title,
                              projectCode: task.projectCode,
                              assignee: _currentUser.name,
                              assignees: [_currentUser],
                              priority: TaskPriority.medium,
                              status: TaskStatus.todo,
                              siteId: task.siteId,
                              parentTaskId: task.id,
                              dueDate: task.dueDate,
                            );
                            setModalState(() {});
                          }
                        : null,
                  ),
                ),
              );
            },
          );
        },
      );
      return;
    }

    if (_isLiveApi) {
      _loadTaskComments(task);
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
                currentUserName: _currentUser.name,
                currentUserInitials: _currentUser.initials,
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
                onAddComment: (ops, files, {parentCommentId}) {
                  _addComment(task, ops, files,
                      parentCommentId: parentCommentId);
                  setPageState(() {});
                },
                onUpdateComment: (id, ops, files) {
                  _updateComment(task, id, ops, files);
                  setPageState(() {});
                },
                onDeleteComment: (id) {
                  _deleteComment(task, id);
                  setPageState(() {});
                },
                onDueDateChanged: (d) {
                  _updateTaskDueDate(task, d);
                  setPageState(() {});
                },
                onElapsedMinutesChanged: (mins) {
                  _updateTaskElapsedMinutes(task, mins);
                  setPageState(() {});
                },
                onDescriptionChanged: (desc) {
                  _updateTaskDescription(task, desc);
                  setPageState(() {});
                },
                projects: _projects,
                onProjectChanged: (proj) {
                  _updateTaskProject(task, proj);
                  setPageState(() {});
                },
                onOpenAttachment: _openAttachment,
                subtasks: _tasks
                    .where((sub) => sub.parentTaskId == task.id)
                    .toList(),
                onOpenSubtask: (sub) => _openTaskPage(sub, isDesktop: false),
                onCreateSubtask: _currentRole.canManageProjectsAndSites
                    ? (title) {
                        _createTask(
                          title: title,
                          projectCode: task.projectCode,
                          assignee: _currentUser.name,
                          assignees: [_currentUser],
                          priority: TaskPriority.medium,
                          status: TaskStatus.todo,
                          siteId: task.siteId,
                          parentTaskId: task.id,
                          dueDate: task.dueDate,
                        );
                        setPageState(() {});
                      }
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 980;
    final mainPage = _buildMainSection(isDesktop: isDesktop);

        if (isDesktop) {
          void selectSection(NavSection s) {
            setState(() {
              _section = s;
              _openedProject = null;
              _openedSite = null;
              _openedTask = null;
              if (!_isNavPinned) _isNavOpen = false;
            });
          }

          return Scaffold(
            backgroundColor: AppColors.pageBg,
            body: Stack(
              children: [
                Row(
                  children: [
                    if (_isNavPinned) ...[
                      _JiraSidebar(
                        selected: _section,
                        isPinned: true,
                        onTogglePin: () => setState(() {
                          _isNavPinned = false;
                          _isNavOpen = false;
                        }),
                        onSelect: selectSection,
                      ),
                      const VerticalDivider(width: 1),
                    ],
                    Expanded(
                      child: Column(
                        children: [
                          _CleanTopBar(
                            section: _section,
                            showBurger: !_isNavPinned,
                            isNavOpen: _isNavOpen,
                            onToggleNav: () =>
                                setState(() => _isNavOpen = !_isNavOpen),
                            lastPolledAt: _lastPolledAt,
                            onRefresh: _refreshPoll,
                            currentUser: _currentUser,
                            currentRole: _currentRole,
                            onSwitchRole: _switchRole,
                            userEmail: widget.session?.email,
                            onViewProfile: _showProfileDialog,
                            onChangePassword:
                                _isLiveApi ? _showChangePasswordDialog : null,
                            onSignOut: widget.onSignOut,
                            notifications: _notifications,
                            unreadNotifications: _unreadNotifications,
                            onMarkAllNotificationsRead: () async {
                              if (_isLiveApi) {
                                await widget.apiClient!
                                    .markAllNotificationsRead();
                              }
                              if (mounted) {
                                setState(() {
                                  _unreadNotifications = 0;
                                  for (final n in _notifications) {
                                    n['is_read'] = true;
                                  }
                                });
                              }
                            },
                            onTapNotification: (n) async {
                              final nid = n['notification_id'] as String?;
                              if (_isLiveApi && nid != null) {
                                unawaited(widget.apiClient!
                                    .markNotificationRead(nid));
                              }
                              final refId = n['reference_id'] as String?;
                              if (refId != null) {
                                final match = _tasks
                                    .where((t) => t.id == refId)
                                    .firstOrNull;
                                if (match != null) {
                                  _openTaskPage(match, isDesktop: true);
                                }
                              }
                            },
                            onGlobalCreate: (kind) {
                              if (kind == 'site') {
                                showCreateSiteDialog(
                                  context: context,
                                  projects: _visibleProjects,
                                  onCreateSite: _createSite,
                                );
                              } else if (kind == 'project') {
                                setState(() {
                                  _section = NavSection.projects;
                                  _openedProject = null;
                                  _openedSite = null;
                                  _openedTask = null;
                                });
                              } else if (kind == 'task') {
                                _showQuickCreateTaskDialog();
                              }
                            },
                            searchBar: GlobalSearchBar(
                              projects: _visibleProjects,
                              sites: _visibleSites,
                              tasks: _visibleTasks,
                              onOpenProject: (p) =>
                                  _openProjectPage(p, isDesktop: true),
                              onOpenSite: (s) =>
                                  _openSitePage(s, isDesktop: true),
                              onOpenTask: (t) =>
                                  _openTaskPage(t, isDesktop: true),
                              onSelectPerson: (m) => _openTasksFiltered(
                                assignee: m.name,
                                openOnly: false,
                                overdueOnly: false,
                              ),
                            ),
                          ),
                          const Divider(),
                          if (_loadingServer)
                            const LinearProgressIndicator(minHeight: 2),
                          Expanded(child: _buildDesktopBody(mainPage)),
                        ],
                      ),
                    ),
                  ],
                ),
                // Overlay navbar when unpinned and opened via burger icon
                if (!_isNavPinned && _isNavOpen) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => setState(() => _isNavOpen = false),
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    child: Material(
                      elevation: 8,
                      color: AppColors.sidebarBg,
                      child: Row(
                        children: [
                          _JiraSidebar(
                            selected: _section,
                            isPinned: false,
                            onTogglePin: () => setState(() {
                              _isNavPinned = true;
                              _isNavOpen = false;
                            }),
                            onClose: () => setState(() => _isNavOpen = false),
                            onSelect: selectSection,
                          ),
                          const VerticalDivider(width: 1),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        // Clean Mobile Layout (NO left navbar / drawer — bottom tab bar instead)
        return Scaffold(
          backgroundColor: AppColors.pageBg,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            elevation: 0,
            scrolledUnderElevation: 0,
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(_loadingServer ? 3 : 1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 1),
                  if (_loadingServer)
                    const LinearProgressIndicator(minHeight: 2),
                ],
              ),
            ),
            titleSpacing: 14,
            title: Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Icon(Icons.layers_rounded,
                      color: Colors.white, size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _section == NavSection.home ? 'WorkOps' : _section.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Search',
                onPressed: _showMobileSearchDialog,
                icon: const Icon(Icons.search_rounded, size: 20),
              ),
              if (_currentRole.canManageProjectsAndSites)
                PopupMenuButton<String>(
                  tooltip: 'Create',
                  icon: Icon(Icons.add_circle_outline_rounded,
                      size: 21, color: AppColors.primary),
                  onSelected: (kind) {
                    if (kind == 'site') {
                      showCreateSiteDialog(
                        context: context,
                        projects: _visibleProjects,
                        onCreateSite: _createSite,
                      );
                    } else if (kind == 'project') {
                      setState(() => _section = NavSection.projects);
                    } else if (kind == 'task') {
                      _showQuickCreateTaskDialog();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'task', child: Text('New Task')),
                    PopupMenuItem(value: 'site', child: Text('New Site')),
                    PopupMenuItem(value: 'project', child: Text('New Project')),
                  ],
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _refreshPoll,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Center(
                  child: _UserLoginMenu(
                    currentUser: _currentUser,
                    currentRole: _currentRole,
                    userEmail: widget.session?.email,
                    onSwitchRole: _switchRole,
                    onViewProfile: _showProfileDialog,
                    onChangePassword:
                        _isLiveApi ? _showChangePasswordDialog : null,
                    onSignOut: widget.onSignOut,
                    compact: true,
                  ),
                ),
              ),
            ],
          ),
          body: mainPage,
          bottomNavigationBar: _MobileBottomTabBar(
            selected: _section,
            onSelect: (s) => setState(() {
              _section = s;
              _openedProject = null;
              _openedSite = null;
              _openedTask = null;
            }),
          ),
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
        onAddComment: (ops, files, {parentCommentId}) =>
            _addComment(t, ops, files, parentCommentId: parentCommentId),
        onUpdateComment: (id, ops, files) => _updateComment(t, id, ops, files),
        onDeleteComment: (id) => _deleteComment(t, id),
        onDueDateChanged: (d) => _updateTaskDueDate(t, d),
        onElapsedMinutesChanged: (mins) => _updateTaskElapsedMinutes(t, mins),
        onDescriptionChanged: (desc) => _updateTaskDescription(t, desc),
        projects: _projects,
        onProjectChanged: (proj) => _updateTaskProject(t, proj),
        onOpenAttachment: _openAttachment,
        subtasks: _tasks.where((sub) => sub.parentTaskId == t.id).toList(),
        onOpenSubtask: (sub) => _openTaskPage(sub, isDesktop: true),
        currentUserName: _currentUser.name,
        currentUserInitials: _currentUser.initials,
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
        onUpdateSite: ({
          required name,
          address,
          city,
          state,
          clientName,
          contactInfo,
          required status,
          required scheduledAt,
        }) async {
          await _updateSite(
            site,
            name: name,
            address: address,
            city: city,
            state: state,
            clientName: clientName,
            contactInfo: contactInfo,
            status: status,
            scheduledAt: scheduledAt,
          );
          if (mounted) setState(() => _openedSite = null);
        },
      );
    }

    if (_openedProject != null) {
      final proj = _openedProject!;
      return ProjectDetailPage(
        project: proj,
        currentUser: _currentUser,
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
        onUpdateProject: ({
          required name,
          required description,
          required status,
          startDate,
          endDate,
        }) async {
          await _updateProject(
            proj,
            name: name,
            description: description,
            status: status,
            startDate: startDate,
            endDate: endDate,
          );
          if (mounted) setState(() => _openedProject = null);
        },
      );
    }

    return mainPage;
  }

  Widget _buildMainSection({required bool isDesktop}) {
    final pad = EdgeInsets.all(isDesktop ? 24 : 16);

    switch (_section) {
      case NavSection.home:
        return HomePanel(
          currentUser: _currentUser,
          currentRole: _currentRole,
          projects: _visibleProjects,
          sites: _visibleSites,
          tasks: _visibleTasks,
          isDesktop: isDesktop,
          onOpenTask: (t) => _openTaskPage(t, isDesktop: isDesktop),
          onOpenSite: (s) => _openSitePage(s, isDesktop: isDesktop),
          onOpenTasksFiltered: _openTasksFiltered,
          onAddVisit: _addSiteVisit,
        );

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
        return TasksTablePanel(
          padding: pad,
          currentUser: _currentUser,
          canCreateTask: _currentRole.canManageProjectsAndSites,
          tasks: _visibleTasks,
          projects: _visibleProjects,
          sites: _visibleSites,
          selectedTaskId: _openedTask?.id,
          statusFilter: _statusFilter,
          onStatusFilterChanged: (s) => setState(() => _statusFilter = s),
          projectFilter: _projectFilter,
          onProjectFilterChanged: (p) => setState(() => _projectFilter = p),
          overdueOnly: _overdueOnly,
          onOverdueOnlyChanged: (v) => setState(() => _overdueOnly = v),
          openOnly: _openOnly,
          onOpenOnlyChanged: (v) => setState(() => _openOnly = v),
          assigneeFilter: _assigneeFilter,
          onAssigneeFilterChanged: (a) => setState(() => _assigneeFilter = a),
          onSelectTask: (t) => _openTaskPage(t, isDesktop: isDesktop),
          onSelectProject: (p) => _openProjectPage(p, isDesktop: isDesktop),
          onUpdateTaskStatus: _updateTaskStatus,
          onUpdateTaskPriority: _updateTaskPriority,
          onUpdateTaskDueDate: _updateTaskDueDate,
          onUpdateTaskElapsedMinutes: _updateTaskElapsedMinutes,
          onToggleTaskAssignee: _toggleCollaborator,
          onUpdateTaskTitle: _updateTaskTitle,
          onCreateTask: _createTask,
        );

      case NavSection.calendar:
        return CalendarPanel(
          projects: _visibleProjects,
          sites: _visibleSites,
          tasks: _visibleTasks,
          isDesktop: isDesktop,
          onOpenProject: (p) => _openProjectPage(p, isDesktop: isDesktop),
          onOpenSite: (s) => _openSitePage(s, isDesktop: isDesktop),
          onOpenTask: (t) => _openTaskPage(t, isDesktop: isDesktop),
        );

      case NavSection.reports:
        return ReportsPanel(
          projects: _visibleProjects,
          sites: _visibleSites,
          tasks: _visibleTasks,
          isDesktop: isDesktop,
          onOpenSite: (s) => _openSitePage(s, isDesktop: isDesktop),
          onOpenProject: (p) => _openProjectPage(p, isDesktop: isDesktop),
          onOpenTasksFiltered: _openTasksFiltered,
        );

      case NavSection.team:
        return AdminTeamPanel(
          apiClient: widget.apiClient,
          currentRole: _currentRole,
          isDesktop: isDesktop,
          onEmployeesChanged: () => _loadFromServer(),
        );
    }
  }
}

/// Mobile-only bottom tab bar (replaces the left sidebar on phones/narrow viewports).
class _MobileBottomTabBar extends StatelessWidget {
  const _MobileBottomTabBar({
    required this.selected,
    required this.onSelect,
  });

  final NavSection selected;
  final ValueChanged<NavSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            const visibleCount = 5;
            final total = NavSection.values.length;
            final itemWidth = constraints.maxWidth /
                (total < visibleCount ? total : visibleCount);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: NavSection.values.map((section) {
                  final isSelected = section == selected;
                  return InkWell(
                    onTap: () => onSelect(section),
                    child: Container(
                      width: itemWidth,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: isSelected
                                ? AppColors.primary
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSelected ? section.selectedIcon : section.icon,
                            size: 19,
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            section.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Collapsible navigation sidebar with Pin toggle.
class _JiraSidebar extends StatelessWidget {
  const _JiraSidebar({
    required this.selected,
    required this.isPinned,
    required this.onTogglePin,
    required this.onSelect,
    this.onClose,
    this.showPinButton = true,
  });

  final NavSection selected;
  final bool isPinned;
  final VoidCallback onTogglePin;
  final ValueChanged<NavSection> onSelect;
  final VoidCallback? onClose;
  final bool showPinButton;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 232,
      color: AppColors.sidebarBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 58,
            padding: const EdgeInsets.only(left: 16, right: 8),
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Icon(Icons.layers_rounded,
                      color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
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
                if (showPinButton)
                  IconButton(
                    tooltip: isPinned ? 'Unpin navbar' : 'Pin navbar',
                    onPressed: onTogglePin,
                    icon: Icon(
                      isPinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      size: 18,
                      color: isPinned
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                if (onClose != null && !isPinned)
                  IconButton(
                    tooltip: 'Close menu',
                    onPressed: onClose,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(),
          const SizedBox(height: 12),
          Padding(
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
                borderRadius: BorderRadius.circular(5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(5),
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
        ],
      ),
    );
  }
}

class _UserLoginMenu extends StatelessWidget {
  const _UserLoginMenu({
    required this.currentUser,
    required this.currentRole,
    required this.onSwitchRole,
    this.userEmail,
    this.onViewProfile,
    this.onChangePassword,
    this.onSignOut,
    this.compact = false,
  });

  final TeamMember currentUser;
  final OrgRole currentRole;
  final ValueChanged<OrgRole> onSwitchRole;
  final String? userEmail;
  final VoidCallback? onViewProfile;
  final VoidCallback? onChangePassword;
  final VoidCallback? onSignOut;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = appThemeMode.value == ThemeMode.dark;
    return PopupMenuButton<String>(
      tooltip: '${currentUser.name} · ${currentRole.label}',
      offset: const Offset(0, 6),
      onSelected: (value) {
        if (value == '__profile__') {
          onViewProfile?.call();
          return;
        }
        if (value == '__theme__') {
          toggleAppThemeMode();
          return;
        }
        if (value == '__change_password__') {
          onChangePassword?.call();
          return;
        }
        if (value == '__signout__') {
          onSignOut?.call();
          return;
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary,
                child: Text(
                  currentUser.initials,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentUser.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      userEmail != null && userEmail!.isNotEmpty
                          ? '${currentRole.label} · $userEmail'
                          : currentRole.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        if (onViewProfile != null)
          PopupMenuItem<String>(
            value: '__profile__',
            child: Row(
              children: [
                Icon(Icons.person_outline_rounded,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 8),
                const Text('View profile'),
              ],
            ),
          ),
        PopupMenuItem<String>(
          value: '__theme__',
          child: Row(
            children: [
              Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(isDark ? 'Light mode' : 'Dark mode'),
            ],
          ),
        ),
        if (onChangePassword != null)
          PopupMenuItem<String>(
            value: '__change_password__',
            child: Row(
              children: [
                Icon(Icons.lock_reset_rounded,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 8),
                const Text('Change password'),
              ],
            ),
          ),
        if (onSignOut != null) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: '__signout__',
            child: Row(
              children: [
                Icon(Icons.logout_rounded, size: 16, color: AppColors.alertRed),
                const SizedBox(width: 8),
                Text(
                  'Sign out',
                  style: TextStyle(
                    color: AppColors.alertRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: CircleAvatar(
          radius: compact ? 14 : 16,
          backgroundColor: AppColors.primary,
          child: Text(
            currentUser.initials,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _CleanTopBar extends StatelessWidget {
  const _CleanTopBar({
    required this.section,
    required this.showBurger,
    required this.isNavOpen,
    required this.onToggleNav,
    required this.lastPolledAt,
    required this.onRefresh,
    required this.currentUser,
    required this.currentRole,
    required this.onSwitchRole,
    required this.searchBar,
    this.userEmail,
    this.onViewProfile,
    this.onChangePassword,
    this.onSignOut,
    this.notifications = const [],
    this.unreadNotifications = 0,
    this.onMarkAllNotificationsRead,
    this.onTapNotification,
    this.onGlobalCreate,
  });

  final NavSection section;
  final bool showBurger;
  final bool isNavOpen;
  final VoidCallback onToggleNav;
  final DateTime lastPolledAt;
  final VoidCallback onRefresh;
  final TeamMember currentUser;
  final OrgRole currentRole;
  final ValueChanged<OrgRole> onSwitchRole;
  final Widget searchBar;
  final String? userEmail;
  final VoidCallback? onViewProfile;
  final VoidCallback? onChangePassword;
  final VoidCallback? onSignOut;
  final List<Map<String, dynamic>> notifications;
  final int unreadNotifications;
  final VoidCallback? onMarkAllNotificationsRead;
  final ValueChanged<Map<String, dynamic>>? onTapNotification;
  final ValueChanged<String>? onGlobalCreate;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      color: AppColors.surface,
      padding: EdgeInsets.only(left: showBurger ? 12 : 24, right: 20),
      child: Row(
        children: [
          if (showBurger) ...[
            IconButton(
              tooltip: isNavOpen ? 'Close navigation' : 'Open navigation',
              onPressed: onToggleNav,
              icon: Icon(Icons.menu_rounded,
                  size: 22, color: AppColors.textPrimary),
            ),
            const SizedBox(width: 4),
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Icon(Icons.layers_rounded,
                  color: Colors.white, size: 15),
            ),
            const SizedBox(width: 8),
            Text(
              'WorkOps',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                letterSpacing: -0.2,
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '/',
                style: TextStyle(color: AppColors.borderStrong, fontSize: 16),
              ),
            ),
          ],
          Text(
            section.label,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: searchBar),
                  if (currentRole.canManageProjectsAndSites) ...[
                    const SizedBox(width: 8),
                    PopupMenuButton<String>(
                      tooltip: 'Create new item',
                      onSelected: (v) => onGlobalCreate?.call(v),
                      itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'task',
                        child: Row(
                          children: [
                            Icon(Icons.check_box_outlined,
                                size: 16, color: AppColors.primary),
                            SizedBox(width: 8),
                            Text('New Task'),
                          ],
                        ),
                      ),
                      if (currentRole.canManageProjectsAndSites) ...[
                        PopupMenuItem(
                          value: 'site',
                          child: Row(
                            children: [
                              Icon(Icons.location_on_outlined,
                                  size: 16, color: AppColors.emerald),
                              SizedBox(width: 8),
                              Text('New Site'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'project',
                          child: Row(
                            children: [
                              Icon(Icons.folder_outlined,
                                  size: 16, color: AppColors.amber),
                              SizedBox(width: 8),
                              Text('New Project'),
                            ],
                          ),
                        ),
                      ],
                    ],
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded,
                              size: 17, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'Create',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Text(
            'Synced ${formatTimeHm(lastPolledAt)}',
            style: AppTypography.tabular(
              TextStyle(
                fontSize: 12.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Refresh',
            onPressed: onRefresh,
            icon: Icon(Icons.refresh_rounded,
                size: 19, color: AppColors.textSecondary),
          ),
          PopupMenuButton<String>(
            tooltip: 'Notifications',
            onSelected: (val) {
              if (val == '__read_all__') {
                onMarkAllNotificationsRead?.call();
                return;
              }
              final item = notifications
                  .where((n) => n['notification_id'] == val)
                  .firstOrNull;
              if (item != null) onTapNotification?.call(item);
            },
            itemBuilder: (_) {
              if (notifications.isEmpty) {
                return const [
                  PopupMenuItem<String>(
                    enabled: false,
                    child: Text('No notifications yet'),
                  ),
                ];
              }
              return [
                if (unreadNotifications > 0)
                  PopupMenuItem<String>(
                    value: '__read_all__',
                    child: Text(
                      'Mark all as read',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ...notifications.take(8).map((n) {
                  final unread = n['is_read'] != true;
                  return PopupMenuItem<String>(
                    value: n['notification_id'] as String,
                    child: SizedBox(
                      width: 280,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (n['title'] as String?) ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            (n['message'] as String?) ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ];
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(Icons.notifications_none_rounded,
                      size: 20, color: AppColors.textSecondary),
                  if (unreadNotifications > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.alertRed,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$unreadNotifications',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          _UserLoginMenu(
            currentUser: currentUser,
            currentRole: currentRole,
            userEmail: userEmail,
            onSwitchRole: onSwitchRole,
            onViewProfile: onViewProfile,
            onChangePassword: onChangePassword,
            onSignOut: onSignOut,
          ),
        ],
      ),
    );
  }
}
