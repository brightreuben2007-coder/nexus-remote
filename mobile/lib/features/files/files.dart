import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/panel.dart';
import '../connection/dashboard.dart';
import '../connection/session.dart';

const blockSize = 5632;
const maxFile = 16 * 1024 * 1024;
String digestFile(Uint8List bytes) => sha256.convert(bytes).toString();
bool safeFilename(String name) =>
    name.isNotEmpty &&
    name.length <= 150 &&
    name.trim() == name &&
    !name.endsWith('.') &&
    !RegExp(
      r'[<>:"/\\|?*\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2066-\u2069]',
    ).hasMatch(name) &&
    !RegExp(
      r'^(con|nul|prn|aux|com[1-9]|lpt[1-9]) *(\.|$)',
      caseSensitive: false,
    ).hasMatch(name);

class FilesScreen extends StatefulWidget {
  const FilesScreen(this.session, {super.key});
  final Session session;
  @override
  State<FilesScreen> createState() => _FilesState();
}

class _FilesState extends State<FilesScreen> {
  static const picker = MethodChannel('nexus/files');
  late final link = widget.session.fileLink;
  Timer? timer;
  int version = 0, done = 0;
  bool polling = false, busy = false, saving = false;
  Map<String, dynamic>? job;
  Uint8List? outgoing;
  String message = 'Ready to transfer';
  bool get online => link != null && widget.session.fileLink == link;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(connection);
    timer = Timer.periodic(const Duration(seconds: 1), (_) => poll());
    poll();
  }

  void connection() {
    if (!online && mounted) {
      timer?.cancel();
      reset('Reconnect and reopen FILES.');
    }
  }

  void reset(String text) {
    version++;
    setState(() {
      job = null;
      outgoing = null;
      busy = saving = false;
      done = 0;
      message = text;
    });
  }

  void cancel([String text = 'Cancelled']) {
    if (job != null && online) {
      unawaited(link!.command('files.cancel', {'id': job!['id']}));
    }
    reset(text);
  }

  @override
  void dispose() {
    version++;
    if (job != null && online && !saving) {
      unawaited(link!.command('files.cancel', {'id': job!['id']}));
    }
    timer?.cancel();
    widget.session.removeListener(connection);
    super.dispose();
  }

  Future<void> poll() async {
    if (!online || polling || busy) return;
    polling = true;
    final token = version;
    final data = await link!.command('files.poll', {});
    polling = false;
    if (!mounted || token != version || busy || data == null) return;
    if (data['state'] == 'idle') {
      if (job != null) reset('Transfer cancelled or expired');
      return;
    }
    if (data['toPhone'] == true && data['state'] == 'offered') {
      final name = data['name'];
      final size = data['size'];
      if (name is! String ||
          !safeFilename(name) ||
          size is! int ||
          size < 0 ||
          size > maxFile) {
        return;
      }
      setState(() {
        job = data;
        outgoing = null;
        message = 'Incoming from PC';
      });
    } else if (job != null &&
        data['id'] == job!['id'] &&
        outgoing != null &&
        data['state'] == 'active') {
      await transfer();
    }
  }

  Future<void> pick() async {
    final token = ++version;
    setState(() {
      busy = true;
      message = 'Choose a file';
    });
    try {
      final data = await picker.invokeMapMethod<String, dynamic>('pick');
      if (!mounted || token != version) return;
      if (data == null) {
        reset('Ready to transfer');
        return;
      }
      final bytes = data['bytes'] as Uint8List;
      final name = data['name'] as String;
      if (!safeFilename(name) || bytes.length > maxFile) {
        reset('Choose a shorter, standard filename and a file up to 16 MiB.');
        return;
      }
      final hash = await compute(digestFile, bytes);
      if (!mounted || token != version) return;
      final offer = await link!.command('files.offer', {
        'size': bytes.length,
        'name': name,
        'sha256': hash,
      });
      if (offer?['state'] != 'offered') {
        if (mounted && version == token) {
          reset('PC busy or offline. Try again.');
        }
        return;
      }
      if (!mounted || token != version) {
        await link!.command('files.cancel', {'id': offer!['id']});
        return;
      }
      setState(() {
        job = offer;
        outgoing = bytes;
        busy = false;
        message = 'Waiting for Windows to accept';
      });
    } catch (_) {
      if (mounted && token == version) {
        reset('Could not read file. Limit 16 MiB.');
      }
    }
  }

  Future<void> transfer() async {
    if (busy || job == null) return;
    final token = ++version;
    bool active() => mounted && token == version && online;
    final data = job!;
    final id = data['id'];
    final size = data['size'] as int;
    final source = outgoing;
    final received = source == null ? Uint8List(size) : null;
    setState(() {
      busy = true;
      message = source == null ? 'Receiving' : 'Sending';
    });
    try {
      if (received != null) {
        final ack = await link!.command('files.accept', {'id': id});
        if (ack?['state'] != 'active') throw const FormatException();
      }
      var offset = 0;
      final repaint = Stopwatch()..start();
      while (offset < size && active()) {
        final end = (offset + blockSize).clamp(0, size);
        final reply = await link!.command(
          source == null ? 'files.pull' : 'files.push',
          {
            'id': id,
            'offset': offset,
            if (source != null)
              'data': base64Encode(Uint8List.sublistView(source, offset, end)),
          },
        );
        if (!active()) return;
        if (reply?['state'] != 'active') throw const FormatException();
        if (received != null) {
          final block = base64Decode(reply!['data'] as String);
          if (block.length != end - offset) throw const FormatException();
          received.setRange(offset, end, block);
        }
        offset = end;
        if (repaint.elapsedMilliseconds > 100) {
          setState(() => done = offset);
          repaint.reset();
        }
        await Future<void>.delayed(const Duration(milliseconds: 6));
      }
      if (!active()) return;
      if (received != null) {
        if (await compute(digestFile, received) != data['sha256']) {
          throw const FormatException();
        }
        if (!active()) return;
        setState(() {
          saving = true;
          done = size;
          message = 'Choose where to save';
        });
        final saved = await picker.invokeMethod<bool>('save', {
          'name': data['name'],
          'bytes': received,
        });
        if (!active()) return;
        if (saved != true) {
          cancel();
          return;
        }
      }
      if (!active()) return;
      setState(() {
        saving = true;
        message = 'Confirming delivery';
      });
      final result = await link!.command('files.finish', {'id': id});
      if (!active()) return;
      if (result?['state'] != 'done') {
        reset(
          received == null
              ? 'PC could not save the file.'
              : 'Saved locally. PC confirmation unavailable.',
        );
        return;
      }
      reset('Transfer complete');
    } catch (_) {
      if (active()) {
        cancel('Transfer stopped. Check the destination and try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = job?['size'] as int? ?? 0;
    final incoming = job?['toPhone'] == true;
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Row(
                  children: [
                    Expanded(child: Text('NEXUS  /  FILES', style: label(30))),
                    IconButton(
                      tooltip: 'Home',
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.home_outlined, color: ink),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Status(widget.session),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border.all(color: outline),
                    borderRadius: radius,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        job == null
                            ? Icons.folder_open_rounded
                            : incoming
                            ? Icons.south_west_rounded
                            : Icons.north_east_rounded,
                        color: accent,
                        size: 44,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        !online ? 'Reconnect and reopen FILES' : message,
                        style: label(23),
                      ),
                      const SizedBox(height: 12),
                      if (job != null) ...[
                        Text(job!['name'] as String, style: body),
                        const SizedBox(height: 8),
                        Text('$done / $size bytes', style: readout),
                        const SizedBox(height: 14),
                        LinearProgressIndicator(
                          value: size == 0 ? 0 : done / size,
                          color: accent,
                          backgroundColor: well,
                        ),
                      ] else
                        Text(
                          'One file up to 16 MiB. To receive, choose this phone in Paired Devices on Windows and click Send File.',
                          style: body,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (job == null || incoming && !busy)
                  KeyFace(
                    primary: true,
                    action: online && !busy
                        ? (incoming ? transfer : pick)
                        : null,
                    child: Text(
                      incoming ? 'ACCEPT FILE' : 'SEND FILE',
                      style: label(22),
                    ),
                  ),
                if (job != null && !saving)
                  TextButton(
                    onPressed: cancel,
                    child: Text(
                      incoming && !busy ? 'DECLINE' : 'CANCEL',
                      style: label(19),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
