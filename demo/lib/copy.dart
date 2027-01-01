import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'main.dart';

/// Copies a word as it is written in one script, and shows a tick for a moment.
/// A message at the foot of the page would be hidden behind the details of a word.
class CopyButton extends StatefulWidget {
  const CopyButton(this.word, this.script, {super.key});

  /// The word in Arabic letters.
  final String word;
  final String script;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  Timer? _tick;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(
          ClipboardData(text: inScript(widget.word, widget.script)));
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _tick?.cancel();
    setState(() => _tick =
        Timer(const Duration(seconds: 2), () => setState(() => _tick = null)));
  }

  @override
  void didUpdateWidget(CopyButton old) {
    super.didUpdateWidget(old);
    if (old.word != widget.word || old.script != widget.script) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: _tick == null
            ? 'Copy ${inScript(widget.word, widget.script)}'
            : 'Copied',
        icon: Icon(_tick == null ? Icons.copy : Icons.check,
            size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
        onPressed: _copy,
      );
}
