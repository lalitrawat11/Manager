import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

enum OrgRole {
  admin('Admin'),
  manager('Manager'),
  employee('Employee');

  const OrgRole(this.label);
  final String label;

  bool get canManageProjectsAndSites =>
      this == OrgRole.admin || this == OrgRole.manager;
}

enum ProjectStatus {
  planned('Planned'),
  active('Active'),
  onHold('On Hold'),
  completed('Completed'),
  cancelled('Cancelled');

  const ProjectStatus(this.label);
  final String label;
  Color get fgColor => switch (this) {
        ProjectStatus.planned => AppColors.textSecondary,
        ProjectStatus.active => AppColors.primary,
        ProjectStatus.onHold => AppColors.amber,
        ProjectStatus.completed => AppColors.emerald,
        ProjectStatus.cancelled => AppColors.alertRed,
      };
  Color get bgColor => switch (this) {
        ProjectStatus.planned => AppColors.surfaceSubtle,
        ProjectStatus.active => AppColors.primarySoft,
        ProjectStatus.onHold => AppColors.amberTint,
        ProjectStatus.completed => AppColors.emeraldTint,
        ProjectStatus.cancelled => AppColors.alertRedTint,
      };
}

enum SiteStatus {
  active('Active'),
  onHold('On Hold'),
  completed('Completed');

  const SiteStatus(this.label);
  final String label;
  Color get fgColor => switch (this) {
        SiteStatus.active => AppColors.emerald,
        SiteStatus.onHold => AppColors.amber,
        SiteStatus.completed => AppColors.primary,
      };
  Color get bgColor => switch (this) {
        SiteStatus.active => AppColors.emeraldTint,
        SiteStatus.onHold => AppColors.amberTint,
        SiteStatus.completed => AppColors.primarySoft,
      };
}

enum TaskStatus {
  todo('Todo'),
  inProgress('In Progress'),
  blocked('Blocked'),
  inReview('In Review'),
  done('Done');

  const TaskStatus(this.label);
  final String label;
  Color get fgColor => switch (this) {
        TaskStatus.todo => AppColors.textSecondary,
        TaskStatus.inProgress => AppColors.amber,
        TaskStatus.blocked => AppColors.alertRed,
        TaskStatus.inReview => AppColors.cyanBlue,
        TaskStatus.done => AppColors.emerald,
      };
  Color get bgColor => switch (this) {
        TaskStatus.todo => AppColors.surfaceSubtle,
        TaskStatus.inProgress => AppColors.amberTint,
        TaskStatus.blocked => AppColors.alertRedTint,
        TaskStatus.inReview => AppColors.cyanBlueTint,
        TaskStatus.done => AppColors.emeraldTint,
      };
}

/// Default 3 Kanban stages shown in Create Task, Task View, and List View dropdowns.
const List<TaskStatus> kBoardActiveTaskStatuses = [
  TaskStatus.todo,
  TaskStatus.inProgress,
  TaskStatus.done,
];

enum TaskPriority {
  low('Low'),
  medium('Medium'),
  high('High'),
  urgent('Urgent');

  const TaskPriority(this.label);
  final String label;
  Color get color => switch (this) {
        TaskPriority.low => AppColors.textSecondary,
        TaskPriority.medium => AppColors.primary,
        TaskPriority.high => AppColors.punchOrange,
        TaskPriority.urgent => AppColors.alertRed,
      };
}

enum AttendanceStatus {
  present('Present'),
  late('Late'),
  halfDay('Half Day'),
  incomplete('Open Session'),
  absent('Absent');

  const AttendanceStatus(this.label);
  final String label;
  Color get fgColor => switch (this) {
        AttendanceStatus.present => AppColors.emerald,
        AttendanceStatus.late => AppColors.amber,
        AttendanceStatus.halfDay => AppColors.punchOrange,
        AttendanceStatus.incomplete => AppColors.cyanBlue,
        AttendanceStatus.absent => AppColors.alertRed,
      };
  Color get bgColor => switch (this) {
        AttendanceStatus.present => AppColors.emeraldTint,
        AttendanceStatus.late => AppColors.amberTint,
        AttendanceStatus.halfDay => AppColors.punchOrangeTint,
        AttendanceStatus.incomplete => AppColors.cyanBlueTint,
        AttendanceStatus.absent => AppColors.alertRedTint,
      };
}

