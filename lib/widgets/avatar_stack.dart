import 'package:material_ui/material_ui.dart';

import '../models/work_models.dart';
import '../theme/app_theme.dart';

/// Compact overlapping display-picture stack with a `+N` overflow badge
/// when [members] exceeds [maxVisible].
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
              child: Tooltip(
                message: '${visible[i].name} (${visible[i].role})',
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: effectiveRing, width: ringWidth),
                  ),
                  child: CircleAvatar(
                    radius: radius,
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      visible[i].initials,
                      style: TextStyle(
                        fontSize: (radius * 0.85).clamp(8.5, 11.0),
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (extraCount > 0)
            Positioned(
              left: visible.length * step,
              top: 0,
              child: Tooltip(
                message: extraMembers.map((m) => m.name).join(', '),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: effectiveRing, width: ringWidth),
                  ),
                  child: CircleAvatar(
                    radius: radius,
                    backgroundColor: AppColors.surfaceSubtle,
                    child: Text(
                      '+$extraCount',
                      style: TextStyle(
                        fontSize: (radius * 0.8).clamp(8.5, 10.5),
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
