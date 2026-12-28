import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';

class Pairing extends StatefulWidget {
  const Pairing(this.session, {super.key, this.preview});
  final Session session;
  final Widget? preview;
  @override
  State<Pairing> createState() => _PairingState();
}

class _PairingState extends State<Pairing> {
  bool manual = false;
  String? lastScan;
  final fields = List.generate(
    4,
    (i) => TextEditingController(text: i == 1 ? '48761' : ''),
  );
  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  void submit() {
    FocusScope.of(context).unfocus();
    String clean(int i) =>
        fields[i].text.toLowerCase().replaceAll(RegExp(r'[:\s-]'), '');
    widget.session.scan(
      jsonEncode({
        'ips': [fields[0].text.trim()],
        'port': int.tryParse(fields[1].text),
        'pin': clean(2),
        'code': clean(3),
      }),
    );
    fields[3].clear();
  }

  Widget camera() {
    final session = widget.session;
    final scan =
        widget.preview ??
        MobileScanner(
          onDetect: (capture) {
            for (final item in capture.barcodes) {
              if (mounted &&
                  item.rawValue != null &&
                  item.rawValue != lastScan) {
                lastScan = item.rawValue;
                session.scan(item.rawValue!);
                break;
              }
            }
          },
          errorBuilder: (_, error) => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Camera unavailable. Allow camera access in Android Settings or enter the details manually.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        foregroundDecoration: frame(ink),
        decoration: const BoxDecoration(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: well,
              child: session.phase == Phase.connecting
                  ? const Center(child: Text('CONNECTING'))
                  : session.error != null
                  ? Center(
                      child: KeyFace(
                        action: () => setState(() {
                          lastScan = null;
                          session.error = null;
                        }),
                        child: Text('SCAN AGAIN', style: label(20)),
                      ),
                    )
                  : scan,
            ),
            IgnorePointer(child: CustomPaint(painter: _Corners())),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final busy = session.phase == Phase.connecting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text('PAIR YOUR PC', style: label(36), textAlign: TextAlign.center),
        const Center(
          child: SizedBox(
            width: 100,
            child: Divider(color: accent, thickness: 2),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          manual
              ? 'Copy these values from your PC'
              : 'Scan the code shown on your computer',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        if (!manual)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: camera(),
          )
        else ...[
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: fields[i],
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
                obscureText: i == 3,
                maxLines: i == 2 ? 3 : 1,
                style: body,
                keyboardType: i == 1
                    ? TextInputType.number
                    : TextInputType.text,
                decoration: InputDecoration(
                  labelText: const [
                    'PRIVATE IPv4',
                    'PORT',
                    'SHA-256 FINGERPRINT',
                    'ONE-TIME CODE',
                  ][i],
                  labelStyle: body.copyWith(color: muted),
                  border: const OutlineInputBorder(),
                  focusedBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
            ),
          KeyFace(
            primary: true,
            action: busy ? null : submit,
            child: Text('PAIR', style: label(20)),
          ),
        ],
        if (session.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(switch (session.error) {
              'PIN' => 'Certificate mismatch. Verify the PC fingerprint before pairing again.',
              'EXPIRED' =>
                'Code expired or used. Request a new code on the PC.',
              'INVALID_CODE' => 'Code rejected. Check the code on your PC.',
              'REVOKED' || 'UNAUTHORIZED' =>
                'Device access ended. Pair again with a new code.',
              'OFFLINE' => 'PC unreachable. Check the same private Wi-Fi and the PC agent.',
              'STORAGE' =>
                'Secure storage unavailable. Unlock the phone and retry.',
              _ => 'Invalid details. Check the address, port, fingerprint and code.',
            }, style: body.copyWith(color: accent)),
          ),
        const SizedBox(height: 24),
        KeyFace(
          primary: true,
          action: busy
              ? null
              : () {
                  session.error = null;
                  setState(() => manual = !manual);
                },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  manual ? 'SCAN QR CODE' : 'ENTER MANUALLY',
                  style: label(20),
                ),
              ),
              const Icon(Icons.chevron_right, color: ink),
            ],
          ),
        ),
      ],
    );
  }
}

class _Corners extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    for (final x in [-1, 1]) {
      for (final y in [-1, 1]) {
        final a = x == 1 ? 20.0 : size.width - 20;
        final b = y == 1 ? 20.0 : size.height - 20;
        canvas.drawPath(
          Path()
            ..moveTo(a + 28 * x, b)
            ..lineTo(a, b)
            ..lineTo(a, b + 28 * y),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Corners oldDelegate) => false;
}
