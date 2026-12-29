import 'package:material_ui/material_ui.dart';
import '../models/work_models.dart';
import '../theme/app_theme.dart';
import 'avatar_stack.dart';
import 'member_suggestion_input.dart';
import 'tasks_table_panel.dart';

/// Shared helper to open the "Create Site" dialog.
/// Enforces ONLY `Site Name` and `Date & Time` as mandatory; all other fields optional.
Future<void> showCreateSiteDialog({
  required BuildContext context,
  required List<ProjectItem> projects,
  String? lockedProjectId,
  required void Function({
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
  }) onCreateSite,
}) async {
  if (projects.isEmpty) return;
  final nameCtrl = TextEditingController();
  final codeCtrl = TextEditingController();
  final addressCtrl = TextEditingController();
  final cityCtrl = TextEditingController();
  final stateCtrl = TextEditingController();
  final postalCtrl = TextEditingController();
  final countryCtrl = TextEditingController();
  final latCtrl = TextEditingController();
  final lngCtrl = TextEditingController();
  final clientCtrl = TextEditingController();
  final contactCtrl = TextEditingController();

  var selectedProjectId = lockedProjectId ?? projects.first.id;
  var scheduledAt = DateTime.now();
  TeamMember? inCharge;
  final assigned = <TeamMember>{};

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        title: const Text('Add Project Site'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REQUIRED',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedProjectId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Project *'),
                  items: projects
                      .map((p) => DropdownMenuItem(
                            value: p.id,
                            child: Text('${p.code} · ${p.name}',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: lockedProjectId != null
                      ? null
                      : (v) {
                          if (v != null) {
                            setDialogState(() => selectedProjectId = v);
                          }
                        },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Site Name *',
                    hintText: 'e.g. Noida Sector 62 Plant A',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final pickedDate = await showDatePicker(
                            context: ctx,
                            initialDate: scheduledAt,
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2032),
                          );
                          if (pickedDate == null) return;
                          setDialogState(() {
                            scheduledAt = DateTime(
                              pickedDate.year,
                              pickedDate.month,
                              pickedDate.day,
                              scheduledAt.hour,
                              scheduledAt.minute,
                            );
                          });
                        },
                        icon: const Icon(Icons.calendar_today_outlined,
                            size: 16),
                        label: Text(formatDateWithYear(scheduledAt)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final pickedTime = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay.fromDateTime(scheduledAt),
                          );
                          if (pickedTime == null) return;
                          setDialogState(() {
                            scheduledAt = DateTime(
                              scheduledAt.year,
                              scheduledAt.month,
                              scheduledAt.day,
                              pickedTime.hour,
                              pickedTime.minute,
                            );
                          });
                        },
                        icon: const Icon(Icons.access_time_rounded, size: 16),
                        label: Text(formatTimeHm(scheduledAt)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'OPTIONAL DETAILS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: TextField(
                        controller: codeCtrl,
                        readOnly: true,
                        enabled: false,
                        decoration: InputDecoration(
                          labelText: 'Code',
                          hintText: 'SITE-101',
                          filled: true,
                          fillColor: AppColors.surfaceSubtle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: clientCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Client Name',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Address / Location',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cityCtrl,
                        decoration: const InputDecoration(labelText: 'City'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: stateCtrl,
                        decoration: const InputDecoration(labelText: 'State'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: postalCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Postal Code'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: countryCtrl,
                        decoration: const InputDecoration(labelText: 'Country'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: const InputDecoration(
                          labelText: 'Latitude',
                          hintText: 'e.g. 28.6139',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: const InputDecoration(
                          labelText: 'Longitude',
                          hintText: 'e.g. 77.2090',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: contactCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Site Contact',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<TeamMember?>(
                        initialValue: inCharge,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Site In-charge'),
                        items: [
                          const DropdownMenuItem<TeamMember?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...kWorkspaceMembers.map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(m.name,
                                    overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (v) => setDialogState(() => inCharge = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Assign People to Site (Anyone in org)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                MemberSuggestionInput(
                  members: kWorkspaceMembers,
                  selected: assigned,
                  hintText: 'Type a name to assign...',
                  onToggleMember: (m) {
                    setDialogState(() {
                      if (assigned.contains(m)) {
                        assigned.remove(m);
                      } else {
                        assigned.add(m);
                      }
                    });
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Create Site'),
          ),
        ],
      ),
    ),
  );

  if (ok == true) {
    String? opt(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    onCreateSite(
      projectId: selectedProjectId,
      name: nameCtrl.text.trim(),
      scheduledAt: scheduledAt,
      code: opt(codeCtrl),
      address: opt(addressCtrl),
      city: opt(cityCtrl),
      state: opt(stateCtrl),
      postalCode: opt(postalCtrl),
      country: opt(countryCtrl),
      latitude: double.tryParse(latCtrl.text.trim()),
      longitude: double.tryParse(lngCtrl.text.trim()),
      clientName: opt(clientCtrl),
      contactInfo: opt(contactCtrl),
      inCharge: inCharge,
      assignedPeople: assigned.toList(),
    );
  }

  nameCtrl.dispose();
  codeCtrl.dispose();
  addressCtrl.dispose();
  cityCtrl.dispose();
  stateCtrl.dispose();
  postalCtrl.dispose();
  countryCtrl.dispose();
  latCtrl.dispose();
  lngCtrl.dispose();
  clientCtrl.dispose();
  contactCtrl.dispose();
}

/// Sites List View showing all accessible Project Sites.
class SitesListView extends StatefulWidget {
  const SitesListView({
    super.key,
    required this.sites,
    required this.projects,
    required this.tasks,
    required this.currentRole,
    required this.onOpenSite,
    required this.onCreateSite,
  });

  final List<ProjectSite> sites;
  final List<ProjectItem> projects;
  final List<WorkTask> tasks;
  final OrgRole currentRole;
  final ValueChanged<ProjectSite> onOpenSite;
  final void Function({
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
  }) onCreateSite;

  @override
  State<SitesListView> createState() => _SitesListViewState();
}

class _SitesListViewState extends State<SitesListView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  String _projectFilter = 'ALL';
  bool _mobileSearchExpanded = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final filtered = widget.sites.where((s) {
      if (_projectFilter != 'ALL' && s.projectCode != _projectFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.projectName.toLowerCase().contains(q) ||
          (s.address?.toLowerCase().contains(q) ?? false) ||
          (s.clientName?.toLowerCase().contains(q) ?? false);
    }).toList();

    final canManage = widget.currentRole.canManageProjectsAndSites;
    final isMobile = MediaQuery.sizeOf(context).width < 980;
    final projectCodes = [
      'ALL',
      ...widget.projects.map((p) => p.code),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMobile) ...[
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SizeTransition(
                sizeFactor: anim,
                axis: Axis.horizontal,
                axisAlignment: 0.0,
                child: child,
              ),
            ),
            child: _mobileSearchExpanded
                ? SizedBox(
                    key: const ValueKey('sites-search-open'),
                    height: 36,
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.center,
                      style: const TextStyle(fontSize: 13),
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search site, address, client...',
                        hintStyle: TextStyle(
                            fontSize: 12.5, color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.search_rounded, size: 17),
                        prefixIconConstraints:
                            const BoxConstraints(minWidth: 34, minHeight: 34),
                        suffixIcon: IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {
                              _search = '';
                              _mobileSearchExpanded = false;
                            });
                          },
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 0),
                      ),
                    ),
                  )
                : Row(
                    key: const ValueKey('sites-toolbar-closed'),
                    children: [
                      Tooltip(
                        message: 'Search sites',
                        child: InkWell(
                          onTap: () =>
                              setState(() => _mobileSearchExpanded = true),
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Icon(Icons.search_rounded,
                                size: 18, color: AppColors.textPrimary),
                          ),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: 96,
                        height: 36,
                        child: DropdownButtonFormField<String>(
                          initialValue: projectCodes.contains(_projectFilter)
                              ? _projectFilter
                              : 'ALL',
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                          ),
                          items: projectCodes
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(
                                      c == 'ALL' ? 'All' : c,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _projectFilter = v);
                          },
                        ),
                      ),
                      if (canManage) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'New Site',
                          child: InkWell(
                            onTap: () => showCreateSiteDialog(
                              context: context,
                              projects: widget.projects,
                              onCreateSite: widget.onCreateSite,
                            ),
                            borderRadius: BorderRadius.circular(5),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Icon(
                                Icons.add_location_alt_outlined,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Builder(
              builder: (_) {
                final selectedProject = _projectFilter == 'ALL'
                    ? null
                    : widget.projects
                        .where((p) => p.code == _projectFilter)
                        .firstOrNull;
                final tagLabel = selectedProject != null
                    ? 'Site: ${selectedProject.code} · ${selectedProject.name}'
                    : 'Site: All';
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          tagLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (_projectFilter != 'ALL') ...[
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => setState(() => _projectFilter = 'ALL'),
                          borderRadius: BorderRadius.circular(5),
                          child: Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ]
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search site, address, client...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: _search.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Filter by project',
                onSelected: (v) => setState(() => _projectFilter = v),
                itemBuilder: (_) {
                  final current = projectCodes.contains(_projectFilter)
                      ? _projectFilter
                      : 'ALL';
                  return projectCodes
                      .map(
                        (c) => PopupMenuItem<String>(
                          value: c,
                          height: 36,
                          child: Row(
                            children: [
                              if (c == current)
                                Icon(Icons.check_rounded,
                                    size: 15, color: AppColors.primary)
                              else
                                const SizedBox(width: 15),
                              const SizedBox(width: 8),
                              Text(
                                c == 'ALL' ? 'All Projects' : c,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: c == current
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: c == current
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList();
                },
                child: Container(
                  width: 148,
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          (projectCodes.contains(_projectFilter)
                                      ? _projectFilter
                                      : 'ALL') ==
                                  'ALL'
                              ? 'All Projects'
                              : _projectFilter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Icon(Icons.arrow_drop_down_rounded,
                          size: 18, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ),
              Text(
                '${filtered.length} sites',
                style: AppTypography.tabular(
                  TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              ),
              if (canManage)
                FilledButton.icon(
                  onPressed: () => showCreateSiteDialog(
                    context: context,
                    projects: widget.projects,
                    onCreateSite: widget.onCreateSite,
                  ),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                  label: const Text('New Site'),
                ),
            ],
          ),
        const SizedBox(height: 16),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'No project sites found.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final cols = w >= 1040
                        ? 3
                        : w >= 660
                            ? 2
                            : 1;
                    const gap = 14.0;
                    final cardWidth = (w - gap * (cols - 1)) / cols;

                    return SingleChildScrollView(
                      child: Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: filtered.map((site) {
                          final siteTasks = widget.tasks
                              .where((t) => t.siteId == site.id)
                              .toList();
                          return SizedBox(
                            width: cardWidth,
                            child: _SiteCard(
                              site: site,
                              tasksCount: siteTasks.length,
                              onTap: () => widget.onOpenSite(site),
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    required this.site,
    required this.tasksCount,
    required this.onTap,
  });

  final ProjectSite site;
  final int tasksCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final locationText = [
      if (site.address != null && site.address!.isNotEmpty) site.address!,
      if (site.clientName != null && site.clientName!.isNotEmpty)
        site.clientName!,
    ].join(' · ');

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        hoverColor: AppColors.rowHover,
        child: Container(
          constraints: const BoxConstraints(minHeight: 174),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Icon(Icons.location_on_outlined,
                            color: AppColors.primary, size: 17),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          site.projectCode,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: site.status.bgColor,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          site.status.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: site.status.fgColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    site.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.schedule_outlined,
                          size: 13.5, color: AppColors.textMuted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          formatFullDateTime(site.scheduledAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.tabular(
                            TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (locationText.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.place_outlined,
                            size: 13.5, color: AppColors.textMuted),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            locationText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              Column(
                children: [
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.check_box_outlined,
                          size: 14, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        '$tasksCount tasks',
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(Icons.history_outlined,
                          size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        '${site.visits.length} visits',
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (site.assignedPeople.isNotEmpty)
                        AvatarStack(
                          members: site.assignedPeople,
                          maxVisible: 5,
                          radius: 12.5,
                          overlap: 7,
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

/// Full dedicated Site Detail Page:
/// - Site details (Name, Date-Time, Project link, optional Client/Address/Contact/In-charge)
/// - People Assigned to Site (Admin/Manager can assign anyone in the org)
/// - Site Visits log (supports multiple visits per site + "+ Log Visit")
/// - Site Tasks ONLY (strictly filtered to tasks assigned to this site)
class SiteDetailPage extends StatefulWidget {
  const SiteDetailPage({
    super.key,
    required this.site,
    required this.siteTasks,
    required this.currentRole,
    required this.onBack,
    required this.onOpenProject,
    required this.onOpenTask,
    required this.onUpdateTaskStatus,
    required this.onToggleSiteMember,
    required this.onAddVisit,
    required this.onCreateSiteTask,
    this.onUpdateSite,
    this.backLabel = 'Sites',
  });

  final ProjectSite site;
  final List<WorkTask> siteTasks;
  final OrgRole currentRole;
  final VoidCallback onBack;
  final VoidCallback onOpenProject;
  final ValueChanged<WorkTask> onOpenTask;
  final void Function(WorkTask task, TaskStatus newStatus) onUpdateTaskStatus;
  final ValueChanged<TeamMember> onToggleSiteMember;
  final void Function({
    required DateTime visitedAt,
    required String purpose,
    String? notes,
    required List<TeamMember> visitors,
  }) onAddVisit;
  final void Function({
    required String title,
    required String assignee,
    required TaskPriority priority,
  }) onCreateSiteTask;
  final Future<void> Function({
    required String name,
    String? address,
    String? city,
    String? state,
    String? clientName,
    String? contactInfo,
    required SiteStatus status,
    required DateTime scheduledAt,
  })? onUpdateSite;
  final String backLabel;

  @override
  State<SiteDetailPage> createState() => _SiteDetailPageState();
}

class _SiteDetailPageState extends State<SiteDetailPage> {
  Future<void> _showLogVisitDialog() async {
    final purposeCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var visitedAt = DateTime.now();
    final visitors = <TeamMember>{
      ...widget.site.assignedPeople.take(2),
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Log Site Visit'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: purposeCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Visit Purpose *',
                      hintText: 'e.g. Sensor calibration & gateway check',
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
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Notes / Observations (Optional)',
                      hintText: 'Findings, pending items, client sign-off...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Who Visited',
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
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (purposeCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save Visit'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      widget.onAddVisit(
        visitedAt: visitedAt,
        purpose: purposeCtrl.text.trim(),
        notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
        visitors: visitors.toList(),
      );
    }
    purposeCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _showCreateSiteTaskDialog() async {
    final titleCtrl = TextEditingController();
    var assignee = (widget.site.assignedPeople.isNotEmpty
            ? widget.site.assignedPeople.first
            : kWorkspaceMembers.first)
        .name;
    var priority = TaskPriority.medium;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: Text('New Task for ${widget.site.name}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Task Title *',
                    hintText: 'e.g. Verify surge protector installation',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: assignee,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Assignee (Any org member)',
                  ),
                  items: kWorkspaceMembers
                      .map((m) => DropdownMenuItem(
                            value: m.name,
                            child: Text('${m.name} (${m.orgRole.label})',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => assignee = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TaskPriority>(
                  initialValue: priority,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: TaskPriority.values
                      .map((p) =>
                          DropdownMenuItem(value: p, child: Text(p.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => priority = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Create Site Task'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      widget.onCreateSiteTask(
        title: titleCtrl.text.trim(),
        assignee: assignee,
        priority: priority,
      );
    }
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final site = widget.site;
    final canManage = widget.currentRole.canManageProjectsAndSites;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Breadcrumb bar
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
                  Text(' / ',
                      style: TextStyle(color: AppColors.textMuted)),
                  InkWell(
                    onTap: widget.onOpenProject,
                    child: Text(
                      site.projectCode,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  Text(' / ',
                      style: TextStyle(color: AppColors.textMuted)),
                  Expanded(
                    child: Text(
                      site.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (canManage && widget.onUpdateSite != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _showEditSiteDialog(site),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 14),
                      label: const Text('Edit', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(),

            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: _buildMainColumn(site),
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        SizedBox(
                          width: 330,
                          child: Container(
                            color: AppColors.surface,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: _buildSiteSidebar(site, canManage),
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
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: _buildSiteSidebar(site, canManage),
                          ),
                          const SizedBox(height: 16),
                          _buildMainColumn(site),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showEditSiteDialog(ProjectSite site) async {
    final nameCtrl = TextEditingController(text: site.name);
    final addrCtrl = TextEditingController(text: site.address ?? '');
    final cityCtrl = TextEditingController(text: site.city ?? '');
    final stateCtrl = TextEditingController(text: site.state ?? '');
    final clientCtrl = TextEditingController(text: site.clientName ?? '');
    final contactCtrl = TextEditingController(text: site.contactInfo ?? '');
    var status = site.status;
    var scheduledAt = site.scheduledAt;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Edit Site'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Site Name *'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<SiteStatus>(
                    initialValue: status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: SiteStatus.values
                        .map((s) =>
                            DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => status = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addrCtrl,
                    decoration: const InputDecoration(labelText: 'Address'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(labelText: 'City'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: stateCtrl,
                          decoration: const InputDecoration(labelText: 'State'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: clientCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Client Name'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: contactCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Contact'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: scheduledAt,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (d != null) {
                        setDialogState(() => scheduledAt = DateTime(
                              d.year,
                              d.month,
                              d.day,
                              scheduledAt.hour,
                              scheduledAt.minute,
                            ));
                      }
                    },
                    icon: const Icon(Icons.event_outlined, size: 15),
                    label: Text(
                        'Scheduled: ${formatDateWithYear(scheduledAt)}'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await widget.onUpdateSite?.call(
        name: nameCtrl.text.trim(),
        address: addrCtrl.text.trim(),
        city: cityCtrl.text.trim(),
        state: stateCtrl.text.trim(),
        clientName: clientCtrl.text.trim(),
        contactInfo: contactCtrl.text.trim(),
        status: status,
        scheduledAt: scheduledAt,
      );
    }
    nameCtrl.dispose();
    addrCtrl.dispose();
    cityCtrl.dispose();
    stateCtrl.dispose();
    clientCtrl.dispose();
    contactCtrl.dispose();
  }

  Widget _buildMainColumn(ProjectSite site) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Site Tasks Only
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(5),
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
                      child: Text(
                        'Site Tasks Only (${widget.siteTasks.length})',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (widget.currentRole.canManageProjectsAndSites)
                      FilledButton.icon(
                        onPressed: _showCreateSiteTaskDialog,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add Site Task'),
                      ),
                  ],
                ),
              ),
              const Divider(),
              if (widget.siteTasks.isEmpty)
                Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No tasks assigned to this site yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...widget.siteTasks.map(
                  (task) => Column(
                    children: [
                      InkWell(
                        onTap: () => widget.onOpenTask(task),
                        hoverColor: AppColors.rowHover,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 74,
                                child: Text(
                                  task.code,
                                  style: AppTypography.tabular(
                                    TextStyle(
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
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              PopupMenuButton<TaskStatus>(
                                onSelected: (s) =>
                                    widget.onUpdateTaskStatus(task, s),
                                itemBuilder: (_) => TaskStatus.values
                                    .map((s) => PopupMenuItem(
                                          value: s,
                                          child: JiraStatusLozenge(status: s),
                                        ))
                                    .toList(),
                                child: JiraStatusLozenge(
                                  status: task.status,
                                  showCaret: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (task != widget.siteTasks.last) const Divider(),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 2. Site Visits Log (Multiple visits per site)
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(5),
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
                      child: Text(
                        'Site Visits (${site.visits.length})',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _showLogVisitDialog,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Log Visit'),
                    ),
                  ],
                ),
              ),
              const Divider(),
              if (site.visits.isEmpty)
                Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No site visits recorded yet. Click "Log Visit" to record one.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...site.visits.map(
                  (visit) => Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.event_available_outlined,
                                    size: 16, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    visit.purpose,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatFullDateTime(visit.visitedAt),
                                  style: AppTypography.tabular(
                                    TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (visit.notes != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                visit.notes!,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: visit.visitors
                                  .map(
                                    (v) => Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.primarySoft,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        v.name,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                      if (visit != site.visits.last) const Divider(),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSiteSidebar(ProjectSite site, bool canManage) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'SITE DETAILS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textMuted,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          site.name,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        _SiteInfoRow(
          label: 'Date & Time',
          value: formatFullDateTime(site.scheduledAt),
          tabular: true,
        ),
        _SiteInfoRow(
          label: 'Project',
          value: '${site.projectCode} · ${site.projectName}',
          onTap: widget.onOpenProject,
        ),
        _SiteInfoRow(label: 'Status', value: site.status.label),
        if (site.code != null) _SiteInfoRow(label: 'Site Code', value: site.code!),
        if (site.address != null)
          _SiteInfoRow(label: 'Address', value: site.address!),
        if ([site.city, site.state, site.postalCode, site.country]
            .any((v) => v != null && v.isNotEmpty))
          _SiteInfoRow(
            label: 'Region',
            value: [site.city, site.state, site.postalCode, site.country]
                .whereType<String>()
                .where((v) => v.isNotEmpty)
                .join(', '),
          ),
        if (site.latitude != null && site.longitude != null)
          _SiteInfoRow(
            label: 'Coordinates',
            value:
                '${site.latitude!.toStringAsFixed(5)}, ${site.longitude!.toStringAsFixed(5)}',
            tabular: true,
          ),
        if (site.clientName != null)
          _SiteInfoRow(label: 'Client', value: site.clientName!),
        if (site.contactInfo != null)
          _SiteInfoRow(label: 'Contact', value: site.contactInfo!),
        if (site.inCharge != null)
          _SiteInfoRow(label: 'In-charge', value: site.inCharge!.name),
        const SizedBox(height: 14),
        const Divider(),
        const SizedBox(height: 14),

        // People Assigned to Site (Admin / Manager only can manage)
        Row(
          children: [
            Expanded(
              child: Text(
                'ASSIGNED PEOPLE (${site.assignedPeople.length})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            if (canManage)
              PopupMenuButton<TeamMember>(
                tooltip: 'Assign or remove people on site',
                onSelected: widget.onToggleSiteMember,
                itemBuilder: (_) => kWorkspaceMembers.map((m) {
                  final assigned = site.assignedPeople.contains(m);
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
                            '${m.name} (${m.orgRole.label})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_add_alt_1_outlined,
                          size: 15, color: AppColors.primary),
                      SizedBox(width: 4),
                      Text(
                        'Assign',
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
        if (site.assignedPeople.isEmpty)
          Text(
            'No people assigned yet.',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          )
        else
          ...site.assignedPeople.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      m.initials,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${m.role} · ${m.orgRole.label}',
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
          ),
      ],
    );
  }
}

class _SiteInfoRow extends StatelessWidget {
  const _SiteInfoRow({
    required this.label,
    required this.value,
    this.tabular = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool tabular;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: onTap != null ? AppColors.primary : AppColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: Text(
                value,
                style: tabular ? AppTypography.tabular(style) : style,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
