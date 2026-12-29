import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Compact overlapping display-picture stack with a `+N` overflow badge
/// when [members] exceeds [maxVisible].
/// Hovering any DP circle (or the `+N` badge) opens a rich detail card.
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.members,
    this.maxVisible = 5,
    this.radius = 11,
    this.overlap = 7,
    this.ringColor,
  });

  final List<TeamMember> members;
  final int maxVisible;
  final double radius;
  final double overlap;
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox.shrink();

    final visible = members.take(maxVisible).toList();
    final extraMembers = members.length > maxVisible
        ? members.sublist(maxVisible)
        : const <TeamMember>[];
    final extraCount = extraMembers.length;

    const ringWidth = 1.5;
    final itemSize = (radius * 2) + (ringWidth * 2);
    final step = (itemSize - overlap).clamp(8.0, itemSize);
    final totalItems = visible.length + (extraCount > 0 ? 1 : 0);
    final totalWidth = itemSize + (totalItems - 1) * step;

    final effectiveRing = ringColor ?? AppColors.surface;

    return SizedBox(
      width: totalWidth,
      height: itemSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * step,
              top: 0,
              child: MemberHoverAvatar(
                member: visible[i],
                radius: radius,
                ringColor: effectiveRing,
                ringWidth: ringWidth,
              ),
            ),
          if (extraCount > 0)
            Positioned(
              left: visible.length * step,
              top: 0,
              child: _OverflowHoverBadge(
                members: extraMembers,
                radius: radius,
                ringColor: effectiveRing,
                ringWidth: ringWidth,
              ),
            ),
        ],
      ),
    );
  }
}

/// Reusable DP circle that opens a floating detail card on hover showing
/// the member's full name, designation, and workspace role.
class MemberHoverAvatar extends StatefulWidget {
  const MemberHoverAvatar({
    super.key,
    required this.member,
    this.radius = 11,
    this.ringColor,
    this.ringWidth = 1.5,
  });

  final TeamMember member;
  final double radius;
  final Color? ringColor;
  final double ringWidth;

  @override
  State<MemberHoverAvatar> createState() => _MemberHoverAvatarState();
}

