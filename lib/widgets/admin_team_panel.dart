import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

const List<String> _kDesignations = [
  'Senior Admin',
  'Project Manager',
  'Site Manager',
  'Site Engineer',
  'Field Engineer',
  'Senior Engineer',
  'Backend Engineer',
  'Frontend Engineer',
  'QA Engineer',
  'Operations Executive',
  'Supervisor',
  'Technician',
];

enum _AdminTab {
  employees('Employees'),
  users('Users & Roles'),
  departments('Departments'),
  auditLogs('Audit Log');

  const _AdminTab(this.label);
  final String label;
}

/// Admin / Organization workspace backed by wms.employees, wms.users,
/// wms.departments, and wms.audit_logs.
class AdminTeamPanel extends StatefulWidget {
  const AdminTeamPanel({
    super.key,
    required this.apiClient,
    required this.currentRole,
    required this.isDesktop,
    required this.onEmployeesChanged,
  });

  final ApiClient? apiClient;
  final OrgRole currentRole;
  final bool isDesktop;
  final VoidCallback onEmployeesChanged;

  @override
  State<AdminTeamPanel> createState() => _AdminTeamPanelState();
}

class _AdminTeamPanelState extends State<AdminTeamPanel> {
  _AdminTab _tab = _AdminTab.employees;
  bool _loading = false;
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _departments = [];
  List<Map<String, dynamic>> _auditLogs = [];

