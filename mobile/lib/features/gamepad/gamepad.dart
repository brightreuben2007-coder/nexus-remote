import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/panel.dart';
import '../../core/theme/accent.dart';
import '../../core/theme/accent_picker.dart';
import '../connection/session.dart';
import 'controls.dart';
import 'paint.dart';
import 'profiles.dart';
import 'editor.dart';
import 'picker.dart';

class Gamepad extends StatefulWidget {
  const Gamepad(this.session, {super.key, this.nowMicros});
  final int Function()? nowMicros;
  final Session session;
  @override
  State<Gamepad> createState() => _GamepadState();
}

class _GamepadState extends State<Gamepad>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const holdTime = Duration(milliseconds: 600);
  late final hold = AnimationController(vsync: this, duration: holdTime)
    ..addListener(() {
      if (mounted) setState(() {});
    });
  static const display = MethodChannel('nexus/display');
  final controls = Controls();
  Profiles profiles = Profiles();
  bool editing = false, tuning = false;
  String? storageError;
  Timer? writeTimer;
  bool motorActive = false;
  Future<void> writes = Future.value();

  bool loadingProfiles = true;

  Future<void> restoreProfiles() async {
    try {
      final loaded = await Profiles.load();
      if (!mounted) return;
      setState(() {
        profiles = loaded;
        controls.profile = profiles.current;
      });
    } catch (_) {
      if (mounted) setState(() => storageError = 'Profile storage unavailable');
    } finally {
      loadingProfiles = false;
      if (mounted && !paused) send();
    }
  }

  Future<bool> persist() async {
    writeTimer?.cancel();
    final action = writes.then((_) => profiles.save());
    writes = action.catchError((Object _) {});
    try {
      await action;
      if (mounted) setState(() => storageError = null);
      return true;
    } catch (_) {
      if (mounted) setState(() => storageError = 'Could not save profile');
      return false;
    }
  }

  void changed() {
    setState(() => controls.profile = profiles.current);
    writeTimer?.cancel();
    writeTimer = Timer(const Duration(milliseconds: 220), persist);
  }

  void rumble(int large, int small) {
    final power = paused || overlay || !online
        ? 0
        : (math.max(large, small) * controls.profile.rumble).round();
    if (power == 0 && !motorActive) return;
    motorActive = power > 0;
    display.invokeMethod<void>('rumble', power);
  }

  final sentPointers = <int>{};
  final released = <String, int>{};
  late final AnimationController rebound =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 80),
      )..addListener(() {
        if (mounted) {
          setState(
            () => released.removeWhere(
              (_, at) => clock.elapsedMilliseconds - at >= 80,
            ),
          );
        }
      });
  final pulses = <String, Timer>{};
  final clock = Stopwatch()..start();
  Timer? heartbeat, flush, menu;
  int last = -10000;
  bool paused = false, overlay = false;
  Size? previous;
  bool get online => widget.session.phase == Phase.connected;

  @override
  void initState() {
    super.initState();
    restoreProfiles();
    widget.session.onRumble = rumble;
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(connection);
    accentPreference.addListener(refreshTheme);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    display.invokeMethod<void>('awake', true);
  }

  Future<void> choosePad() async {
    if (loadingProfiles || paused || overlay || !online) return;
    release();
    final result = await showDialog<PadProfile>(
      context: context,
      builder: (_) => PadPicker(profiles.current.copy(), widget.session),
    );
    if (!mounted || result == null) return;
    profiles.slots[profiles.active] = result;
    setState(() => controls.profile = result);
    send();
    await persist();
  }

  void refreshTheme() => setState(() {});

  void connection() {
    if (!online) release();
    if (mounted) setState(() {});
  }

  void send() {
    if (!online || flush != null) return;
    final now = widget.nowMicros?.call() ?? clock.elapsedMicroseconds;
    final delay = 8334 - (now - last);
    if (delay > 0) {
      flush = Timer(Duration(milliseconds: (delay + 999) ~/ 1000), () {
        flush = null;
        send();
      });
      return;
    }
    last = now;
    sentPointers.addAll(controls.touches.keys);
    widget.session.sendPad(controls.snapshot);
    // A real update refreshes the watchdog too. Only repeat during silence.
    heartbeat?.cancel();
    if (controls.touches.isNotEmpty || controls.pulses.isNotEmpty) {
      heartbeat = Timer(const Duration(milliseconds: 75), send);
    }
  }

  void release() {
    heartbeat?.cancel();
    rumble(0, 0);
    menu?.cancel();
    hold.stop();
    flush?.cancel();
    flush = null;
    for (final timer in pulses.values) {
      timer.cancel();
    }
    pulses.clear();
    controls.reset();
    sentPointers.clear();
    released.clear();
    if (online) widget.session.sendPad(controls.snapshot);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    if (paused) release();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.session.onRumble = null;
    if (writeTimer?.isActive ?? false) unawaited(persist());
    widget.session.removeListener(connection);
    accentPreference.removeListener(refreshTheme);
    WidgetsBinding.instance.removeObserver(this);
    release();
    rebound.dispose();
    hold.dispose();
    display.invokeMethod<void>('awake', false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void down(PointerDownEvent e, Layout layout) {
    if (loadingProfiles || paused || overlay || !online) return;
    final zone = layout.hit(e.localPosition);
    if (zone == null ||
        !controls.down(e.pointer, zone, e.localPosition, e.timeStamp)) {
      return;
    }
    HapticFeedback.selectionClick();
    released.remove(zone.key);
    if (zone.key == 'menu') {
      hold.forward(from: 0);
      menu = Timer(holdTime, () {
        release();
        HapticFeedback.mediumImpact();
        setState(() => overlay = true);
      });
    }
    setState(() {});
    send();
  }

  void up(PointerUpEvent e) {
    final c = controls.touches.remove(e.pointer);
    if (c == null) return;
    final key = c.zone.key;
    // A down/up pair may fit between two network ticks during stick motion.
    if (!sentPointers.remove(e.pointer) &&
        !const {
          'lt',
          'rt',
          'menu',
          'leftStick',
          'rightStick',
          'dpad',
        }.contains(key)) {
      controls.pulses.add(key);
      pulses[key]?.cancel();
      pulses[key] = Timer(const Duration(milliseconds: 24), () {
        setState(() => controls.pulses.remove(key));
        send();
      });
    }
    released[key] = clock.elapsedMilliseconds;
    rebound.forward(from: 0);
    if (key == 'menu') {
      menu?.cancel();
      hold.stop();
    }
    if ((key == 'lt' || key == 'rt') &&
        !c.slid &&
        (e.timeStamp - c.started).inMilliseconds < 220) {
      controls.pulses.add(key);
      pulses[key]?.cancel();
      pulses[key] = Timer(const Duration(milliseconds: 55), () {
        setState(() => controls.pulses.remove(key));
        send();
      });
    }
    setState(() {});
    send();
  }

  Widget pauseMenu() => ColoredBox(
    color: background.withAlpha(240),
    child: Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('NEXUS', style: label(32)),
              const SizedBox(height: 12),
              KeyFace(
                primary: true,
                action: () => setState(() => overlay = false),
                child: Text('RESUME', style: label(20)),
              ),
              const SizedBox(height: 8),
              KeyFace(
                action: () => Navigator.pop(context),
                child: Text('EXIT PAD', style: label(20)),
              ),
              const SizedBox(height: 8),
              KeyFace(
                action: () => setState(() => tuning = !tuning),
                child: Text(
                  tuning ? 'CLOSE TUNING' : 'PROFILES & TUNING',
                  style: label(18),
                ),
              ),
              if (tuning)
                Tuning(
                  profiles,
                  edit: () => setState(() => editing = true),
                  changed: changed,
                  disabled: false,
                ),
              if (storageError != null) Text(storageError!, style: body),
              const SizedBox(height: 8),
              const AccentPicker(),
              const SizedBox(height: 8),
              Text(
                'RTT ${widget.session.meanLatency?.toStringAsFixed(1) ?? '--'} ms   JITTER ${widget.session.jitter?.toStringAsFixed(1) ?? '--'} ms',
                style: body,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final edges = MediaQuery.systemGestureInsetsOf(context);
    return Scaffold(
      body: SafeArea(
        minimum: EdgeInsets.only(
          left: math.max(4, edges.left),
          right: math.max(4, edges.right),
          bottom: math.max(4, edges.bottom),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            if (previous != null && previous != size) release();
            previous = size;
            if (size.width < 550 || size.height < 270) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Rotate your phone or expand the window.',
                      style: body,
                      textAlign: TextAlign.center,
                    ),
                    KeyFace(
                      action: () => Navigator.pop(context),
                      child: Text('EXIT PAD', style: label(20)),
                    ),
                  ],
                ),
              );
            }
            final layout = Layout(size, profiles.current);
            if (editing) {
              return PadEditor(
                initial: profiles.current,
                session: widget.session,
                cancel: () => setState(() => editing = false),
                save: (draft) async {
                  final old = profiles.current;
                  profiles.slots[profiles.active] = draft;
                  if (!await persist()) {
                    profiles.slots[profiles.active] = old;
                    return false;
                  }
                  if (mounted) {
                    setState(() {
                      controls.profile = draft;
                      editing = false;
                    });
                  }
                  return true;
                },
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => down(e, layout),
                  onPointerMove: (e) {
                    if (!controls.touches.containsKey(e.pointer)) return;
                    setState(() => controls.move(e.pointer, e.localPosition));
                    send();
                  },
                  onPointerUp: up,
                  onPointerCancel: (_) {
                    release();
                    setState(() {});
                  },
                  child: CustomPaint(
                    painter: PadPainter(
                      layout,
                      controls,
                      widget.session,
                      holdProgress: hold.value,
                      lift: {
                        for (final entry in released.entries)
                          entry.key:
                              (1 -
                                      (clock.elapsedMilliseconds -
                                              entry.value) /
                                          80)
                                  .clamp(0.0, 1.0),
                      },
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: layout.status,
                  child: Semantics(
                    button: true,
                    label: 'Choose controller',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: choosePad,
                    ),
                  ),
                ),
                if (!online)
                  ColoredBox(
                    color: background.withAlpha(235),
                    child: Center(
                      child: SizedBox(
                        width: 260,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.session.error == 'NO_DRIVER'
                                  ? 'CHECK PC DRIVER'
                                  : 'DISCONNECTED',
                              style: label(24),
                            ),
                            KeyFace(
                              action: () => Navigator.pop(context),
                              child: Text('EXIT PAD', style: label(20)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (overlay) pauseMenu(),
              ],
            );
          },
        ),
      ),
    );
  }
}
