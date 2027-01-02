import 'package:material_ui/material_ui.dart';

import '../library/library.dart';
import '../library/user_library.dart';
import 'common.dart';
import 'lingo.dart';
import 'variation_highlight.dart';

/// Description and variations. Variations stack in the order they're picked; the number on
/// each chip shows its place.
class VariationPanel extends StatelessWidget {
  final Exercise exercise;
  final String? note;
  final List<VariationDef> applied;
  final String custom;

  /// Whether [custom] applies, rather than only being kept.
  final bool customOn;
  final LibraryIssue? error;
  final bool wide;

  /// Below the description: how the practice has gone so far.
  final Widget? history;
  final ValueChanged<VariationDef> onToggle;
  final VoidCallback? onEditCustom;
  final VoidCallback onToggleCustom;
  final VoidCallback? onClear;

  /// Saves the changes as they are now; null when there are none, or nowhere to save them.
  final VoidCallback? onSave;

  /// Edits or deletes a variation saved in the app; null when nothing can be saved.
  final ValueChanged<VariationDef>? onManage;

  /// For an exercise written in the app.
  final VoidCallback? onEditExercise;
  final VoidCallback? onDeleteExercise;

  const VariationPanel({
    super.key,
    required this.exercise,
    required this.note,
    required this.applied,
    required this.custom,
    this.customOn = true,
    required this.error,
    required this.wide,
    this.history,
    required this.onToggle,
    required this.onEditCustom,
    required this.onToggleCustom,
    required this.onClear,
    this.onSave,
    this.onManage,
    this.onEditExercise,
    this.onDeleteExercise,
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
      if (onEditExercise != null)
        Row(
          children: [
            TextButton.icon(
              onPressed: onEditExercise,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit'),
            ),
            TextButton.icon(
              onPressed: onDeleteExercise,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete'),
            ),
          ],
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
          LingoButton([for (final v in applied) v.source, custom]),
          if (onSave != null) TextButton(onPressed: onSave, child: const Text('Save…')),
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
    final customChip = custom.isEmpty
        ? ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Write your own'),
            onPressed: onEditCustom,
          )
        : InputChip(
            avatar: const Icon(Icons.edit_note, size: 18),
            label: Text(customOn ? 'Your changes' : 'Your changes (off)'),
            onPressed: onEditCustom,
            onDeleted: onToggleCustom,
            deleteIcon: Icon(customOn ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
            deleteButtonTooltipMessage: customOn ? 'Turn your changes off' : 'Turn your changes on',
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
          if (custom.isNotEmpty) Opacity(opacity: customOn ? 1 : 0.5, child: _source(context, custom)),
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
                        onDeleted: _canManage(v) ? () => onManage!(v) : null,
                        deleteIcon: const Icon(Icons.more_vert, size: 18),
                        deleteButtonTooltipMessage: _manageTooltip(v),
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

  bool _canManage(VariationDef v) => onManage != null && v.file == UserLibrary.fileName;

  static String _manageTooltip(VariationDef v) => 'Edit or delete "${v.name}"';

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
      highlightVariation(text.trim(), Theme.of(context).colorScheme, lingo: lingoOf(context)),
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
                  if (_canManage(v))
                    IconButton(
                      tooltip: _manageTooltip(v),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.more_vert, size: 18),
                      onPressed: () => onManage!(v),
                    ),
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
