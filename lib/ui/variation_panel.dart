import 'package:material_ui/material_ui.dart';

import '../library/library.dart';
import 'common.dart';
import 'variation_highlight.dart';

/// Description and variations. Variations stack in the order they're picked; the number on
/// each chip shows its place.
class VariationPanel extends StatelessWidget {
  final Exercise exercise;
  final String? note;
  final List<VariationDef> applied;
  final String custom;
  final LibraryIssue? error;
  final bool wide;

  /// Below the description: how the practice has gone so far.
  final Widget? history;
  final ValueChanged<VariationDef> onToggle;
  final VoidCallback? onEditCustom;
  final VoidCallback? onClear;

  const VariationPanel({
    super.key,
    required this.exercise,
    required this.note,
    required this.applied,
    required this.custom,
    required this.error,
    required this.wide,
    this.history,
    required this.onToggle,
    required this.onEditCustom,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final header = <Widget>[
      if (note != null)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          color: scheme.tertiaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(note!, style: TextStyle(color: scheme.onTertiaryContainer)),
          ),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (exercise.level != null) LevelBadge(exercise.level!),
          if (exercise.pad) const PadBadge(),
          if (exercise.tempo != null) Text('${exercise.tempo!.round()} bpm', style: theme.textTheme.labelMedium),
          for (final t in exercise.tags)
            Text('#$t', style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary)),
        ],
      ),
      if (exercise.description != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(exercise.description!, style: theme.textTheme.bodyMedium),
        ),
      ?history,
      if (error != null)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(8)),
          child: Text(
            '${error!.where ?? 'Variation'}, line ${error!.line}: ${error!.message}',
            style: TextStyle(color: scheme.onErrorContainer),
          ),
        ),
    ];
    final title = Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Row(
        children: [
          Expanded(child: Text('Variations', style: theme.textTheme.titleSmall)),
          if (onClear != null) TextButton(onPressed: onClear, child: const Text('Clear')),
        ],
      ),
    );
    if (!exercise.supportsVariations) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ...header,
            const SizedBox(height: 8),
            Text('A reference score; it has no variations.', style: theme.textTheme.bodySmall),
          ],
        ),
      );
    }
    final customChip = ActionChip(
      avatar: Icon(custom.isEmpty ? Icons.add : Icons.edit_note, size: 18),
      label: Text(custom.isEmpty ? 'Write your own' : 'Your changes'),
      onPressed: onEditCustom,
    );
    if (wide) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...header,
          title,
          for (final v in exercise.variations) _tile(context, v),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: customChip),
          if (custom.isNotEmpty) _source(context, custom),
        ],
      );
    }
    return Material(
      color: scheme.surfaceContainerLow,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...header,
              title,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in exercise.variations)
                    Tooltip(
                      message: v.description == null ? v.source.trim() : '${v.description}\n\n${v.source.trim()}',
                      child: FilterChip(
                        avatar: applied.contains(v) ? _orderBadge(context, applied.indexOf(v) + 1) : null,
                        showCheckmark: false,
                        label: Text(v.name),
                        selected: applied.contains(v),
                        onSelected: (_) => onToggle(v),
                      ),
                    ),
                  customChip,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orderBadge(BuildContext context, int n) => CircleAvatar(
    radius: 9,
    backgroundColor: Theme.of(context).colorScheme.primary,
    child: Text('$n', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onPrimary)),
  );

  Widget _source(BuildContext context, String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text.rich(
      highlightVariation(text.trim(), Theme.of(context).colorScheme),
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
    ),
  );

  Widget _tile(BuildContext context, VariationDef v) {
    final selected = applied.contains(v);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: selected ? Theme.of(context).colorScheme.secondaryContainer : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onToggle(v),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (selected) ...[_orderBadge(context, applied.indexOf(v) + 1), const SizedBox(width: 8)],
                  Expanded(child: Text(v.name, style: Theme.of(context).textTheme.titleSmall)),
                ],
              ),
              if (v.description != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(v.description!)),
              _source(context, v.source),
            ],
          ),
        ),
      ),
    );
  }
}
