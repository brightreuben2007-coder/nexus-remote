import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accent.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final appearance = ValueNotifier(ThemeMode.system);
bool get lightMode =>
    appearance.value == ThemeMode.light ||
    (appearance.value == ThemeMode.system &&
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.light);
const themeStore = FlutterSecureStorage();
Color get background => Color(lightMode ? 0xfff4f1eb : 0xff161513);
Color get surface => Color(lightMode ? 0xfffffdf8 : 0xff22211e);
Color get well => Color(lightMode ? 0xffe9e5dd : 0xff0f0e0d);
Color get outline => Color(lightMode ? 0xff878177 : 0xff56524a);
Color get ink => Color(lightMode ? 0xff231f1a : 0xffe6dcc8);
Color get muted => Color(lightMode ? 0xff605b53 : 0xff9a9386);
Color get lampOff => Color(lightMode ? 0xff777269 : 0xff5a564f);
Color get accent => visibleAccent(accentPreference.value.highlight);
Color visibleAccent(Color raw) {
  if (!lightMode) return raw;
  var shade = HSLColor.fromColor(raw);
  while (shade.toColor().computeLuminance() > .12) {
    shade = shade.withLightness((shade.lightness - .04).clamp(0, 1));
  }
  return shade.toColor();
}

Color get pressed => visibleFill(accentPreference.value);
Color visibleFill(AccentPair pair) =>
    lightMode ? Color.lerp(surface, pair.highlight, .42)! : pair.fill;
const radius = BorderRadius.all(Radius.circular(8));
TextStyle get body => TextStyle(fontFamily: 'Plex', fontSize: 14, color: ink);
TextStyle get readout =>
    TextStyle(fontFamily: 'Plex', fontSize: 16, color: ink);
TextStyle label(double size) => TextStyle(
  fontFamily: 'Barlow',
  fontSize: size,
  letterSpacing: 1,
  color: ink,
  fontWeight: size >= 30 ? FontWeight.w700 : FontWeight.w600,
);
BoxDecoration frame([Color? color]) => BoxDecoration(
  borderRadius: radius,
  border: Border.all(color: color ?? outline, width: 1.5),
);

class KeyFace extends StatefulWidget {
  const KeyFace({
    super.key,
    required this.child,
    this.action,
    this.primary = false,
    this.highlight = false,
  });
  final Widget child;
  final VoidCallback? action;
  final bool primary, highlight;
  @override
  State<KeyFace> createState() => _KeyFaceState();
}

class _KeyFaceState extends State<KeyFace> {
  bool down = false;
  void change(bool value) {
    if (value == down || widget.action == null) return;
    if (value) HapticFeedback.selectionClick();
    setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.action != null;
    final shape = widget.primary
        ? const BeveledRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          )
        : const RoundedRectangleBorder(borderRadius: radius);
    return Semantics(
      button: true,
      enabled: active,
      child: Opacity(
        opacity: active ? 1 : 0.4,
        child: Listener(
          onPointerDown: (_) => change(true),
          onPointerUp: (_) => change(false),
          onPointerCancel: (_) => change(false),
          child: GestureDetector(
            onTap: widget.action,
            behavior: HitTestBehavior.opaque,
            child: DecoratedBox(
              decoration: ShapeDecoration(shape: shape, color: well),
              child: AnimatedPadding(
                duration: Duration(milliseconds: down ? 0 : 80),
                padding: EdgeInsets.only(
                  top: down ? 2 : 0,
                  bottom: down ? 1 : 3,
                ),
                child: Container(
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 48,
                  ),
                  decoration: ShapeDecoration(
                    color: down ? pressed : surface,
                    shape: shape.copyWith(
                      side: BorderSide(
                        width: 1.5,
                        color: down || widget.highlight ? accent : outline,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 4,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
