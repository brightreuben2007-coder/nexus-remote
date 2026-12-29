import 'dart:async';

import 'package:flutter/material.dart';

import 'remote_desktop.dart';

import '../../core/theme/panel.dart';
import '../connection/dashboard.dart';
import '../connection/session.dart';

class Meters extends StatefulWidget {
  const Meters(this.session, {super.key, this.compact = false});
  final Session session;
  final bool compact;
  @override
  State<Meters> createState() => _MetersState();
}

class _MetersState extends State<Meters> with WidgetsBindingObserver {
  Timer? timer;
  Map<String, dynamic>? data;
  bool active = true, current = false, reading = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    current = ModalRoute.isCurrentOf(context) ?? true;
    sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    sync();
  }

  void sync() {
    if (!current || !active || widget.session.phase != Phase.connected) {
      generation++;
      timer?.cancel();
      timer = null;
      if (data != null) setState(() => data = null);
    } else if (timer == null) {
      timer = Timer.periodic(const Duration(seconds: 2), (_) => read());
      read();
    }
  }

  Future<void> read() async {
    if (reading) return;
    reading = true;
    final id = generation;
    final value = await widget.session.system('status');
    reading = false;
    if (mounted && id == generation) setState(() => data = value);
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.session.removeListener(sync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Widget meter(String name, IconData icon, String detail) {
    final value = data?[name] as int?;
    return Container(
      decoration: frame().copyWith(color: surface),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (!widget.compact) ...[
                Icon(icon, color: muted, size: 20),
                const SizedBox(width: 10),
              ],
              Text(name.toUpperCase(), style: label(17)),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: radius,
                  child: LinearProgressIndicator(
                    value: (value ?? 0) / 100,
                    color: accent,
                    backgroundColor: well,
                    minHeight: 9,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(value == null ? '--' : '$value%', style: readout),
            ],
          ),
          if (!widget.compact && data != null) ...[
            const SizedBox(height: 6),
            Text(detail, style: body.copyWith(color: muted)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      meter('cpu', Icons.memory, 'Processor load'),
      meter('ram', Icons.developer_board, '${data?['ram_gb']} GiB installed'),
      if (!widget.compact) ...[
        meter(
          'disk',
          Icons.storage,
          '${data?['drive']}   ${data?['free_gb']} GiB free',
        ),
        meter(
          'battery',
          Icons.battery_std,
          data?['battery'] == null
              ? 'No battery reported'
              : data?['plugged'] == true
              ? 'Plugged in'
              : 'On battery',
        ),
      ],
    ],
  );
}

class SystemScreen extends StatefulWidget {
  const SystemScreen(this.session, {super.key});
  final Session session;
  @override
  State<SystemScreen> createState() => _SystemState();
}

class _SystemState extends State<SystemScreen> with WidgetsBindingObserver {
  bool busy = false;
  int generation = 0;
  String? notice;
  bool get online => widget.session.phase == Phase.connected;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(refresh);
  }

  void refresh() {
    if (!online) generation++;
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) generation++;
  }

  @override
  void dispose() {
    widget.session.removeListener(refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> ask(String choice) async {
    if (!online || busy) return;
    final id = generation;
    final name = choice == 'shutdown' ? 'SHUT DOWN' : choice.toUpperCase();
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final result = await widget.session.system('prepare', {'choice': choice});
      if (!mounted || id != generation) return;
      final token = result?['confirmation'];
      if (token is! String) {
        notice = 'PC unavailable. Try again.';
        return;
      }
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: surface,
          title: Text('$name?', style: label(26)),
          content: Text(
            '${widget.session.pc}\n\n${switch (choice) {
              'lock' => 'You will need to unlock the PC to continue.',
              'sleep' => 'The connection will drop until the PC wakes.',
              _ => 'Save your work first. Apps will close and the connection will drop.',
            }}',
            style: body,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(name),
            ),
          ],
        ),
      );
      if (!mounted || yes != true) return;
      if (!online || id != generation) {
        notice = 'Connection changed. Confirm again.';
        return;
      }
      final sent = await widget.session.system('confirm', {
        'choice': choice,
        'confirmation': token,
      });
      notice = sent == null
          ? 'No confirmation from Windows. Check your PC.'
          : 'Request accepted by Windows.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: background,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 490),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('NEXUS  /  SYSTEM', style: label(32)),
                      ),
                    ),
                    const SizedBox(width: 10),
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
                const SizedBox(height: 20),
                Meters(widget.session),
                RemoteDesktop(widget.session),
                const SizedBox(height: 8),
                Text('POWER CONTROLS', style: label(17).copyWith(color: muted)),
                const SizedBox(height: 10),
                for (final row in [
                  [
                    ('lock', Icons.lock_outline),
                    ('sleep', Icons.bedtime_outlined),
                  ],
                  [
                    ('restart', Icons.restart_alt),
                    ('shutdown', Icons.power_settings_new),
                  ],
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        for (final item in row)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: KeyFace(
                                primary: true,
                                action: online && !busy
                                    ? () => ask(item.$1)
                                    : null,
                                child: Column(
                                  children: [
                                    Icon(
                                      item.$2,
                                      color: item.$1 == 'shutdown'
                                          ? accent
                                          : ink,
                                    ),
                                    const SizedBox(height: 5),
                                    FittedBox(
                                      child: Text(
                                        item.$1 == 'shutdown'
                                            ? 'SHUT DOWN'
                                            : item.$1.toUpperCase(),
                                        style: label(19),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (notice != null) Text(notice!, style: body),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
