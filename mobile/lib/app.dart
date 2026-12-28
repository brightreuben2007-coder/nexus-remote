import 'package:flutter/material.dart';

import 'core/theme/panel.dart';
import 'core/theme/accent.dart';
import 'features/connection/dashboard.dart';
import 'features/connection/session.dart';
import 'features/pairing/pairing.dart';

class NexusApp extends StatefulWidget {
  const NexusApp({super.key, this.session, this.preview});
  final Session? session;
  final Widget? preview;

  @override
  State<NexusApp> createState() => _NexusState();
}

class _NexusState extends State<NexusApp> {
  late final session = widget.session ?? Session();
  bool loading = true;
  @override
  void initState() {
    super.initState();
    accentPreference.addListener(refreshTheme);
    loading = widget.session == null;
    if (loading) {
      accentPreference.load();
      session.restore().whenComplete(() {
        if (mounted) setState(() => loading = false);
      });
    }
  }

  void refreshTheme() => setState(() {});

  @override
  void dispose() {
    accentPreference.removeListener(refreshTheme);
    if (widget.session == null) session.dispose();
    super.dispose();
  }

  Widget get rules => const Expanded(
    child: Column(
      children: [
        Divider(height: 6, thickness: 1.5, color: outline),
        Divider(height: 6, thickness: 1.5, color: outline),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'NEXUS Remote',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        splashFactory: NoSplash.splashFactory,
        fontFamily: 'Plex',
        colorScheme: ColorScheme.dark(primary: accent, surface: surface),
      ),
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: DefaultTextStyle(
                  style: body,
                  child: ListenableBuilder(
                    listenable: session,
                    builder: (_, child) => Column(
                      children: [
                        Row(
                          children: [
                            rules,
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: FittedBox(
                                child: Text(
                                  'NEXUS',
                                  style: label(44).copyWith(letterSpacing: 3),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            rules,
                          ],
                        ),
                        const SizedBox(height: 16),
                        Status(session),
                        if (session.paired)
                          Dashboard(session)
                        else if (!loading)
                          Pairing(session, preview: widget.preview),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
