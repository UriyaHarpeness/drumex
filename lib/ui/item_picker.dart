import 'package:material_ui/material_ui.dart';

import '../library/library.dart';

/// Picks one numbered exercise of a page, or the whole page.
class ItemPicker extends StatefulWidget {
  final List<ExerciseItem> items;
  final int? selected;
  final ValueChanged<int?> onSelect;

  const ItemPicker({super.key, required this.items, required this.selected, required this.onSelect});

  @override
  State<ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends State<ItemPicker> {
  final _all = GlobalKey();
  late final _keys = [for (final _ in widget.items) GlobalKey()];

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(ItemPicker old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = widget.selected;
      final chip = (index == null ? _all : _keys[index]).currentContext;
      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(chip, alignment: 0.5, duration: const Duration(milliseconds: 200));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = widget.items;
    final index = widget.selected;
    final onSelect = widget.onSelect;
    return Material(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Previous ([)',
              icon: const Icon(Icons.chevron_left),
              onPressed: index == null ? null : () => onSelect(index == 0 ? null : index - 1),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      key: _all,
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('All'),
                        tooltip: 'The whole page, one after another',
                        showCheckmark: false,
                        selected: index == null,
                        onSelected: (_) => onSelect(null),
                      ),
                    ),
                    for (var i = 0; i < items.length; i++)
                      Padding(
                        key: _keys[i],
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${items[i].number}'),
                          tooltip: items[i].label,
                          showCheckmark: false,
                          selected: index == i,
                          onSelected: (_) => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next (])',
              icon: const Icon(Icons.chevron_right),
              onPressed: index != null && index + 1 >= items.length
                  ? null
                  : () => onSelect(index == null ? 0 : index + 1),
            ),
          ],
        ),
      ),
    );
  }
}
