import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accent.dart';
import 'panel.dart';

class AccentPicker extends StatefulWidget {
  const AccentPicker({super.key});
  @override
  State<AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends State<AccentPicker> {
  final editor = TextEditingController();
  bool expanded = false, busy = false;
  AccentPair? draft;
  String? error;

  @override
  void initState() {
    super.initState();
    accentPreference.addListener(refresh);
  }

  void refresh() => setState(() {});

  @override
  void dispose() {
    accentPreference.removeListener(refresh);
    editor.dispose();
    super.dispose();
  }

  void choose(String raw) {
    setState(() {
      draft = AccentPair.parse(raw);
      error = draft == null
          ? 'Use six hex digits. Black and white are unavailable.'
          : null;
    });
  }

  void open() {
    if (expanded) {
      setState(() => expanded = false);
      return;
    }
    editor.text = hex(accent);
    choose(editor.text);
    setState(() => expanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(
          context,
          alignment: .1,
          duration: const Duration(milliseconds: 180),
        );
      }
    });
  }

  Future<void> apply() async {
    if (draft == null || busy) return;
    setState(() => busy = true);
    try {
      await accentPreference.save(draft!);
      if (mounted) setState(() => expanded = false);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not save. Unlock your phone and retry.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget chip(Color color) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final sample = draft ?? accentPreference.value;
    final adjusted =
        draft != null &&
        editor.text.toUpperCase().replaceFirst('#', '') !=
            hex(sample.highlight);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyFace(
          action: busy ? null : open,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              chip(accent),
              const SizedBox(width: 8),
              Flexible(child: Text('ACCENT COLOR', style: label(18))),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                color: ink,
              ),
            ],
          ),
        ),
        if (expanded)
          Container(
            decoration: frame(),
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 224),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final item in presets.entries)
                        Semantics(
                          label: item.key,
                          button: true,
                          selected:
                              sample.highlight.toARGB32() ==
                              (0xff000000 | item.value),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: busy
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    editor.text = item.value
                                        .toRadixString(16)
                                        .padLeft(6, '0')
                                        .toUpperCase();
                                    choose(editor.text);
                                  },
                            child: SizedBox.square(
                              dimension: 48,
                              child: Center(
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: ShapeDecoration(
                                    color: Color(0xff000000 | item.value),
                                    shape: const BeveledRectangleBorder(
                                      borderRadius: BorderRadius.all(
                                        Radius.circular(7),
                                      ),
                                    ),
                                  ),
                                  child:
                                      sample.highlight.toARGB32() ==
                                          (0xff000000 | item.value)
                                      ? const Icon(
                                          Icons.check,
                                          color: Color(0xff161513),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: editor,
                  style: readout,
                  autocorrect: false,
                  enableSuggestions: false,
                  enabled: !busy,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: choose,
                  decoration: InputDecoration(
                    labelText: 'CUSTOM HEX',
                    labelStyle: body.copyWith(color: muted),
                    hintText: 'FF6A00',
                    border: const OutlineInputBorder(),
                    errorText: error,
                    errorMaxLines: 4,
                  ),
                ),
                if (adjusted)
                  Text(
                    'Lightened for visibility',
                    style: body.copyWith(color: muted),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    for (final pair in [
                      ('ACTIVE', visibleAccent(sample.highlight)),
                      ('PRESSED', visibleFill(sample)),
                    ])
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: frame(visibleAccent(sample.highlight))
                                .copyWith(
                                  color: pair.$1 == 'PRESSED'
                                      ? visibleFill(sample)
                                      : surface,
                                ),
                            child: Text(pair.$1, style: label(16)),
                          ),
                          Text('#${hex(pair.$2)}', style: body),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                KeyFace(
                  primary: true,
                  action: busy || draft == null ? null : apply,
                  child: Text('APPLY COLOR', style: label(18)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
