import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/escalation_utils.dart';

({Color bg, Color border, Color fg}) _resolveEscalationColors(
  BuildContext context,
  EscalationLevel level,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  if (level == EscalationLevel.recommended) {
    return isDark
        ? (
            bg: const Color(0xFF3E1F14),
            border: Colors.orange.shade300.withValues(alpha: 0.5),
            fg: const Color(0xFFFFCC80),
          )
        : (
            bg: const Color(0xFFFFF3E0),
            border: const Color(0xFFE65100).withValues(alpha: 0.45),
            fg: const Color(0xFF9A3412),
          );
  }
  return isDark
      ? (
          bg: const Color(0xFF36280E),
          border: Colors.amber.shade300.withValues(alpha: 0.45),
          fg: const Color(0xFFFFE082),
        )
      : (
          bg: const Color(0xFFFFF8E1),
          border: const Color(0xFFB45309).withValues(alpha: 0.45),
          fg: const Color(0xFF78350F),
        );
}

/// Accessible recommendation banner shown in Add/Edit Note and Team Details
/// when a team approaches or reaches the Escalate to DQ minor violation threshold.
class EscalationRecommendationBanner extends StatelessWidget {
  final TeamEscalationStatus status;
  final String title;
  final String message;
  final VoidCallback? onSwitchToMajor;
  final bool liveRegion;

  const EscalationRecommendationBanner({
    super.key,
    required this.status,
    required this.title,
    required this.message,
    this.onSwitchToMajor,
    this.liveRegion = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!status.hasWarning) return const SizedBox.shrink();

    final colors = _resolveEscalationColors(context, status.level);

    return Semantics(
      container: true,
      liveRegion: liveRegion,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 20,
                      color: colors.fg,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: colors.fg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: colors.fg,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (onSwitchToMajor != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const ValueKey('escalate_to_major_button'),
                  onPressed: onSwitchToMajor,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: colors.fg,
                    side: BorderSide(color: colors.border),
                  ),
                  icon: const Icon(Icons.gavel, size: 18),
                  label: Text(context.l10n.escalationSwitchToMajorButton),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact, high-contrast badge shown on team and match detail cards when a
/// team is approaching or has reached the Escalate to DQ recommendation threshold.
class EscalationRecommendationBadge extends StatelessWidget {
  final TeamEscalationStatus status;

  const EscalationRecommendationBadge({
    super.key,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    final ruleCodes = status.formattedRuleCodes;
    if (!status.hasWarning || ruleCodes.isEmpty) return const SizedBox.shrink();

    final colors = _resolveEscalationColors(context, status.level);
    final l10n = context.l10n;
    final displayText = status.isRecommended
        ? l10n.escalationBadgeRecommended(
            ruleCodes,
            status.minorCount,
            status.threshold,
          )
        : l10n.escalationBadgeApproaching(
            ruleCodes,
            status.minorCount,
            status.threshold,
          );
    final semanticsLabel = status.isRecommended
        ? l10n.escalationBadgeRecommendedSemantics(
            ruleCodes,
            status.minorCount,
            status.threshold,
          )
        : l10n.escalationBadgeApproachingSemantics(
            ruleCodes,
            status.minorCount,
            status.threshold,
          );

    return Semantics(
      container: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.bg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 14,
              color: colors.fg,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                displayText,
                style: TextStyle(
                  color: colors.fg,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
