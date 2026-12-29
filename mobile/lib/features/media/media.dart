import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme/panel.dart';
import '../connection/dashboard.dart';
import '../connection/session.dart';

class MediaScreen extends StatefulWidget {
  const MediaScreen(this.session, {super.key});
  final Session session;
  @override
  State<MediaScreen> createState() => _MediaState();
}

class _MediaState extends State<MediaScreen> with WidgetsBindingObserver {
  Timer? timer;
  bool active = true, polling = false, busy = false, failed = false;
  bool? playing, isMuted;
  int? volume;
  int? brightness;
  double? brightnessPreview;
  bool brightnessFailed = false;
  double? preview;
  String title = '', artist = '';
  String? encoded;
  Uint8List? art;
  int revision = 0;
  bool get online => active && widget.session.phase == Phase.connected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(connection);
    poll();
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.session.removeListener(connection);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    connection();
  }

  void connection() {
    if (!online) {
      revision++;
      timer?.cancel();
      timer = null;
      preview = null;
      playing = isMuted = null;
      volume = null;
      brightness = null;
      brightnessPreview = null;
      title = artist = '';
      encoded = null;
      art = null;
    } else if (timer == null && !polling) {
      poll();
    }
    setState(() {});
  }

  void schedule(int ms) {
    timer?.cancel();
    if (online) timer = Timer(Duration(milliseconds: ms), poll);
  }

  Future<void> poll() async {
    if (!mounted || !online || polling) return;
    if (busy) {
      schedule(400);
      return;
    }
    polling = true;
    final id = revision;
    final data = await widget.session.media('status');
    polling = false;
    if (!mounted || !online) return;
    if (id != revision) {
      schedule(350);
      return;
    }
    setState(() {
      failed = data == null;
      if (data == null) return;
      title = data['title'] as String? ?? '';
      artist = data['artist'] as String? ?? '';
      playing = data['playing'] as bool?;
      isMuted = data['muted'] as bool?;
      volume = (data['volume'] as int?)?.clamp(0, 100);
      brightness = (data['brightness'] as int?)?.clamp(0, 100);
      if (encoded != data['art']) {
        encoded = data['art'] as String?;
        try {
          art = encoded == null ? null : base64Decode(encoded!);
        } on FormatException {
          art = null;
        }
      }
    });
    schedule(2000);
  }

  Future<void> perform(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    if (busy || !online) return;
    final id = ++revision;
    setState(() => busy = true);
    final result = await widget.session.media(action, payload);
    if (!mounted) return;
    setState(() {
      busy = false;
      preview = null;
      if (id != revision) return;
      if (action == 'brightness') {
        brightnessPreview = null;
        brightnessFailed = result == null;
        if (result != null) {
          brightness = (result['brightness'] as int).clamp(0, 100);
        }
      } else {
        failed = result == null;
      }
      if (result?['volume'] != null) {
        volume = (result!['volume'] as int).clamp(0, 100);
        isMuted = result['muted'] as bool?;
      }
    });
    if (online) schedule(400);
  }

  Widget transport(
    String name,
    IconData icon,
    String op, {
    bool primary = false,
  }) => Expanded(
    flex: primary ? 5 : 3,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        label: name,
        child: KeyFace(
          action: online && !busy ? () => perform(op) : null,
          primary: primary,
          highlight: primary,
          child: SizedBox(
            height: primary ? 64 : 48,
            child: Icon(
              icon,
              size: primary ? 44 : 30,
              color: primary ? accent : ink,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final level = preview?.round() ?? volume;
    final light = brightnessPreview?.round() ?? brightness;
    final fallback = CustomPaint(
      painter: _Vinyl(accent, ink, well),
      child: const SizedBox.expand(),
    );
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 490),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('NEXUS  /  MEDIA', style: label(32)),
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
                const SizedBox(height: 20),
                Container(
                  decoration: frame().copyWith(color: surface),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: playing == true ? accent : muted,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              !online
                                  ? 'OFFLINE'
                                  : playing == null
                                  ? 'PC AUDIO'
                                  : playing!
                                  ? 'NOW PLAYING'
                                  : 'PAUSED',
                              style: label(16).copyWith(letterSpacing: 2),
                            ),
                          ),
                          Icon(Icons.graphic_eq, color: accent),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox.square(
                        dimension: (MediaQuery.sizeOf(context).height * .24)
                            .clamp(125.0, 210.0),
                        child: ClipRRect(
                          borderRadius: radius,
                          child: art == null
                              ? fallback
                              : Image.memory(
                                  art!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => fallback,
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        title.isNotEmpty
                            ? title
                            : playing == null
                            ? 'No active player'
                            : 'Track details unavailable',
                        style: label(25),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        artist.isNotEmpty ? artist : widget.session.pc,
                        style: body.copyWith(color: muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    transport(
                      'Previous',
                      Icons.skip_previous_rounded,
                      'previous',
                    ),
                    transport(
                      'Play or pause',
                      playing == null
                          ? Icons.play_arrow_rounded
                          : playing!
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      'play_pause',
                      primary: true,
                    ),
                    transport('Next', Icons.skip_next_rounded, 'next'),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isMuted == true ? 'MUTED' : 'VOLUME',
                        style: label(18),
                      ),
                    ),
                    Text(
                      level == null ? '—' : '$level%',
                      style: readout.copyWith(color: accent),
                    ),
                  ],
                ),
                Row(
                  children: [
                    SizedBox(
                      width: 60,
                      child: Semantics(
                        label: isMuted == true ? 'Unmute' : 'Mute',
                        child: KeyFace(
                          highlight: isMuted == true,
                          action: online && !busy && isMuted != null
                              ? () => perform('mute', {'muted': !isMuted!})
                              : null,
                          child: Icon(
                            isMuted == true
                                ? Icons.volume_off
                                : Icons.volume_up,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: (level ?? 0).toDouble(),
                        max: 100,
                        divisions: 100,
                        activeColor: accent,
                        onChanged: online && !busy && volume != null
                            ? (v) => setState(() => preview = v)
                            : null,
                        onChangeEnd: (v) =>
                            perform('volume', {'level': v.round()}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: Text('BRIGHTNESS', style: label(18))),
                    Text(
                      light == null ? '—' : '$light%',
                      style: readout.copyWith(color: accent),
                    ),
                  ],
                ),
                Row(
                  children: [
                    SizedBox(
                      width: 60,
                      child: Icon(Icons.brightness_6_outlined, color: ink),
                    ),
                    Expanded(
                      child: Slider(
                        key: const Key('pc-brightness'),
                        value: (light ?? 0).toDouble(),
                        max: 100,
                        divisions: 100,
                        activeColor: accent,
                        onChanged: online && !busy && brightness != null
                            ? (v) => setState(() => brightnessPreview = v)
                            : null,
                        onChangeEnd: (v) =>
                            perform('brightness', {'level': v.round()}),
                      ),
                    ),
                  ],
                ),
                if (online &&
                    (brightnessFailed || (brightness == null && !polling)))
                  Text(
                    'Brightness control unavailable for this display.',
                    style: body,
                  ),
                if (failed || online && volume == null && !polling)
                  Text(
                    'Check the PC audio device or media player.',
                    style: body,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Vinyl extends CustomPainter {
  _Vinyl(this.tint, this.foreground, this.base);
  final Color tint, foreground, base;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .48;
    canvas.drawCircle(center, radius, Paint()..color = base);
    final grooves = Paint()
      ..style = PaintingStyle.stroke
      ..color = foreground.withAlpha(44);
    for (var r = radius - 2; r > radius * .38; r -= 4) {
      canvas.drawCircle(center, r, grooves);
    }
    canvas.drawCircle(center, radius * .34, Paint()..color = tint);
    canvas.drawCircle(center, radius * .12, Paint()..color = base);
    canvas.drawCircle(center, radius * .045, Paint()..color = foreground);
  }

  @override
  bool shouldRepaint(_Vinyl old) => old.tint != tint || old.base != base;
}
