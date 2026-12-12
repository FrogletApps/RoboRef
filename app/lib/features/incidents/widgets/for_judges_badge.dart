import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';

/// High-contrast badge indicating an incident note has been flagged for event judges.
class ForJudgesBadge extends StatelessWidget {
  const ForJudgesBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.indigo.shade700,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.gavel,
              size: 12,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            context.l10n.incidentsForJudgesBadge,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