class _MemberHoverAvatarState extends State<MemberHoverAvatar> {
  final LayerLink _link = LayerLink();
  final OverlayPortalController _overlayCtrl = OverlayPortalController();
  final GlobalKey _anchorKey = GlobalKey();
  Timer? _hideTimer;
  bool _showAbove = false;
  Alignment _hAlign = Alignment.center;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onEnter() {
    _hideTimer?.cancel();
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final pos = box.localToGlobal(Offset.zero);
      final screen = MediaQuery.sizeOf(context);
      _showAbove = pos.dy + 130 > screen.height;
      if (pos.dx < 120) {
        _hAlign = Alignment.centerLeft;
      } else if (pos.dx + 140 > screen.width) {
        _hAlign = Alignment.centerRight;
      } else {
        _hAlign = Alignment.center;
      }
    }
    if (!_overlayCtrl.isShowing) {
      _overlayCtrl.show();
    }
  }

  void _onExit() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 90), () {
      if (mounted && _overlayCtrl.isShowing) {
        _overlayCtrl.hide();
      }
    });
  }

  Widget _buildHoverCard(BuildContext context) {
    final m = widget.member;
    final targetAnchor = _showAbove
        ? (_hAlign == Alignment.centerLeft
            ? Alignment.topLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.topRight
                : Alignment.topCenter)
        : (_hAlign == Alignment.centerLeft
            ? Alignment.bottomLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.bottomRight
                : Alignment.bottomCenter);
    final followerAnchor = _showAbove
        ? (_hAlign == Alignment.centerLeft
            ? Alignment.bottomLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.bottomRight
                : Alignment.bottomCenter)
        : (_hAlign == Alignment.centerLeft
            ? Alignment.topLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.topRight
                : Alignment.topCenter);

    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: targetAnchor,
      followerAnchor: followerAnchor,
      offset: Offset(0, _showAbove ? -6 : 6),
      child: Align(
        alignment: followerAnchor,
        child: IgnorePointer(
          child: Material(
            elevation: 8,
            shadowColor: Colors.black.withValues(alpha: 0.18),
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 224,
              padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primarySoft,
                      child: Text(
                        m.initials,
                        style: TextStyle(
                          fontSize: 12.5,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            m.role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        m.orgRole.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRing = widget.ringColor ?? AppColors.surface;
    return MouseRegion(
      onEnter: (_) => _onEnter(),
      onExit: (_) => _onExit(),
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _overlayCtrl,
          overlayChildBuilder: _buildHoverCard,
          child: Container(
            key: _anchorKey,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: effectiveRing, width: widget.ringWidth),
            ),
            child: CircleAvatar(
              radius: widget.radius,
              backgroundColor: AppColors.primarySoft,
              child: Text(
                widget.member.initials,
                style: TextStyle(
                  fontSize: (widget.radius * 0.85).clamp(8.5, 11.0),
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverflowHoverBadge extends StatefulWidget {
  const _OverflowHoverBadge({
    required this.members,
    required this.radius,
    required this.ringColor,
    required this.ringWidth,
  });

  final List<TeamMember> members;
  final double radius;
  final Color ringColor;
  final double ringWidth;

  @override
  State<_OverflowHoverBadge> createState() => _OverflowHoverBadgeState();
}

class _OverflowHoverBadgeState extends State<_OverflowHoverBadge> {
  final LayerLink _link = LayerLink();
  final OverlayPortalController _overlayCtrl = OverlayPortalController();
  final GlobalKey _anchorKey = GlobalKey();
  Timer? _hideTimer;
  bool _showAbove = false;
  Alignment _hAlign = Alignment.center;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onEnter() {
    _hideTimer?.cancel();
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final pos = box.localToGlobal(Offset.zero);
      final screen = MediaQuery.sizeOf(context);
      _showAbove = pos.dy + 180 > screen.height;
      if (pos.dx < 120) {
        _hAlign = Alignment.centerLeft;
      } else if (pos.dx + 140 > screen.width) {
        _hAlign = Alignment.centerRight;
      } else {
        _hAlign = Alignment.center;
      }
    }
    if (!_overlayCtrl.isShowing) {
      _overlayCtrl.show();
    }
  }

  void _onExit() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 90), () {
      if (mounted && _overlayCtrl.isShowing) {
        _overlayCtrl.hide();
      }
    });
  }

  Widget _buildHoverCard(BuildContext context) {
    final targetAnchor = _showAbove
        ? (_hAlign == Alignment.centerLeft
            ? Alignment.topLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.topRight
                : Alignment.topCenter)
        : (_hAlign == Alignment.centerLeft
            ? Alignment.bottomLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.bottomRight
                : Alignment.bottomCenter);
    final followerAnchor = _showAbove
        ? (_hAlign == Alignment.centerLeft
            ? Alignment.bottomLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.bottomRight
                : Alignment.bottomCenter)
        : (_hAlign == Alignment.centerLeft
            ? Alignment.topLeft
            : _hAlign == Alignment.centerRight
                ? Alignment.topRight
                : Alignment.topCenter);

    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: targetAnchor,
      followerAnchor: followerAnchor,
      offset: Offset(0, _showAbove ? -6 : 6),
      child: Align(
        alignment: followerAnchor,
        child: IgnorePointer(
          child: Material(
            elevation: 8,
            shadowColor: Colors.black.withValues(alpha: 0.18),
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 224,
              padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.members.length} more assigned',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                ...widget.members.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: AppColors.primarySoft,
                          child: Text(
                            m.initials,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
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
                                  fontSize: 12.5,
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _onEnter(),
      onExit: (_) => _onExit(),
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _overlayCtrl,
          overlayChildBuilder: _buildHoverCard,
          child: Container(
            key: _anchorKey,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border:
                  Border.all(color: widget.ringColor, width: widget.ringWidth),
            ),
            child: CircleAvatar(
              radius: widget.radius,
              backgroundColor: AppColors.surfaceSubtle,
              child: Text(
                '+${widget.members.length}',
                style: TextStyle(
                  fontSize: (widget.radius * 0.8).clamp(8.5, 10.5),
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
