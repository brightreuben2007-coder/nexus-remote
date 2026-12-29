import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/panel.dart';
import '../connection/dashboard.dart';
import '../connection/session.dart';

class KeysScreen extends StatefulWidget {
  const KeysScreen(this.session, {super.key});
  final Session session;
  @override
  State<KeysScreen> createState() => _KeysState();
}

class _KeysState extends State<KeysScreen> with WidgetsBindingObserver {
  final draft = TextEditingController();
  final mods = <String>{};
  bool sending = false;
  String? warning;
  bool get online => widget.session.phase == Phase.connected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(refresh);
  }

  void refresh() {
    if (!online) mods.clear();
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) setState(mods.clear);
  }

  @override
  void dispose() {
    widget.session.removeListener(refresh);
    WidgetsBinding.instance.removeObserver(this);
    draft.dispose();
    super.dispose();
  }

  Future<void> dispatch(Map<String, dynamic> payload) async {
    if (!online) return;
    final text = payload['text'] as String?;
    if (text != null && (sending || text.isEmpty)) return;
    setState(() {
      mods.clear();
      warning = null;
      if (text != null) sending = true;
    });
    final ok = await widget.session.keyboard(payload);
    if (!mounted) return;
    setState(() {
      if (text != null) {
        sending = false;
        if (ok && draft.text == text) draft.clear();
      }
      if (!ok) warning = 'Check the focused PC window before retrying.';
    });
  }

  void key(String name, [List<String>? shortcut]) =>
      dispatch({'key': name, 'modifiers': shortcut ?? mods.toList()});

  Widget face(String caption, VoidCallback action, {bool active = false}) =>
      KeyFace(
        action: online ? action : null,
        highlight: active,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            caption,
            style: label(18).copyWith(color: active ? accent : ink),
          ),
        ),
      );

  Widget bank(List<Widget> items, int columns) => LayoutBuilder(
    builder: (context, box) {
      final n = (box.maxWidth / 62).floor().clamp(1, columns);
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in items)
            SizedBox(width: (box.maxWidth - 6 * (n - 1)) / n, child: item),
        ],
      );
    },
  );

  Widget group(
    String name,
    List<String> keys,
    int columns, {
    bool open = false,
  }) => ExpansionTile(
    initiallyExpanded: open,
    tilePadding: EdgeInsets.zero,
    title: Text(name, style: label(18)),
    childrenPadding: const EdgeInsets.only(bottom: 12),
    children: [
      bank([
        for (final k in keys) face(k.toUpperCase(), () => key(k)),
      ], columns),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: background,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text('NEXUS  /  KEYS', style: label(32)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 78,
                      child: KeyFace(
                        action: () => Navigator.pop(context),
                        child: FittedBox(child: Text('HOME', style: label(16))),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Status(widget.session),
                const SizedBox(height: 16),
                TextField(
                  controller: draft,
                  enabled: online,
                  readOnly: sending,
                  style: body,
                  minLines: 1,
                  maxLines: 3,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(
                      RegExp(r'[\x00-\x08\x0B-\x1F]'),
                    ),
                    TextInputFormatter.withFunction(
                      (old, next) => next.text.length <= 512 ? next : old,
                    ),
                  ],
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: well,
                    hintText: 'Type for the focused PC window',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                KeyFace(
                  primary: true,
                  highlight: true,
                  action: online && !sending
                      ? () => dispatch({'text': draft.text})
                      : null,
                  child: Text(
                    sending ? 'SENDING' : 'SEND TEXT',
                    style: label(20),
                  ),
                ),
                if (warning != null) Text(warning!, style: body),
                const SizedBox(height: 16),
                bank([
                  face('COPY', () => key('c', ['ctrl'])),
                  face('PASTE', () => key('v', ['ctrl'])),
                  face('SWITCH APP', () => key('tab', ['alt'])),
                ], 3),
                const SizedBox(height: 6),
                bank([
                  face('START', () => key('esc', ['ctrl'])),
                  face('WIN+R', () => key('r', ['win'])),
                ], 2),
                const SizedBox(height: 12),
                group(
                  'EDIT & NAVIGATE',
                  [
                    'esc',
                    'tab',
                    'backspace',
                    'enter',
                    'left',
                    'up',
                    'down',
                    'right',
                    'home',
                    'end',
                    'delete',
                    'space',
                  ],
                  4,
                  open: true,
                ),
                group('FUNCTION KEYS', [
                  for (int i = 1; i <= 12; i++) 'f$i',
                ], 4),
                const SizedBox(height: 12),
                Text('NEXT KEY', style: label(14).copyWith(color: muted)),
                const SizedBox(height: 6),
                bank([
                  for (final mod in ['ctrl', 'alt', 'shift', 'win'])
                    face(
                      mod.toUpperCase(),
                      () => setState(() {
                        if (!mods.remove(mod)) mods.add(mod);
                      }),
                      active: mods.contains(mod),
                    ),
                ], 4),
                const SizedBox(height: 6),
                bank([
                  for (final k in 'qwertyuiopasdfghjklzxcvbnm1234567890'.split(
                    '',
                  ))
                    face(k.toUpperCase(), () => key(k)),
                ], 5),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