  bool get _canManageUsers => widget.currentRole == OrgRole.admin;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = widget.apiClient;
    if (api == null) return;
    setState(() => _loading = true);
    try {
      final emps = await api.fetchEmployees();
      final depts = await api.fetchDepartments();
      List<Map<String, dynamic>> users = [];
      List<Map<String, dynamic>> audits = [];
      if (_canManageUsers) {
        try {
          users = await api.fetchUsers();
          audits = await api.fetchAuditLogs();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _employees = emps;
        _departments = depts;
        _users = users;
        _auditLogs = audits;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to load team: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _nextEmployeeCodePreview() {
    var maxNum = 0;
    for (final e in _employees) {
      final code = (e['employee_code'] as String?) ?? '';
      final digits = code.replaceAll(RegExp(r'[^0-9]'), '');
      final n = int.tryParse(digits) ?? 0;
      if (n > maxNum) maxNum = n;
    }
    return 'EMP-${(maxNum + 1).toString().padLeft(3, '0')}';
  }

  Future<void> _showCreateEmployeeDialog() async {
    final codeCtrl = TextEditingController(text: _nextEmployeeCodePreview());
    final firstCtrl = TextEditingController();
    final lastCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String? selectedDesignation = _kDesignations.first;
    String? deptId = _departments.isNotEmpty
        ? _departments.first['department_id'] as String?
        : null;
    String? validationError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Add Employee'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: codeCtrl,
                          readOnly: true,
                          enabled: false,
                          decoration: InputDecoration(
                            labelText: 'Code',
                            filled: true,
                            fillColor: AppColors.surfaceSubtle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: firstCtrl,
                          autofocus: true,
                          onChanged: (_) {
                            if (validationError != null) {
                              setDialogState(() => validationError = null);
                            }
                          },
                          decoration:
                              const InputDecoration(labelText: 'First Name *'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: lastCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Last Name'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedDesignation,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Designation'),
                          items: _kDesignations
                              .map(
                                (d) => DropdownMenuItem<String>(
                                  value: d,
                                  child: Text(d,
                                      overflow: TextOverflow.ellipsis),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setDialogState(() => selectedDesignation = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          onChanged: (_) {
                            if (validationError != null) {
                              setDialogState(() => validationError = null);
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Mobile (10 digits)',
                            hintText: '9876543210',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_departments.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: deptId,
                      decoration:
                          const InputDecoration(labelText: 'Department'),
                      items: _departments
                          .map(
                            (d) => DropdownMenuItem<String?>(
                              value: d['department_id'] as String,
                              child: Text(d['department_name'] as String),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDialogState(() => deptId = v),
                    ),
                  ],
                  if (validationError != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        validationError!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.alertRed,
                        ),
                      ),
                    ),
                  ],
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
                if (firstCtrl.text.trim().isEmpty) {
                  setDialogState(
                      () => validationError = 'First name is required.');
                  return;
                }
                final phone = phoneCtrl.text.trim();
                if (phone.isNotEmpty && phone.length != 10) {
                  setDialogState(() => validationError =
                      'Mobile number must be exactly 10 digits.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Add Employee'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && widget.apiClient != null) {
      try {
        await widget.apiClient!.createEmployee({
          'first_name': firstCtrl.text.trim(),
          if (lastCtrl.text.trim().isNotEmpty)
            'last_name': lastCtrl.text.trim(),
          if (emailCtrl.text.trim().isNotEmpty) 'email': emailCtrl.text.trim(),
          if (phoneCtrl.text.trim().isNotEmpty) 'phone': phoneCtrl.text.trim(),
          if (selectedDesignation != null && selectedDesignation!.isNotEmpty)
            'designation': selectedDesignation,
          if (deptId != null) 'department_id': deptId,
        });
        await _load();
        widget.onEmployeesChanged();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Create employee failed: $e')));
        }
      }
    }
    codeCtrl.dispose();
    firstCtrl.dispose();
    lastCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
  }

  Future<void> _showCreateUserDialog() async {
    final userCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var role = 'employee';
    String? employeeId;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: const Text('Create User Login'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: userCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Username *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'Email *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password * (min 8 chars)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: const [
                      DropdownMenuItem(value: 'admin', child: Text('Admin')),
                      DropdownMenuItem(
                          value: 'manager', child: Text('Manager')),
                      DropdownMenuItem(
                          value: 'employee', child: Text('Employee')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => role = v);
                    },
                  ),
                  if (_employees.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: employeeId,
                      decoration: const InputDecoration(
                          labelText: 'Link Employee (Optional)'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None'),
                        ),
                        ..._employees.map(
                          (e) => DropdownMenuItem<String?>(
                            value: e['employee_id'] as String,
                            child: Text(
                              '${e['employee_code']} · ${e['first_name']} ${e['last_name'] ?? ''}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDialogState(() => employeeId = v),
                    ),
                  ],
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
                if (userCtrl.text.trim().isEmpty ||
                    emailCtrl.text.trim().isEmpty ||
                    passCtrl.text.length < 8) {
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Create Login'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && widget.apiClient != null) {
      try {
        await widget.apiClient!.createUser(
          username: userCtrl.text.trim(),
          email: emailCtrl.text.trim(),
          password: passCtrl.text,
          role: role,
          employeeId: employeeId,
        );
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Create user failed: $e')));
        }
      }
    }
    userCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _showCreateDepartmentDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        title: const Text('Add Department'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration:
                    const InputDecoration(labelText: 'Department Name *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (ok == true && widget.apiClient != null) {
      try {
        await widget.apiClient!.createDepartment(
          departmentName: nameCtrl.text.trim(),
          description:
              descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
        );
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Create department failed: $e')));
        }
      }
    }
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.apiClient == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Sign in with the Go backend to manage Employees, Users, Departments, and Audit Logs.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    final tabs = _canManageUsers
        ? _AdminTab.values
        : const [_AdminTab.employees, _AdminTab.departments];

    Widget? actionButton;
    if (_canManageUsers) {
      if (_tab == _AdminTab.employees) {
        actionButton = FilledButton.icon(
          onPressed: _showCreateEmployeeDialog,
          icon: const Icon(Icons.person_add_outlined, size: 16),
          label: const Text('Add Employee'),
        );
      } else if (_tab == _AdminTab.users) {
        actionButton = FilledButton.icon(
          onPressed: _showCreateUserDialog,
          icon: const Icon(Icons.key_outlined, size: 16),
          label: const Text('Create Login'),
        );
      } else if (_tab == _AdminTab.departments) {
        actionButton = FilledButton.icon(
          onPressed: _showCreateDepartmentDialog,
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add Department'),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: AppColors.surface,
          padding: EdgeInsets.symmetric(horizontal: widget.isDesktop ? 24 : 12),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: tabs.map((t) {
                      final selected = _tab == t;
                      return InkWell(
                        onTap: () => setState(() => _tab = t),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: widget.isDesktop ? 16 : 12,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: selected
                                    ? AppColors.primary
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                          ),
                          child: Text(
                            t.label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              if (widget.isDesktop && actionButton != null) ...[
                const SizedBox(width: 8),
                actionButton,
              ],
            ],
          ),
        ),
        const Divider(),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (!widget.isDesktop && actionButton != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                const Spacer(),
                actionButton,
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(widget.isDesktop ? 24 : 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: switch (_tab) {
                  _AdminTab.employees => _buildEmployeesList(),
                  _AdminTab.users => _buildUsersList(),
                  _AdminTab.departments => _buildDepartmentsList(),
                  _AdminTab.auditLogs => _buildAuditLogsList(),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showEditEmployeeDialog(Map<String, dynamic> emp) async {
    final firstCtrl =
        TextEditingController(text: (emp['first_name'] as String?) ?? '');
    final lastCtrl =
        TextEditingController(text: (emp['last_name'] as String?) ?? '');
    final emailCtrl =
        TextEditingController(text: (emp['email'] as String?) ?? '');
    final phoneCtrl =
        TextEditingController(text: (emp['phone'] as String?) ?? '');
    final existingDesig = ((emp['designation'] as String?) ?? '').trim();
    final designationOptions = [
      ..._kDesignations,
      if (existingDesig.isNotEmpty && !_kDesignations.contains(existingDesig))
        existingDesig,
    ];
    String? selectedDesignation =
        existingDesig.isNotEmpty ? existingDesig : null;
    var deptId = emp['department_id'] as String?;
    var isActive = (emp['is_active'] as bool?) ?? true;
    String? validationError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: Text('Edit Employee (${emp['employee_code'] ?? ''})'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: firstCtrl,
                          decoration:
                              const InputDecoration(labelText: 'First Name *'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: lastCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Last Name'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          onChanged: (_) {
                            if (validationError != null) {
                              setDialogState(() => validationError = null);
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Mobile (10 digits)',
                            hintText: '9876543210',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: selectedDesignation,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Designation'),
                          items: [
                            const DropdownMenuItem<String?>(
                                value: null, child: Text('Select...')),
                            ...designationOptions.map(
                              (d) => DropdownMenuItem<String?>(
                                value: d,
                                child: Text(d, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                          onChanged: (v) =>
                              setDialogState(() => selectedDesignation = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    initialValue: _departments
                            .any((d) => d['department_id'] == deptId)
                        ? deptId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Department'),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('None')),
                      ..._departments.map((d) => DropdownMenuItem<String?>(
                            value: d['department_id'] as String,
                            child: Text(
                                (d['department_name'] as String?) ?? ''),
                          )),
                    ],
                    onChanged: (v) => setDialogState(() => deptId = v),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active employee',
                        style: TextStyle(fontSize: 13)),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                  if (validationError != null) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        validationError!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.alertRed,
                        ),
                      ),
                    ),
                  ],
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
                if (firstCtrl.text.trim().isEmpty) {
                  setDialogState(
                      () => validationError = 'First name is required.');
                  return;
                }
                final phone = phoneCtrl.text.trim();
                if (phone.isNotEmpty && phone.length != 10) {
                  setDialogState(() => validationError =
                      'Mobile number must be exactly 10 digits.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && widget.apiClient != null) {
      try {
        await widget.apiClient!.updateEmployee(
          emp['employee_id'] as String,
          {
            'first_name': firstCtrl.text.trim(),
            'last_name': lastCtrl.text.trim(),
            'email': emailCtrl.text.trim(),
            'phone': phoneCtrl.text.trim(),
            'designation': selectedDesignation ?? '',
            'department_id': deptId ?? '',
            'is_active': isActive,
          },
        );
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Update employee failed: $e')));
        }
      }
    }
    firstCtrl.dispose();
    lastCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
  }

  Future<void> _showResetPasswordDialog(Map<String, dynamic> user) async {
    final passCtrl = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          title: Text('Reset Password (${user['username']})'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password *',
                    hintText: 'Minimum 8 characters',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(error!,
                        style: TextStyle(
                            fontSize: 12, color: AppColors.alertRed)),
                  ),
                ],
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
                if (passCtrl.text.length < 8) {
                  setDialogState(
                      () => error = 'Password must be at least 8 characters.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Reset'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && widget.apiClient != null) {
      try {
        await widget.apiClient!.adminResetPassword(
          userId: user['user_id'] as String,
          newPassword: passCtrl.text,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Password reset for ${user['username']}.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Reset failed: $e')));
        }
      }
    }
    passCtrl.dispose();
  }

  Widget _buildEmployeesList() {
    return _ListBox(
      emptyText: 'No employees found.',
      children: _employees.map((e) {
        final name = '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'.trim();
        final active = (e['is_active'] as bool?) ?? true;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  (e['employee_code'] as String?) ?? '',
                  style: AppTypography.tabular(TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  )),
                ),
              ),
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: active
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                    if (!active) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.alertRedTint,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          'INACTIVE',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.alertRed,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  (e['designation'] as String?) ?? '-',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  (e['email'] as String?) ?? '-',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              if (_canManageUsers)
                IconButton(
                  tooltip: 'Edit employee',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showEditEmployeeDialog(e),
                  icon: Icon(Icons.edit_outlined,
                      size: 16, color: AppColors.textSecondary),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildUsersList() {
    return _ListBox(
      emptyText: 'No users found.',
      children: _users.map((u) {
        final roles = List<String>.from((u['roles'] as List?) ?? const []);
        final isActive = (u['is_active'] as bool?) ?? true;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            (u['full_name'] as String?) ?? '',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: isActive
                                  ? AppColors.textPrimary
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                        if (!isActive) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.alertRedTint,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'DISABLED',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.alertRed,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${u['username']} · ${u['email']}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                children: roles
                    .map(
                      (r) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          r.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              if (_canManageUsers)
                PopupMenuButton<String>(
                  tooltip: 'Manage user',
                  onSelected: (action) async {
                    if (action == 'reset_password') {
                      await _showResetPasswordDialog(u);
                    } else if (action == 'toggle_active') {
                      await widget.apiClient!.updateUser(
                        userId: u['user_id'] as String,
                        isActive: !isActive,
                      );
                      await _load();
                    } else if (action.startsWith('role:')) {
                      await widget.apiClient!.updateUser(
                        userId: u['user_id'] as String,
                        role: action.substring(5),
                      );
                      await _load();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'reset_password',
                      child: Text('Reset password'),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'role:admin',
                      child: Text('Set role: Admin'),
                    ),
                    const PopupMenuItem(
                      value: 'role:manager',
                      child: Text('Set role: Manager'),
                    ),
                    const PopupMenuItem(
                      value: 'role:employee',
                      child: Text('Set role: Employee'),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'toggle_active',
                      child: Text(
                        isActive ? 'Disable login' : 'Re-enable login',
                        style: TextStyle(
                          color: isActive
                              ? AppColors.alertRed
                              : AppColors.emerald,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  icon: Icon(Icons.more_vert_rounded,
                      size: 18, color: AppColors.textSecondary),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDepartmentsList() {
    return _ListBox(
      emptyText: 'No departments found.',
      children: _departments.map((d) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (d['department_name'] as String?) ?? '',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (d['description'] != null)
                      Text(
                        d['description'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                '${d['employee_count'] ?? 0} members',
                style: AppTypography.tabular(TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                )),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAuditLogsList() {
    return _ListBox(
      emptyText: 'No audit entries recorded yet.',
      children: _auditLogs.map((a) {
        final ts = DateTime.tryParse((a['created_at'] as String?) ?? '');
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  (a['action'] as String?) ?? '',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'by ${a['actor']} · ${a['entity_type']}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (ts != null)
                Text(
                  formatFullDateTime(ts.toLocal()),
                  style: AppTypography.tabular(TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  )),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _ListBox extends StatelessWidget {
  const _ListBox({required this.emptyText, required this.children});

  final String emptyText;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: children.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                emptyText,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(),
                  children[i],
                ],
              ],
            ),
    );
  }
}
