import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Reusable member typeahead input:
/// - Plain input box (no dropdown caret)
/// - Shows matching suggestions only when typing
/// - Displays selected name tag(s) BELOW the input box
class MemberSuggestionInput extends StatefulWidget {
  const MemberSuggestionInput({
    super.key,
    required this.members,
    required this.selected,
    required this.onToggleMember,
    this.singleSelect = false,
    this.hintText = 'Type a name to search...',
    this.dense = false,
  });

  final List<TeamMember> members;
  final Set<TeamMember> selected;
  final ValueChanged<TeamMember> onToggleMember;
  final bool singleSelect;
  final String hintText;
  final bool dense;

  @override
  State<MemberSuggestionInput> createState() => _MemberSuggestionInputState();
}

class _MemberSuggestionInputState extends State<MemberSuggestionInput> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final suggestions = q.isEmpty
        ? const <TeamMember>[]
        : widget.members.where((m) {
            if (!widget.singleSelect && widget.selected.contains(m)) {
              return false;
            }
            return m.name.toLowerCase().contains(q) ||
                m.role.toLowerCase().contains(q) ||
                m.initials.toLowerCase().contains(q);
          }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Plain input box (no dropdown caret)
        TextField(
          controller: _ctrl,
          style: TextStyle(fontSize: widget.dense ? 13 : 13.5),
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            isDense: true,
            hintText: widget.hintText,
            hintStyle: TextStyle(
              fontSize: widget.dense ? 12.5 : 13,
              color: AppColors.textMuted,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: widget.dense ? 16 : 18,
              color: AppColors.textMuted,
            ),
            prefixIconConstraints: BoxConstraints(
              minWidth: widget.dense ? 32 : 36,
              minHeight: widget.dense ? 32 : 36,
            ),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(Icons.close_rounded,
                        size: 16, color: AppColors.textMuted),
                    onPressed: () {
                      _ctrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: widget.dense ? 8 : 10,
            ),
          ),
        ),

        // 2. Live suggestions (only shown while typing)
        if (q.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 170),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.border),
            ),
            child: suggestions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      'No matching team members',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: suggestions.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final m = suggestions[idx];
                      final isSelected = widget.selected.contains(m);
                      return InkWell(
                        onTap: () {
                          widget.onToggleMember(m);
                          _ctrl.clear();
                          setState(() => _query = '');
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: isSelected
                                    ? AppColors.primary
                                    : AppColors.primarySoft,
                                child: Text(
                                  m.initials,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      m.role,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                Icon(Icons.check_rounded,
                                    size: 16, color: AppColors.primary),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],

        // 3. Selected name tags BELOW the input box
        if (widget.selected.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: widget.selected.map((m) {
              return Container(
                padding: const EdgeInsets.fromLTRB(5, 4, 6, 4),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        m.initials,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      m.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: () => widget.onToggleMember(m),
                      borderRadius: BorderRadius.circular(5),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
