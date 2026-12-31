import 'package:flutter/material.dart';

import '../../core/theme/panel.dart';
import '../../core/theme/accent_picker.dart';
import '../gamepad/gamepad.dart';
import '../touchpad/touchpad.dart';
import '../keyboard/keys.dart';
import '../media/media.dart';
import '../system/system.dart';
import '../launcher/apps.dart';
import '../screen/viewer.dart';
import '../files/files.dart';
import 'session.dart';

class Status extends StatefulWidget {
  final Session session;
  const Status(this.session, {super.key});
  @override
  State<Status> createState() => _StatusState();
}

class _StatusState extends State<Status> with SingleTickerProviderStateMixin {
  late final blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
    lowerBound: 0.25,
    upperBound: 1,
  );
  @override
  void dispose() {
    blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final connecting = s.phase == Phase.connecting;
    final connected = s.phase == Phase.connected;
    if (connecting && !blink.isAnimating) blink.repeat(reverse: true);
    if (!connecting && blink.isAnimating) blink.stop();
    final name = switch (s.phase) {
      Phase.unpaired => 'NOT PAIRED',
      Phase.connected => s.pc,
      Phase.connecting => 'CONNECTING',
      Phase.lost => 'DISCONNECTED',
    };
    return GestureDetector(
      onTap: s.phase == Phase.lost ? s.retry : null,
      child: Container(
        decoration: frame(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            FadeTransition(
              opacity: connecting ? blink : const AlwaysStoppedAnimation(1),
              child: CircleAvatar(
                radius: 6,
                backgroundColor: connected || connecting ? accent : lampOff,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: readout,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (s.paired) ...[
              Container(
                width: 1.5,
                height: 20,
                color: outline,
                margin: const EdgeInsets.symmetric(horizontal: 12),
              ),
              Text(
                s.latency == null ? '--' : '${s.latency} ms',
                style: readout,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class Dashboard extends StatelessWidget {
  const Dashboard(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) {
    const modes = {
      'TOUCH': Icons.touch_app,
      'KEYS': Icons.keyboard,
      'MEDIA': Icons.play_arrow,
      'SYSTEM': Icons.settings,
      'APPS': Icons.apps,
      'SCREEN': Icons.monitor_outlined,
      'FILES': Icons.folder_open_rounded,
    };
    return Column(
      children: [
        const SizedBox(height: 24),
        KeyFace(
          primary: true,
          highlight: true,
          action: session.phase == Phase.connected
              ? () => Navigator.of(context).push(
                  PageRouteBuilder<void>(
                    pageBuilder: (_, _, _) => Gamepad(session),
                    transitionDuration: Duration.zero,
                    reverseTransitionDuration: Duration.zero,
                  ),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              children: [
                Icon(Icons.sports_esports, size: 128, color: ink),
                Text('PAD', style: label(36)),
                SizedBox(
                  width: 72,
                  child: Divider(thickness: 3, color: accent),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, c) {
            final count =
                (c.maxWidth /
                        (64 * MediaQuery.textScalerOf(context).scale(14) / 14))
                    .floor()
                    .clamp(1, 3);
            return Wrap(
              spacing: 4,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final mode in modes.entries)
                  SizedBox(
                    width: (c.maxWidth - 4 * (count - 1)) / count,
                    child: KeyFace(
                      action:
                          const {
                                'TOUCH',
                                'KEYS',
                                'MEDIA',
                                'SYSTEM',
                                'APPS',
                                'SCREEN',
                                'FILES',
                              }.contains(mode.key) &&
                              (session.phase == Phase.connected ||
                                  (mode.key == 'SYSTEM' && session.paired))
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => switch (mode.key) {
                                  'KEYS' => KeysScreen(session),
                                  'MEDIA' => MediaScreen(session),
                                  'SYSTEM' => SystemScreen(session),
                                  'APPS' => AppsScreen(session),
                                  'SCREEN' => ScreenViewer(session),
                                  'FILES' => FilesScreen(session),
                                  _ => Touchpad(session),
                                },
                              ),
                            )
                          : null,
                      child: Column(
                        children: [
                          Icon(mode.value, color: ink, size: 28),
                          const SizedBox(height: 8),
                          Text(
                            mode.key,
                            style: label(14),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Meters(session, compact: true),
        const AccentPicker(),
        const SizedBox(height: 12),
        Text(session.device, style: body.copyWith(color: muted)),
        if (session.phase == Phase.lost) ...[
          const Text('Tap DISCONNECTED to retry.'),
          KeyFace(
            action: () => session.forget(),
            child: Text('PAIR AGAIN', style: label(20)),
          ),
        ],
      ],
    );
  }
}
