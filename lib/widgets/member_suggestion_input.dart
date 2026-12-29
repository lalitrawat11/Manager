import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Reusable member typeahead input:
/// - Plain input box (no dropdown caret)
/// - Floating pop-out suggestion overlay (never stretches parent dialog height)
/// - Shows up to 3 suggestions at a time with internal scroll for more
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
    this.borderless = false,
  });

  final List<TeamMember> members;
  final Set<TeamMember> selected;
  final ValueChanged<TeamMember> onToggleMember;
  final bool singleSelect;
  final String hintText;
  final bool dense;
  final bool borderless;

  @override
  State<MemberSuggestionInput> createState() => _MemberSuggestionInputState();
}

class _MemberSuggestionInputState extends State<MemberSuggestionInput> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  final OverlayPortalController _overlayCtrl = OverlayPortalController();
  final GlobalKey _fieldKey = GlobalKey();
  final Object _tapRegionGroupId = Object();

  String _query = '';
  double _fieldWidth = 260;

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _syncOverlay() {
    final shouldShow = _query.trim().isNotEmpty;
    if (shouldShow) {
      final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        _fieldWidth = box.size.width;
      }
      if (!_overlayCtrl.isShowing) {
        _overlayCtrl.show();
      }
    } else if (_overlayCtrl.isShowing) {
      _overlayCtrl.hide();
    }
  }

  void _clearSearch() {
    _ctrl.clear();
    setState(() => _query = '');
    if (_overlayCtrl.isShowing) _overlayCtrl.hide();
  }

  List<TeamMember> _matchingMembers() {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return widget.members.where((m) {
      if (!widget.singleSelect && widget.selected.contains(m)) {
        return false;
      }
      return m.name.toLowerCase().contains(q) ||
          m.role.toLowerCase().contains(q) ||
          m.initials.toLowerCase().contains(q);
    }).toList();
  }

  Widget _buildFloatingSuggestions(BuildContext context) {
    final suggestions = _matchingMembers();
    // Each suggestion tile is ~48px tall -> 148px cleanly shows 3 rows + scroll for more.
    const double maxThreeRowsHeight = 148;

    return CompositedTransformFollower(
      link: _layerLink,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      followerAnchor: Alignment.topLeft,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topLeft,
        child: TapRegion(
          groupId: _tapRegionGroupId,
          onTapOutside: (_) {
            if (_overlayCtrl.isShowing) {
              _overlayCtrl.hide();
            }
          },
          child: Material(
            elevation: 8,
            shadowColor: Colors.black.withValues(alpha: 0.18),
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(5),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: _fieldWidth,
              constraints: const BoxConstraints(maxHeight: maxThreeRowsHeight),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: AppColors.border),
              ),
              child: suggestions.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      child: Text(
                        'No matching team members',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      itemCount: suggestions.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final m = suggestions[idx];
                        final isSelected = widget.selected.contains(m);
                        return InkWell(
                          onTap: () {
                            widget.onToggleMember(m);
                            _clearSearch();
                          },
                          child: SizedBox(
                            height: 48,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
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
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                          ),
                        );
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Plain input box anchored to floating suggestion OverlayPortal
        TapRegion(
          groupId: _tapRegionGroupId,
          child: CompositedTransformTarget(
            link: _layerLink,
            child: OverlayPortal(
              controller: _overlayCtrl,
              overlayChildBuilder: _buildFloatingSuggestions,
              child: TextField(
                key: _fieldKey,
                controller: _ctrl,
                focusNode: _focusNode,
                style: TextStyle(fontSize: widget.dense ? 13 : 13.5),
                onChanged: (v) {
                  setState(() => _query = v);
                  _syncOverlay();
                },
                onTap: () {
                  if (_query.trim().isNotEmpty) _syncOverlay();
                },
                decoration: widget.borderless
                    ? InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: widget.hintText,
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: AppColors.textMuted,
                        ),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: Icon(Icons.close_rounded,
                                    size: 15, color: AppColors.textMuted),
                                onPressed: _clearSearch,
                              )
                            : null,
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 24,
                          minHeight: 24,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                      )
                    : InputDecoration(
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
                                onPressed: _clearSearch,
                              )
                            : null,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: widget.dense ? 8 : 10,
                        ),
                      ),
              ),
            ),
          ),
        ),

        // 2. Selected name tags BELOW the input box
        if (widget.selected.isNotEmpty) ...[
          SizedBox(height: widget.borderless ? 4 : 8),
          if (widget.borderless)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: widget.selected.map((m) {
                return Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: AppColors.primarySoft,
                        child: Text(
                          m.initials,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          m.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => widget.onToggleMember(m),
                        borderRadius: BorderRadius.circular(5),
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            )
          else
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