enum UploadState {
  requestingUrl('Requesting presigned URL...'),
  uploading('Uploading to S3/MinIO...'),
  ready('Verified');

  const UploadState(this.label);
  final String label;
}

class TeamMember {
  const TeamMember({
    this.employeeId,
    required this.name,
    required this.initials,
    required this.role,
    required this.orgRole,
  });

  final String? employeeId;
  final String name;
  final String initials;
  final String role;
  final OrgRole orgRole;

  @override
  bool operator ==(Object other) =>
      other is TeamMember &&
      ((employeeId != null && other.employeeId != null)
          ? employeeId == other.employeeId
          : other.name == name);

  @override
  int get hashCode => (employeeId ?? name).hashCode;
}

const List<TeamMember> kDefaultMockMembers = [
  TeamMember(
      name: 'Lalit Rawat',
      initials: 'LR',
      role: 'Senior Admin',
      orgRole: OrgRole.admin),
  TeamMember(
      name: 'Priya Verma',
      initials: 'PV',
      role: 'Project Manager',
      orgRole: OrgRole.manager),
  TeamMember(
      name: 'Aarav Sharma',
      initials: 'AS',
      role: 'Backend Engineer',
      orgRole: OrgRole.employee),
  TeamMember(
      name: 'Rohan Mehta',
      initials: 'RM',
      role: 'Field Engineer',
      orgRole: OrgRole.employee),
  TeamMember(
      name: 'Neha Gupta',
      initials: 'NG',
      role: 'QA & Release',
      orgRole: OrgRole.employee),
  TeamMember(
      name: 'Vikram Singh',
      initials: 'VS',
      role: 'Site Engineer',
      orgRole: OrgRole.employee),
  TeamMember(
      name: 'Ananya Iyer',
      initials: 'AI',
      role: 'Systems Engineer',
      orgRole: OrgRole.employee),
];

/// Active workspace members list — populated from `/api/v1/employees` when
/// connected to the Go backend, or from [kDefaultMockMembers] in offline demo.
List<TeamMember> kWorkspaceMembers = List<TeamMember>.from(kDefaultMockMembers);

class ProjectItem {
  ProjectItem({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.status,
    required this.owner,
    required this.createdAt,
    this.startDate,
    this.dueDate,
    List<TeamMember>? members,
  }) : members = members ?? [];

  final String id;
  final String code;
  final String name;
  final String description;
  ProjectStatus status;
  final TeamMember owner;
  final DateTime createdAt;
  final DateTime? startDate;
  final DateTime? dueDate;
  final List<TeamMember> members;
}

class SiteVisit {
  SiteVisit({
    required this.id,
    required this.visitedAt,
    required this.purpose,
    this.notes,
    required this.visitors,
    required this.loggedBy,
  });

  final String id;
  final DateTime visitedAt;
  final String purpose;
  final String? notes;
  final List<TeamMember> visitors;
  final String loggedBy;
}

/// Project Site: Only `name` and `scheduledAt` (date-time) are mandatory;
/// all other operational details are optional.
class ProjectSite {
  ProjectSite({
    required this.id,
    required this.projectId,
    required this.projectCode,
    required this.projectName,
    required this.name,
    required this.scheduledAt,
    this.code,
    this.address,
    this.city,
    this.state,
    this.postalCode,
    this.country,
    this.latitude,
    this.longitude,
    this.clientName,
    this.contactInfo,
    this.inCharge,
    this.status = SiteStatus.active,
    this.startDate,
    this.endDate,
    List<TeamMember>? assignedPeople,
    List<SiteVisit>? visits,
  })  : assignedPeople = assignedPeople ?? [],
        visits = visits ?? [];

  final String id;
  final String projectId;
  final String projectCode;
  final String projectName;
  final String name; // mandatory
  final DateTime scheduledAt; // mandatory date-time
  final String? code;
  final String? address;
  final String? city;
  final String? state;
  final String? postalCode;
  final String? country;
  final double? latitude;
  final double? longitude;
  final String? clientName;
  final String? contactInfo;
  TeamMember? inCharge;
  SiteStatus status;
  final DateTime? startDate;
  final DateTime? endDate;
  final List<TeamMember> assignedPeople;
  final List<SiteVisit> visits;
}

