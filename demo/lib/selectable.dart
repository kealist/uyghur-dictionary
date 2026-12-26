import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

/// Lets people select and copy all the text inside. Flutter copies separate
/// texts run together, so this puts back the line breaks and spaces.
class SelectableTextArea extends StatefulWidget {
  const SelectableTextArea({super.key, required this.child});

  final Widget child;

  @override
  State<SelectableTextArea> createState() => _SelectableTextAreaState();
}

class _SelectableTextAreaState extends State<SelectableTextArea> {
  final _delegate = _LinesDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);
}

class _LinesDelegate extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final copied = StringBuffer();
    Rect? last;
    for (final part in selectables) {
      final text = part.getSelectedContent()?.plainText ?? '';
      if (text.isEmpty) continue;
      final place = MatrixUtils.transformRect(
          part.getTransformTo(null), Offset.zero & part.size);
      if (last != null) {
        final sameLine =
            place.center.dy > last.top && place.center.dy < last.bottom;
        copied.write(sameLine ? '  ' : '\n');
      }
      copied.write(text);
      last = place;
    }
    return last == null ? null : SelectedContent(plainText: '$copied');
  }
}

/// Drops the highlight, before a tap changes the text under it.
void clearSelection(BuildContext context) => context
    .findAncestorStateOfType<SelectionAreaState>()
    ?.selectableRegion
    .clearSelection();

/// A scrolling page whose text can be selected across all its parts.
class SelectablePage extends StatelessWidget {
  const SelectablePage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SelectionArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: SelectableTextArea(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children),
          ),
        ),
      );
}
