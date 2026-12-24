import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

typedef NoteInfoAction = ({String label, VoidCallback onPressed});

/// What a tapped note is, in plain words. Stays open (updating in place as other notes are
/// picked) until closed, and steps to the notes before and after.
class NoteInfoCard extends StatelessWidget {
  final HitDescription description;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;
  final List<NoteInfoAction> actions;

  const NoteInfoCard({
    super.key,
    required this.description,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onInverseSurface;
    final d = description;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Material(
          color: scheme.inverseSurface,
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          child: IconButtonTheme(
            data: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: on)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.title,
                          style: theme.textTheme.titleSmall?.copyWith(color: on, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Previous note (←)',
                        icon: const Icon(Icons.chevron_left),
                        onPressed: onPrevious,
                      ),
                      IconButton(tooltip: 'Next note (→)', icon: const Icon(Icons.chevron_right), onPressed: onNext),
                      IconButton(tooltip: 'Close (Esc)', icon: const Icon(Icons.close), onPressed: onClose),
                    ],
                  ),
                  for (final v in d.voices)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(
                              v.label,
                              style: TextStyle(color: on.withValues(alpha: 0.7), fontSize: 12, height: 1.6),
                            ),
                          ),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: v.notes.join(' + '),
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  if (v.details.isNotEmpty)
                                    TextSpan(
                                      text: '\n${v.details.join(' · ')}',
                                      style: TextStyle(color: on.withValues(alpha: 0.75), fontSize: 12),
                                    ),
                                ],
                              ),
                              style: TextStyle(color: on),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (actions.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 4,
                        children: [
                          for (final a in actions)
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: scheme.inversePrimary),
                              onPressed: a.onPressed,
                              child: Text(a.label),
                            ),
                        ],
                      ),
                    )
                  else
                    const SizedBox(height: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
