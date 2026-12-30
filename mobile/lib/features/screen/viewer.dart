import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';
import 'zoom_surface.dart';

class ScreenViewer extends StatefulWidget {
  const ScreenViewer(this.session, {super.key});
  final Session session;
  @override
  State<ScreenViewer> createState() => _Viewer();
}

class _Viewer extends State<ScreenViewer> with WidgetsBindingObserver {
  late final link = widget.session.viewerLink;
  static const privacy = MethodChannel('nexus/viewer');
  final renderer = RTCVideoRenderer();
  final clock = Stopwatch()..start();
  RTCPeerConnection? pc;
  Timer? pulse, timeout;
  bool ended = false, requested = false, ready = false, sampling = false;
  int? first, delay;
  num? bufferedSeconds, emittedFrames;
  int bytes = 0, frames = 0, last = 0;
  int monitor = 0, height = 720, limit = 30;
  bool controls = false, editing = false;
  bool canListen = false, listening = false, audioBusy = false;
  bool canPoint = false, controlling = false, switching = false;
  String message = 'Connecting to display…';
  String metrics = '720p';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(check);
    unawaited(
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]),
    );
    unawaited(start());
  }

  void check() {
    if (widget.session.viewerLink != link) finish('Disconnected');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      finish('Sharing stopped while away');
    }
  }

  Future<void> start() async {
    final channel = link;
    if (channel == null) {
      finish('Connect to an updated NEXUS companion.');
      return;
    }
    try {
      timeout = Timer(
        const Duration(seconds: 18),
        () => finish('No video. Check the PC and network.'),
      );
      await privacy.invokeMethod<void>('protect', true);
      if (ended) return;
      // Set before the renderer initializes the shared Android WebRTC engine.
      await WebRTC.initialize(options: {'zeroPlayoutDelay': true});
      if (ended) return;
      await renderer.initialize();
      if (ended) {
        await renderer.dispose();
        return;
      }
      setState(() => ready = true);
      renderer.onFirstFrameRendered = () {
        if (ended || first != null) return;
        first = clock.elapsedMilliseconds;
        timeout?.cancel();
        setState(() => message = '');
      };
      requested = true;
      final offer = await channel.command('screen.start', {});
      if (ended) return;
      if (offer?['state'] != 'offer') {
        requested = false;
        finish(switch (offer?['state']) {
          'denied' =>
            'Select ${widget.session.device} under Paired Devices on the PC and choose Allow Screen Sharing.',
          'busy' => 'Another viewer is active.',
          _ => 'Could not start sharing. Check the PC.',
        });
        return;
      }
      canListen = offer?['audio'] == true;
      controls = offer?['controls'] == true;
      canPoint = offer?['pointer'] == true;
      final peer = await createPeerConnection({
        'iceServers': <dynamic>[],
        'sdpSemantics': 'unified-plan',
      });
      if (ended) {
        await peer.dispose();
        return;
      }
      pc = peer;
      final gathered = Completer<void>();
      peer.onIceGatheringState = (state) {
        if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
            !gathered.isCompleted) {
          gathered.complete();
        }
      };
      peer.onConnectionState = (state) {
        if ([
          RTCPeerConnectionState.RTCPeerConnectionStateFailed,
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected,
          RTCPeerConnectionState.RTCPeerConnectionStateClosed,
        ].contains(state)) {
          finish('Screen sharing ended');
        }
      };
      peer.onTrack = (event) {
        if (!ended && event.track.kind == 'video' && event.streams.isNotEmpty) {
          renderer.srcObject = event.streams.first;
        }
      };
      await peer.setRemoteDescription(
        RTCSessionDescription(offer!['sdp'] as String, 'offer'),
      );
      await peer.setLocalDescription(await peer.createAnswer());
      await gathered.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () {},
      );
      if (ended) return;
      final sdp = (await peer.getLocalDescription())?.sdp;
      if (sdp == null || utf8.encode(jsonEncode(sdp)).length > 65000 || ended) {
        finish('Video negotiation failed');
        return;
      }
      final reply = await channel.command('screen.answer', {'sdp': sdp});
      if (ended) return;
      if (reply?['state'] != 'live') {
        finish('Screen sharing ended');
        return;
      }
      pulse = Timer.periodic(const Duration(seconds: 1), (_) => sample());
    } catch (_) {
      finish('Video unavailable. Check the PC and try again.');
    }
  }

  Future<void> toggleAudio() async {
    if (ended || audioBusy || !canListen) return;
    setState(() => audioBusy = true);
    final wanted = !listening;
    final result = await link!.command('screen.audio', {'enabled': wanted});
    if (!mounted || ended) return;
    if (result?['audio'] != wanted) {
      finish('Audio change failed. Reopen SCREEN.');
      return;
    }
    setState(() {
      listening = wanted;
      audioBusy = false;
    });
  }

  Future<void> toggleControl() async {
    if (ended || editing || switching || first == null) return;
    final enable = !controlling;
    setState(() {
      switching = true;
      controlling = false;
    });
    final response = await link!.command('screen.pointer', {
      'op': enable ? 'enable' : 'disable',
    });
    if (!mounted || ended) return;
    setState(() {
      switching = false;
      controlling = enable && response?['state'] == 'control';
    });
    if (enable && !controlling) blocked();
  }

  void blocked() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Control unavailable. Check the desktop and reopen SCREEN.',
        ),
      ),
    );
  }

  void pointer(String op, Offset? point, int wheel) async {
    if (!controlling || ended) return;
    final result = await link!.command('screen.pointer', {
      'op': op,
      if (point != null) ...{'monitor': monitor, 'x': point.dx, 'y': point.dy},
      if (wheel != 0) 'dy': wheel,
    });
    if (!mounted || ended || !controlling) return;
    if (result == null || !{'control', 'ignored'}.contains(result['state'])) {
      setState(() => controlling = false);
      unawaited(link!.command('screen.pointer', {'op': 'disable'}));
      blocked();
    }
  }

  Future<void> settings() async {
    if (switching || controlling) return;
    if (ended || editing) return;
    editing = true;
    try {
      final listing = await link!.command('screen.list_monitors', {});
      if (!mounted || ended) return;
      final displays = listing?['monitors'] as List? ?? [];
      final fast = listing?['accelerated'] == true;
      var selected = monitor,
          resolution = height,
          rate = !fast && limit == 60 ? 30 : limit;
      final apply = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: surface,
        builder: (context) => StatefulBuilder(
          builder: (context, refresh) {
            Widget choices(
              String title,
              List<int> options,
              int value,
              String suffix,
              ValueChanged<int> change,
            ) => Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(width: 96, child: Text(title, style: label(18))),
                for (final option in options)
                  ChoiceChip(
                    selected: option == value,
                    selectedColor: accent,
                    showCheckmark: false,
                    label: Text(
                      '$option$suffix',
                      style: body.copyWith(
                        color: option == value ? background : ink,
                      ),
                    ),
                    onSelected: (_) => refresh(() => change(option)),
                  ),
              ],
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('SCREEN   /   VIEW', style: label(22)),
                      ),
                      IconButton(
                        tooltip: 'Close settings',
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.close, color: ink),
                      ),
                    ],
                  ),
                  choices('QUALITY', [540, 720, 1080], resolution, 'p', (v) {
                    resolution = v;
                    if (resolution > 720 && rate == 60) rate = 30;
                  }),
                  choices(
                    'FRAME LIMIT',
                    [15, 24, 30, if (fast && resolution <= 720) 60],
                    rate,
                    ' FPS',
                    (v) => rate = v,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: selected,
                          dropdownColor: surface,
                          style: body,
                          items: [
                            for (
                              int i = 0;
                              i < (displays.isEmpty ? 1 : displays.length);
                              i++
                            )
                              DropdownMenuItem(
                                value: i,
                                child: Text(
                                  displays.isEmpty
                                      ? 'Primary display'
                                      : '${i == 0 ? "Primary" : "Display ${i + 1}"}    ${displays[i][0]} × ${displays[i][1]}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              refresh(() => selected = v ?? selected),
                        ),
                      ),
                      const SizedBox(width: 18),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      );
      if (apply != true || !mounted || ended) return;
      final result = await link!.command('screen.configure', {
        'monitor': selected,
        'height': resolution,
        'fps': rate,
      });
      if (!mounted || ended) return;
      if (result?['state'] != 'live') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Display unavailable. Reopen SCREEN.')),
        );
        return;
      }
      setState(() {
        monitor = selected;
        height = resolution;
        limit = rate;
        metrics = '${height}p   /   $limit FPS LIMIT';
      });
    } finally {
      editing = false;
    }
  }

  Future<void> sample() async {
    if (ended || sampling) return;
    sampling = true;
    try {
      final sent = clock.elapsedMilliseconds;
      final status = await link!.command('screen.live', {});
      if (ended) return;
      if (status?['state'] != 'live') {
        finish('Screen sharing ended');
        return;
      }
      if (!mounted) return;
      if (listening &&
          !audioBusy &&
          status?['audio_failed'] == true &&
          status?['audio'] == false) {
        setState(() => listening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'PC playback unavailable. Check the Windows output device.',
            ),
          ),
        );
      }
      final now = clock.elapsedMilliseconds;
      final age = status?['age'];
      if (first != null && age is int) {
        final estimate = age + first! - ((sent + now) ~/ 2);
        if (estimate >= 0) delay ??= estimate;
      }
      final reports = await pc!.getStats();
      if (ended) return;
      for (final report in reports) {
        final v = report.values;
        if (report.type != 'inbound-rtp' || v['framesDecoded'] == null) {
          continue;
        }
        final b = (v['bytesReceived'] as num).toInt();
        final n = (v['framesDecoded'] as num).toInt();
        final total = v['jitterBufferDelay'];
        final count = v['jitterBufferEmittedCount'];
        int? bufferMs;
        if (total is num && count is num) {
          final previousTotal = bufferedSeconds;
          final previousCount = emittedFrames;
          if (previousTotal != null &&
              previousCount != null &&
              count > previousCount &&
              total >= previousTotal) {
            bufferMs =
                ((total - previousTotal) * 1000 / (count - previousCount))
                    .round();
          }
          bufferedSeconds = total;
          emittedFrames = count;
        }
        if (last > 0 && now > last) {
          final encoder = status?['accelerated'] == true ? 'QSV' : 'CPU';
          final timing = bufferMs == null
              ? 'FIRST ~${delay ?? "--"} ms'
              : 'BUFFER $bufferMs ms';
          final fps = ((n - frames) * 1000 / (now - last)).round();
          final mbps = ((b - bytes) * .008 / (now - last)).toStringAsFixed(2);
          setState(
            () => metrics =
                '$encoder  /  ${height}p  /  $fps FPS  /  $mbps Mbps  /  PC ${status?['cpu']}%  /  $timing',
          );
        }
        frames = n;
        bytes = b;
        last = now;
      }
    } catch (_) {
      finish('Viewer disconnected');
    } finally {
      sampling = false;
    }
  }

  void finish(String reason, {bool disposing = false}) {
    if (ended) return;
    ended = true;
    pulse?.cancel();
    timeout?.cancel();
    if (requested) unawaited(link!.command('screen.stop', {}));
    if (ready) {
      renderer.srcObject = null;
      unawaited(renderer.dispose());
    }
    final peer = pc;
    if (peer != null) unawaited(peer.dispose());
    if (!disposing && mounted) setState(() => message = reason);
  }

  @override
  void dispose() {
    widget.session.removeListener(check);
    WidgetsBinding.instance.removeObserver(this);
    finish('', disposing: true);
    unawaited(privacy.invokeMethod<void>('protect', false));
    unawaited(
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (ready && !ended)
                  ListenableBuilder(
                    listenable: renderer,
                    builder: (_, child) => ZoomSurface(
                      key: ValueKey(monitor),
                      aspect: renderer.videoHeight > 0
                          ? renderer.videoWidth / renderer.videoHeight
                          : 16 / 9,
                      settings: controls ? settings : null,
                      pointer: controlling ? pointer : null,
                      child: child!,
                    ),
                    child: RTCVideoView(
                      renderer,
                      objectFit:
                          RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                    ),
                  ),
                if (message.isNotEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: body.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ColoredBox(
            color: surface,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.arrow_back, color: ink),
                ),
                if (canPoint && !ended && first != null)
                  TextButton.icon(
                    onPressed: switching ? null : toggleControl,
                    style: TextButton.styleFrom(
                      foregroundColor: controlling ? background : ink,
                      backgroundColor: controlling ? accent : well,
                    ),
                    icon: Icon(
                      controlling ? Icons.touch_app : Icons.visibility_outlined,
                      size: 18,
                    ),
                    label: Text(
                      switching
                          ? '…'
                          : controlling
                          ? 'CONTROL'
                          : 'VIEW',
                    ),
                  ),
                if (!ended && canListen)
                  IconButton(
                    tooltip: listening ? 'Stop PC audio' : 'Play PC audio',
                    onPressed: first == null || audioBusy ? null : toggleAudio,
                    icon: Icon(
                      listening
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      color: listening ? accent : muted,
                    ),
                  ),
                if (!ended && widget.session.latency != null)
                  Tooltip(
                    message:
                        'Connection round trip: ${widget.session.latency} ms',
                    child: Icon(
                      widget.session.latency! < 60
                          ? Icons.signal_cellular_alt
                          : widget.session.latency! < 150
                          ? Icons.signal_cellular_alt_2_bar
                          : Icons.signal_cellular_alt_1_bar,
                      color: widget.session.latency! < 60
                          ? accent
                          : widget.session.latency! < 150
                          ? Colors.amber
                          : Colors.red,
                      size: 18,
                    ),
                  ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      ended ? 'SCREEN   /   OFF' : metrics,
                      style: body.copyWith(color: ink),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    ended ? 'HOME' : 'STOP',
                    style: label(18).copyWith(color: accent),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
