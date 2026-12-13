import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/mirage_engine.dart';
import '../languages.dart';

Future<Language?> showLanguagePicker(BuildContext context, Language current) {
  return showModalBottomSheet<Language>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Language you are learning',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            for (final l in languages)
              ListTile(
                leading: CircleAvatar(child: Text(l.code.toUpperCase())),
                title: Text(l.name),
                trailing: l == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, l),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

/// Everything the first test build needs to settle the plan's open
/// questions: raw engine output, timings, and two switches.
Future<void> showDebugSheet(
  BuildContext context, {
  required ScanResult? last,
  required String? error,
  required Map<String, Object?> options,
  required ValueChanged<Map<String, Object?>> onOptions,
  required VoidCallback onReplayOnboarding,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => _DebugSheet(
        scroll: scroll,
        last: last,
        error: error,
        options: options,
        onOptions: onOptions,
        onReplayOnboarding: onReplayOnboarding,
      ),
    ),
  );
}

class _DebugSheet extends StatefulWidget {
  const _DebugSheet({
    required this.scroll,
    required this.last,
    required this.error,
    required this.options,
    required this.onOptions,
    required this.onReplayOnboarding,
  });

  final ScrollController scroll;
  final ScanResult? last;
  final String? error;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>> onOptions;

  /// Shows the first-run screens and tips again; saved words stay.
  final VoidCallback onReplayOnboarding;

  @override
  State<_DebugSheet> createState() => _DebugSheetState();
}

class _DebugSheetState extends State<_DebugSheet> {
  late final _optionsText = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(widget.options));
  String? _optionsError;

  @override
  void dispose() {
    _optionsText.dispose();
    super.dispose();
  }

  void _applyOptions() {
    try {
      final parsed = jsonDecode(_optionsText.text);
      if (parsed is! Map<String, dynamic>) throw const FormatException('not an object');
      widget.onOptions(parsed);
      setState(() => _optionsError = null);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Options apply to the next scan')));
    } catch (e) {
      setState(() => _optionsError = 'Invalid JSON: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.last;
    final mono = const TextStyle(fontFamily: 'monospace', fontSize: 12);
    final raw = r?.scan.raw ?? '';
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        Text('Debug', style: Theme.of(context).textTheme.titleLarge),
        if (widget.error != null) ...[
          const SizedBox(height: 8),
          SelectableText(widget.error!,
              style: const TextStyle(color: Colors.redAccent)),
        ],
        if (r != null) ...[
          const SizedBox(height: 8),
          Text('Frame ${r.frameWidth}×${r.frameHeight} · convert ${r.convertMs} ms'
              ' · Mirage ${r.modelMs} ms'),
          if (r.scan.caption != null) ...[
            const SizedBox(height: 8),
            Text('Caption: ${r.scan.caption}'),
          ],
          const SizedBox(height: 12),
          for (final o in r.scan.objects)
            Text(
              '${o.score.toStringAsFixed(2)}  ${o.name}'
              '${o.outline.isEmpty ? '  [no outline]' : '  [${o.outline.length} pts]'}',
              style: mono,
            ),
        ],
        const Divider(height: 32),
        const SizedBox(height: 8),
        const Text('cactus_describe options (JSON)'),
        const SizedBox(height: 6),
        TextField(
          controller: _optionsText,
          maxLines: null,
          style: mono,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            errorText: _optionsError,
          ),
        ),
        Row(children: [
          TextButton(onPressed: _applyOptions, child: const Text('Apply')),
          TextButton(
            onPressed: () => _optionsText.text = const JsonEncoder.withIndent('  ')
                .convert(kDefaultDescribeOptions),
            child: const Text('Reset'),
          ),
        ]),
        const Divider(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              Navigator.pop(context);
              widget.onReplayOnboarding();
            },
            icon: const Icon(Icons.replay, size: 18),
            label: const Text('Replay onboarding'),
          ),
        ),
        const Divider(height: 32),
        Row(
          children: [
            const Expanded(child: Text('Raw engine output')),
            TextButton.icon(
              onPressed: raw.isEmpty
                  ? null
                  : () => Clipboard.setData(ClipboardData(text: raw)),
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy'),
            ),
          ],
        ),
        SelectableText(
          raw.isEmpty
              ? '(no scan yet)'
              : raw.length > 20000
                  ? '${raw.substring(0, 20000)}…'
                  : raw,
          style: mono,
        ),
      ],
    );
  }
}
