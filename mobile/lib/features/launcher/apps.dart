import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/panel.dart';
import '../connection/dashboard.dart';
import '../connection/session.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen(this.session, {super.key});
  final Session session;
  @override
  State<AppsScreen> createState() => _AppsState();
}

class _AppsState extends State<AppsScreen> with WidgetsBindingObserver {
  List<Map<String, dynamic>> entries = [];
  bool loading = false;
  String? opening, notice;
  int generation = 0;
  bool get online => widget.session.phase == Phase.connected;
  late bool connected = online;
  @override
  void initState() {
    super.initState();
    connected = online;
    widget.session.addListener(sync);
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    widget.session.removeListener(sync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  void sync() {
    if (connected != online) {
      generation++;
      connected = online;
      opening = notice = null;
      entries = [];
      loading = false;
      if (online) refresh();
    }
    setState(() {});
  }

  Future<void> refresh() async {
    if (!online || loading || opening != null) return;
    final id = generation;
    setState(() {
      loading = true;
      notice = null;
    });
    final data = await widget.session.apps('list');
    if (!mounted || id != generation) return;
    setState(() {
      entries = (data?['apps'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();
      loading = false;
      if (data == null) notice = 'Could not load apps. Tap Refresh.';
    });
  }

  Future<void> open(Map<String, dynamic> app) async {
    if (!online || opening != null || loading) return;
    final id = generation;
    setState(() {
      opening = app['id'] as String;
      notice = null;
    });
    final result = await widget.session.apps('open', {'id': opening});
    if (!mounted || id != generation) return;
    setState(
      () => notice = result == null
          ? 'Could not open app. Refresh the list or check your PC.'
          : 'Opening ${app['name']} on ${widget.session.pc}',
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted && id == generation) setState(() => opening = null);
  }

  IconData icon(String name) => switch (name) {
    'Calculator' => Icons.calculate_outlined,
    'Notepad' || 'Word' => Icons.description_outlined,
    'File Explorer' => Icons.folder_open,
    'Paint' => Icons.palette_outlined,
    'Steam' || 'Epic Games' => Icons.sports_esports,
    'Chrome' || 'Edge' || 'Firefox' => Icons.public,
    'VLC' => Icons.play_circle_outline,
    'Excel' => Icons.table_chart_outlined,
    'PowerPoint' => Icons.slideshow,
    'Character Map' => Icons.text_fields,
    'Snipping Tool' => Icons.content_cut,
    'OBS Studio' => Icons.videocam_outlined,
    _ => Icons.apps,
  };
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: background,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('NEXUS  /  APPS', style: label(32)),
                    ),
                  ),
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
              Row(
                children: [
                  Expanded(child: Text('PC APPS', style: label(21))),
                  TextButton.icon(
                    onPressed: online && !loading && opening == null
                        ? refresh
                        : null,
                    icon: const Icon(Icons.refresh),
                    label: Text('REFRESH', style: label(16)),
                  ),
                ],
              ),
              if (loading) LinearProgressIndicator(color: accent),
              if (notice != null) Text(notice!, style: body),
              const SizedBox(height: 12),
              if (entries.isEmpty && !loading)
                Container(
                  decoration: frame().copyWith(color: surface),
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    children: [
                      Icon(Icons.apps, size: 48, color: accent),
                      const SizedBox(height: 12),
                      Text(
                        online ? 'NO APPS ADDED' : 'PC OFFLINE',
                        style: label(22),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        online
                            ? 'On your PC, choose ADD under APP LAUNCHER. Then tap REFRESH here.'
                            : 'Reconnect to see approved apps.',
                        style: body,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              LayoutBuilder(
                builder: (context, box) {
                  final columns = box.maxWidth >= 450
                      ? 3
                      : box.maxWidth >= 300
                      ? 2
                      : 1;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final app in entries)
                        SizedBox(
                          width: (box.maxWidth - 12 * (columns - 1)) / columns,
                          child: KeyFace(
                            primary: true,
                            highlight: opening == app['id'],
                            action: online && opening == null && !loading
                                ? () => open(app)
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Column(
                                children: [
                                  Icon(
                                    icon(app['name']),
                                    size: 38,
                                    color: accent,
                                  ),
                                  const SizedBox(height: 12),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      (app['name'] as String).toUpperCase(),
                                      style: label(19),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
