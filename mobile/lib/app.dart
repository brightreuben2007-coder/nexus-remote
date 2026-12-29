import 'package:flutter/material.dart';

import 'preloader.dart';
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

class _NexusState extends State<NexusApp> with WidgetsBindingObserver {
  bool selected = false;
  Future<void> restoreAppearance() async {
    try {
      final saved = await themeStore.read(key: 'appearance');
      if (mounted && !selected && saved != null) {
        appearance.value = ThemeMode.values.byName(saved);
      }
    } catch (_) {}
  }

  @override
  void didChangePlatformBrightness() {
    if (appearance.value == ThemeMode.system) refreshTheme();
  }

  late final session = widget.session ?? Session();
  bool loading = true;
  @override
  void initState() {
    super.initState();
    accentPreference.addListener(refreshTheme);
    appearance.addListener(refreshTheme);
    WidgetsBinding.instance.addObserver(this);
    loading = widget.session == null;
    if (loading) {
      accentPreference.load();
      restoreAppearance();
      session.restore().whenComplete(() {
        if (mounted) setState(() => loading = false);
      });
    }
  }

  void refreshTheme() => setState(() {});

  @override
  void dispose() {
    accentPreference.removeListener(refreshTheme);
    appearance.removeListener(refreshTheme);
    WidgetsBinding.instance.removeObserver(this);
    if (widget.session == null) session.dispose();
    super.dispose();
  }

  Widget get rules => Expanded(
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
      builder: widget.session == null && widget.preview == null
          ? (_, child) => LaunchSequence(child: child!)
          : null,
      debugShowCheckedModeBanner: false,
      title: 'NEXUS Remote',
      theme: ThemeData(
        brightness: lightMode ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: background,
        splashFactory: NoSplash.splashFactory,
        fontFamily: 'Plex',
        colorScheme: lightMode
            ? ColorScheme.light(
                primary: accent,
                surface: surface,
                onSurface: ink,
              )
            : ColorScheme.dark(primary: accent, surface: surface),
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
                        const SizedBox(height: 18),
                        Text('APPEARANCE', style: label(16)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (final mode in [
                              ThemeMode.light,
                              ThemeMode.dark,
                              ThemeMode.system,
                            ])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  child: KeyFace(
                                    key: ValueKey(mode),
                                    highlight: appearance.value == mode,
                                    action: () async {
                                      selected = true;
                                      appearance.value = mode;
                                      try {
                                        await themeStore.write(
                                          key: 'appearance',
                                          value: mode.name,
                                        );
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Could not save appearance',
                                                  ),
                                                ),
                                              );
                                        }
                                      }
                                    },
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        mode.name.toUpperCase(),
                                        style: label(16).copyWith(
                                          color: appearance.value == mode
                                              ? accent
                                              : ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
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