class TaskComment {
  TaskComment({
    required this.id,
    this.parentCommentId,
    required this.authorName,
    required this.authorInitials,
    required this.createdAt,
    this.updatedAt,
    required this.deltaJson,
    List<AttachedDocument>? attachments,
  }) : attachments = attachments ?? [];

  final String id;
  final String? parentCommentId;
  final String authorName;
  final String authorInitials;
  final DateTime createdAt;
  DateTime? updatedAt;
  List<dynamic> deltaJson;
  List<AttachedDocument> attachments;
}

class WorkTask {
  WorkTask({
    required this.id,
    required this.code,
    required this.projectId,
    required this.projectCode,
    required this.projectName,
    this.siteId,
    this.siteName,
    this.parentTaskId,
    this.customStage,
    required this.title,
    required this.description,
    required this.assignee,
    this.assignedBy,
    required this.status,
    required this.priority,
    required this.elapsedMinutes,
    required this.createdAt,
    required this.updatedAt,
    this.startDate,
    required this.dueDate,
    required this.version,
    List<TeamMember>? collaborators,
    List<TaskComment>? comments,
    List<AttachedDocument>? attachments,
  })  : collaborators = collaborators ?? [],
        comments = comments ?? [],
        attachments = attachments ?? [];

  final String id;
  final String code;
  final String projectId;
  final String projectCode;
  final String projectName;
  String? siteId; // null => In-house task
  String? siteName;
  final String? parentTaskId;
  String? customStage;
  String title;
  final String description;
  String assignee;
  final String? assignedBy;
  TaskStatus status;
  TaskPriority priority;
  int elapsedMinutes;
  final DateTime createdAt;
  DateTime updatedAt;
  final DateTime? startDate;
  DateTime dueDate;
  int version;
  final List<TeamMember> collaborators;
  final List<TaskComment> comments;
  final List<AttachedDocument> attachments;

  bool get isSiteTask => siteId != null;

  bool get isOverdue {
    if (status == TaskStatus.done) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return dueDate.isBefore(today);
  }

  bool get isDueToday {
    final now = DateTime.now();
    return dueDate.year == now.year &&
        dueDate.month == now.month &&
        dueDate.day == now.day;
  }

  bool get isOpen => status != TaskStatus.done;

  int get totalAttachmentCount =>
      comments.fold<int>(0, (sum, c) => sum + c.attachments.length);
}

String commentPlainText(TaskComment comment) {
  final buf = StringBuffer();
  for (final op in comment.deltaJson) {
    if (op is Map && op['insert'] is String) {
      buf.write(op['insert'] as String);
    }
  }
  return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

class AttachedDocument {
  AttachedDocument({
    required this.id,
    required this.fileName,
    required this.sizeBytes,
    required this.mimeType,
    required this.uploadedBy,
    required this.uploadedAt,
    this.uploadState = UploadState.ready,
    this.progress = 1.0,
    this.bytes,
  });

  final String id;
  final String fileName;
  final int sizeBytes;
  final String mimeType;
  final String uploadedBy;
  final DateTime uploadedAt;
  UploadState uploadState;
  double progress;
  final Uint8List? bytes;
}

// Preserved for when the Attendance module is confirmed and re-enabled.
class AttendanceLog {
  AttendanceLog({
    required this.id,
    required this.employeeName,
    required this.attendanceDate,
    required this.punchInAt,
    this.punchOutAt,
    required this.status,
    required this.source,
    required this.ipAddress,
    this.note,
  });

  final String id;
  final String employeeName;
  final DateTime attendanceDate;
  final DateTime punchInAt;
  DateTime? punchOutAt;
  AttendanceStatus status;
  final String source;
  final String ipAddress;
  final String? note;

  Duration get workedDuration {
    final end = punchOutAt ?? DateTime.now();
    final diff = end.difference(punchInAt);
    return diff.isNegative ? Duration.zero : diff;
  }
}

String formatDurationHm(int totalMinutes) {
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  return '${h.toString().padLeft(2, '0')}h ${m.toString().padLeft(2, '0')}m';
}

String formatDurationHms(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String formatShortDate(DateTime dt) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]}';
}

