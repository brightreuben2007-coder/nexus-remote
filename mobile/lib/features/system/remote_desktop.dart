import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';

class RemoteDesktop extends StatefulWidget {
  const RemoteDesktop(this.session, {super.key});
  final Session session;
  @override
  State<RemoteDesktop> createState() => _RemoteDesktopState();
}

class _RemoteDesktopState extends State<RemoteDesktop>
    with WidgetsBindingObserver {
  static const channel = MethodChannel('nexus/desktop');
  bool? installed;
  String? notice;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> check() async {
    try {
      final available = await channel.invokeMethod<bool>('installed');
      if (mounted) setState(() => installed = available);
    } on MissingPluginException {
      return;
    } on PlatformException {
      if (mounted) setState(() => notice = 'Unable to check Windows App.');
    }
  }

  Future<void> launch() async {
    try {
      if (installed == false) {
        await channel.invokeMethod<bool>('store');
        return;
      }
      final result = await channel.invokeMethod<String>(
        'open',
        widget.session.connectedHost,
      );
      if (!mounted) return;
      setState(() {
        installed = result != 'missing';
        notice = result == 'home'
            ? 'Choose your saved PC or add it in Windows App.'
            : null;
      });
    } on PlatformException {
      if (mounted) {
        setState(() => notice = 'Open Microsoft Windows App from your phone.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.session.connectedHost;
    return Material(
      color: surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: outline),
      ),
      child: ExpansionTile(
        leading: Icon(Icons.desktop_windows_outlined, color: accent),
        title: Text('REMOTE DESKTOP', style: label(18)),
        subtitle: Text(
          'Command Prompt · PowerShell',
          style: body.copyWith(color: muted),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (host != null) SelectableText(host, style: readout),
          Text(
            host == null ? 'NEXUS is offline. Use a saved PC in Windows App.' : 'Sign in through Microsoft Windows App. Verify the PC identity before connecting.',
            style: body,
          ),
          const SizedBox(height: 10),
          KeyFace(
            primary: true,
            action: installed == null ? null : launch,
            child: Text(
              installed == false ? 'GET WINDOWS APP' : 'OPEN WINDOWS APP',
              style: label(18),
            ),
          ),
          const SizedBox(height: 12),
          Text('AFTER SIGN-IN', style: label(16).copyWith(color: accent)),
          Text(
            'Open Start on the remote desktop. Search for Command Prompt or Windows PowerShell and select Open. For an elevated session, choose Run as administrator and complete the Windows prompt.',
            style: body,
          ),
          if (notice != null) Text(notice!, style: body),
        ],
      ),
    );
  }
}
