import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';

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
  int bytes = 0, frames = 0, last = 0;
  String message = 'Connecting to display…';
  String metrics = '720p  /  VIEW ONLY';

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
        if (last > 0 && now > last) {
          final fps = ((n - frames) * 1000 / (now - last)).round();
          final mbps = ((b - bytes) * .008 / (now - last)).toStringAsFixed(2);
          setState(
            () => metrics =
                '$fps FPS   /   $mbps Mbps   /   PC ${status?['cpu']}%   /   FIRST ~${delay ?? '–'} ms',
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
                  RTCVideoView(
                    renderer,
                    objectFit:
                        RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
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