String formatDateWithYear(DateTime dt) {
  return '${formatShortDate(dt)} ${dt.year}';
}

String formatTimeHm(DateTime? dt) {
  if (dt == null) return '--:--';
  return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

String formatCommentTimestamp(DateTime dt) {
  return '${formatShortDate(dt)}, ${formatTimeHm(dt)}';
}

String formatFullDateTime(DateTime dt) {
  return '${formatShortDate(dt)} ${dt.year}, ${formatTimeHm(dt)}';
}

/// Converts a Quill Delta JSON list into a readable Markdown preview
/// matching our non-HTML storage contract (docs/architecture.md §3.4).
String deltaJsonToMarkdown(List<dynamic> ops) {
  final buffer = StringBuffer();
  final lineBuffer = StringBuffer();

  for (final raw in ops) {
    if (raw is! Map) continue;
    final insert = raw['insert'];
    if (insert is! String) continue;
    final attrs = (raw['attributes'] as Map?) ?? const {};

    final parts = insert.split('\n');
    for (var i = 0; i < parts.length; i++) {
      var segment = parts[i];
      if (segment.isNotEmpty) {
        if (attrs['code'] == true) {
          segment = '`$segment`';
        }
        if (attrs['bold'] == true) {
          segment = '**$segment**';
        }
        if (attrs['italic'] == true) {
          segment = '*$segment*';
        }
        if (attrs['strike'] == true) {
          segment = '~~$segment~~';
        }
        if (attrs['link'] is String) {
          segment = '[$segment](${attrs['link']})';
        }
        lineBuffer.write(segment);
      }

      if (i < parts.length - 1) {
        final line = lineBuffer.toString();
        lineBuffer.clear();
        if (attrs['header'] is int) {
          final level = (attrs['header'] as int).clamp(1, 6);
          buffer.writeln('${'#' * level} $line');
        } else if (attrs['list'] == 'bullet') {
          buffer.writeln('- $line');
        } else if (attrs['list'] == 'ordered') {
          buffer.writeln('1. $line');
        } else if (attrs['list'] == 'checked') {
          buffer.writeln('- [x] $line');
        } else if (attrs['list'] == 'unchecked') {
          buffer.writeln('- [ ] $line');
        } else if (attrs['blockquote'] == true) {
          buffer.writeln('> $line');
        } else if (attrs['code-block'] == true) {
          buffer.writeln('    $line');
        } else {
          buffer.writeln(line);
        }
      }
    }
  }
  if (lineBuffer.isNotEmpty) {
    buffer.write(lineBuffer.toString());
  }
  return buffer.toString().trimRight();
}

class WorkspaceSeedBundle {
  const WorkspaceSeedBundle({
    required this.projects,
    required this.sites,
    required this.tasks,
  });

  final List<ProjectItem> projects;
  final List<ProjectSite> sites;
  final List<WorkTask> tasks;
}

/// Generates connected Projects -> Sites (with Visits) -> Tasks (Site + In-house).
class MockSeedData {
  static WorkspaceSeedBundle generateWorkspace() {
    final now = DateTime.now();
    final lalit = kWorkspaceMembers[0];
    final priya = kWorkspaceMembers[1];
    final aarav = kWorkspaceMembers[2];
    final rohan = kWorkspaceMembers[3];
    final neha = kWorkspaceMembers[4];
    final vikram = kWorkspaceMembers[5];
    final ananya = kWorkspaceMembers[6];

    final projects = <ProjectItem>[
      ProjectItem(
        id: 'proj-ops',
        code: 'OPS',
        name: 'North Grid Telemetry Rollout',
        description:
            'Field telemetry installation, gateway commissioning, and monitoring integration across northern client plants.',
        status: ProjectStatus.active,
        owner: priya,
        createdAt: now.subtract(const Duration(days: 42)),
        dueDate: now.add(const Duration(days: 35)),
        members: [lalit, priya, aarav, rohan, vikram],
      ),
      ProjectItem(
        id: 'proj-api',
        code: 'API',
        name: 'WorkOps Core Platform',
        description:
            'In-house Rust Axum backend, PostgreSQL schema, and Flutter multi-platform client engineering.',
        status: ProjectStatus.active,
        owner: lalit,
        createdAt: now.subtract(const Duration(days: 28)),
        dueDate: now.add(const Duration(days: 50)),
        members: [lalit, aarav, rohan, neha, ananya],
      ),
      ProjectItem(
        id: 'proj-inf',
        code: 'INF',
        name: 'Industrial Substation Upgrade',
        description:
            'Power monitoring sensors, redundant gateways, and safety inspection audits at customer substations.',
        status: ProjectStatus.active,
        owner: priya,
        createdAt: now.subtract(const Duration(days: 60)),
        dueDate: now.add(const Duration(days: 18)),
        members: [priya, vikram, neha],
      ),
      ProjectItem(
        id: 'proj-doc',
        code: 'DOC',
        name: 'Compliance & Audit Vault',
        description:
            'Centralized site commissioning reports, calibration certificates, and sign-off documentation.',
        status: ProjectStatus.onHold,
        owner: priya,
        createdAt: now.subtract(const Duration(days: 19)),
        dueDate: now.add(const Duration(days: 65)),
        members: [lalit, priya, ananya],
      ),
      ProjectItem(
        id: 'proj-rpt',
        code: 'RPT',
        name: 'Executive KPI Reporting',
        description:
            'Automated project completion time, SLA tracking, and monthly management dashboards.',
        status: ProjectStatus.completed,
        owner: lalit,
        createdAt: now.subtract(const Duration(days: 90)),
        dueDate: now.subtract(const Duration(days: 5)),
        members: [lalit, aarav, neha],
      ),
    ];

    final sites = <ProjectSite>[
      ProjectSite(
        id: 'site-1',
        projectId: 'proj-ops',
        projectCode: 'OPS',
        projectName: 'North Grid Telemetry Rollout',
        code: 'SITE-NOIDA-01',
        name: 'Noida Sector 62 Plant A',
        scheduledAt: now.subtract(const Duration(days: 14)),
        address: 'Plot B-14, Sector 62, Noida, UP',
        clientName: 'Apex Energy Systems',
        contactInfo: 'Rajesh Khanna · +91 98110-44210',
        inCharge: vikram,
        status: SiteStatus.active,
        startDate: now.subtract(const Duration(days: 14)),
        endDate: now.add(const Duration(days: 20)),
        assignedPeople: [priya, vikram, rohan],
        visits: [
          SiteVisit(
            id: 'visit-1',
            visitedAt: now.subtract(const Duration(days: 10, hours: 3)),
            purpose: 'Initial site survey & panel inspection',
            notes: 'Confirmed 4G signal strength and mounting rack location.',
            visitors: [priya, vikram],
            loggedBy: 'Priya Verma',
          ),
          SiteVisit(
            id: 'visit-2',
            visitedAt: now.subtract(const Duration(days: 2, hours: 5)),
            purpose: 'Gateway hardware installation & testing',
            notes: 'Installed primary controller; pending surge protector verification on next visit.',
            visitors: [vikram, rohan, lalit],
            loggedBy: 'Lalit Rawat',
          ),
          SiteVisit(
            id: 'visit-today-1',
            visitedAt: DateTime(now.year, now.month, now.day, 15, 30),
            purpose: 'Surge protector check & feeder-2 sign-off',
            notes: 'Scheduled afternoon check with plant supervisor.',
            visitors: [lalit, vikram, priya],
            loggedBy: 'Priya Verma',
          ),
        ],
      ),
      ProjectSite(
        id: 'site-2',
        projectId: 'proj-ops',
        projectCode: 'OPS',
        projectName: 'North Grid Telemetry Rollout',
        code: 'SITE-GGN-02',
        name: 'Gurugram Manesar Hub',
        scheduledAt: now.subtract(const Duration(days: 5)),
        address: 'IMT Manesar Sector 8, Gurugram, HR',
        clientName: 'Apex Energy Systems',
        contactInfo: 'Sandeep Malik · +91 98102-33109',
        inCharge: rohan,
        status: SiteStatus.active,
        startDate: now.subtract(const Duration(days: 5)),
        endDate: now.add(const Duration(days: 30)),
        assignedPeople: [lalit, rohan, aarav],
        visits: [
          SiteVisit(
            id: 'visit-3',
            visitedAt: now.subtract(const Duration(days: 1, hours: 4)),
            purpose: 'Pre-commissioning network & cabinet audit',
            notes: 'LAN uplink ready; client approved weekend cutover window.',
            visitors: [rohan, aarav],
            loggedBy: 'Rohan Mehta',
          ),
          SiteVisit(
            id: 'visit-today-2',
            visitedAt: DateTime(now.year, now.month, now.day, 17, 0),
            purpose: 'Live cutover dry-run & packet latency test',
            notes: 'Verify telemetry uplink before final handover.',
            visitors: [rohan, aarav],
            loggedBy: 'Priya Verma',
          ),
          SiteVisit(
            id: 'visit-upcoming-1',
            visitedAt: DateTime(now.year, now.month, now.day + 2, 11, 0),
            purpose: 'Client acceptance walkthrough',
            notes: 'Bring signed commissioning report.',
            visitors: [lalit, priya, rohan],
            loggedBy: 'Lalit Rawat',
          ),
        ],
      ),
      ProjectSite(
        id: 'site-3',
        projectId: 'proj-inf',
        projectCode: 'INF',
        projectName: 'Industrial Substation Upgrade',
        code: 'SITE-PUN-01',
        name: 'Pune Chakan Substation B',
        scheduledAt: now.subtract(const Duration(days: 25)),
        address: 'MIDC Chakan Phase II, Pune, MH',
        clientName: 'Deccan Grid Corp',
        contactInfo: 'Meera Joshi · +91 98220-77412',
        inCharge: vikram,
        status: SiteStatus.active,
        startDate: now.subtract(const Duration(days: 25)),
        endDate: now.add(const Duration(days: 12)),
        assignedPeople: [priya, vikram, neha],
        visits: [
          SiteVisit(
            id: 'visit-4',
            visitedAt: now.subtract(const Duration(days: 18)),
            purpose: 'Safety clearance & sensor wiring layout',
            notes: 'Permit approved by plant safety officer.',
            visitors: [vikram],
            loggedBy: 'Vikram Singh',
          ),
          SiteVisit(
            id: 'visit-5',
            visitedAt: now.subtract(const Duration(days: 11)),
            purpose: 'Live telemetry calibration check',
            notes: '2 of 3 feeders reporting cleanly; feeder-3 CT clamp needs replacement.',
            visitors: [vikram, neha],
            loggedBy: 'Neha Gupta',
          ),
        ],
      ),
      ProjectSite(
        id: 'site-4',
        projectId: 'proj-doc',
        projectCode: 'DOC',
        projectName: 'Compliance & Audit Vault',
        name: 'Faridabad Client Audit Site',
        scheduledAt: now.add(const Duration(days: 6)),
        address: 'Sector 24 Industrial Area, Faridabad',
        clientName: 'Metro Controls Ltd',
        status: SiteStatus.onHold,
        assignedPeople: [priya, ananya],
        visits: [
          SiteVisit(
            id: 'visit-upcoming-2',
            visitedAt: DateTime(now.year, now.month, now.day + 4, 10, 30),
            purpose: 'Pre-audit documentation & vault review',
            notes: 'Confirm retention checklist with compliance lead.',
            visitors: [priya, ananya, aarav],
            loggedBy: 'Priya Verma',
          ),
        ],
      ),
    ];

    const templates = [
      'Commission telemetry gateway & verify live heartbeat',
      'Inspect sensor wiring and attach calibration PDF',
      'Validate CSRF & session revocation behind reverse proxy',
      'Test rich-text comments & file upload on Web/Android',
      'Prepare project completion cycle-time summary report',
      'Optimize PostgreSQL index for task status events',
      'Replace faulty CT clamp on Feeder-3 panel',
      'Verify Unicode / Hindi notes inside ticket comments',
      'Configure automated pg_dump backup retention policy',
      'Review client sign-off checklist before site handover',
      'Add cursor pagination to tasks listing endpoint',
      'Audit RBAC role checks across project & site mutations',
    ];

    final statuses = TaskStatus.values;
    final priorities = TaskPriority.values;

    final tasks = List.generate(90, (index) {
      final proj = projects[index % projects.length];
      final projectSites = sites.where((s) => s.projectId == proj.id).toList();
      // Mix of site-assigned tasks and in-house (siteId == null) tasks
      final ProjectSite? assignedSite =
          projectSites.isNotEmpty && index % 3 != 0
              ? projectSites[index % projectSites.length]
              : null;

      final owner = proj.members[index % proj.members.length];
      final helper1 = kWorkspaceMembers[(index + 1) % kWorkspaceMembers.length];
      final helper2 = kWorkspaceMembers[(index + 3) % kWorkspaceMembers.length];
      final status = statuses[(index * 3 + 1) % statuses.length];
      final priority = priorities[(index * 5) % priorities.length];
      final dueOffset = (index % 15) - 4;
      final dueDate = DateTime(now.year, now.month, now.day + dueOffset);
      final createdAt =
          now.subtract(Duration(days: 2 + (index % 14), hours: index % 8));
      final updatedAt =
          now.subtract(Duration(minutes: 20 + (index * 17) % 600));

      final sampleAttachments = index < 6
          ? [
              AttachedDocument(
                id: 'att-${index + 1}',
                fileName: index.isEven
                    ? 'site_checklist_v2.pdf'
                    : 'commissioning_log.xlsx',
                sizeBytes: index.isEven ? 428910 : 192400,
                mimeType: index.isEven
                    ? 'application/pdf'
                    : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                uploadedBy: owner.name,
                uploadedAt: now.subtract(Duration(hours: (index + 1) * 3)),
              ),
            ]
          : <AttachedDocument>[];

      final seededComments = <TaskComment>[
        TaskComment(
          id: 'cmt-${index + 1}-a',
          authorName: helper1.name,
          authorInitials: helper1.initials,
          createdAt: now.subtract(Duration(hours: 5 + (index % 12))),
          attachments: sampleAttachments,
          deltaJson: [
            {'insert': 'Initial check completed for '},
            {
              'insert': '${proj.code}-${101 + index}',
              'attributes': {'bold': true},
            },
            {'insert': '. Confirm before moving to Done:\n'},
            {
              'insert': 'Verify status & assigned team members\n',
              'attributes': {'list': 'checked'}
            },
            {
              'insert': 'Attach final sign-off document\n',
              'attributes': {'list': 'unchecked'}
            },
          ],
        ),
        TaskComment(
          id: 'cmt-${index + 1}-b',
          authorName: owner.name,
          authorInitials: owner.initials,
          createdAt: now.subtract(Duration(minutes: 35 + (index % 50))),
          deltaJson: [
            {
              'insert': index < 9
                  ? '@${kWorkspaceMembers[index % 3].name} please review the latest site reading & approve before handover.\n'
                  : 'Update logged — tested across Web & Mobile (उदाहरण: साइट अपडेट).\n'
            },
          ],
        ),
      ];

      final peopleWorking = <TeamMember>[owner];
      if (!peopleWorking.contains(helper1)) peopleWorking.add(helper1);
      if (index.isEven && !peopleWorking.contains(helper2)) {
        peopleWorking.add(helper2);
      }

      return WorkTask(
        id: '0194b1a0-0000-7000-8000-${(index + 1).toString().padLeft(12, '0')}',
        code: '${proj.code}-${(101 + index).toString()}',
        projectId: proj.id,
        projectCode: proj.code,
        projectName: proj.name,
        siteId: assignedSite?.id,
        siteName: assignedSite?.name,
        title: '${templates[index % templates.length]} (#${index + 1})',
        description: assignedSite != null
            ? 'Site task for ${assignedSite.name} under ${proj.name}. Track field progress, visit findings, attachments, and review comments.'
            : 'In-house task under ${proj.name}. Track implementation, review comments, and completion time.',
        assignee: owner.name,
        assignedBy: proj.owner.name,
        status: status,
        priority: priority,
        elapsedMinutes: 45 + ((index * 37) % 640),
        createdAt: createdAt,
        updatedAt: updatedAt,
        startDate: createdAt,
        dueDate: dueDate,
        version: 1 + (index % 4),
        collaborators: peopleWorking,
        comments: seededComments,
      );
    });

    return WorkspaceSeedBundle(
      projects: projects,
      sites: sites,
      tasks: tasks,
    );
  }
}
