import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accent.dart';

const background = Color(0xff161513),
    surface = Color(0xff22211e),
    well = Color(0xff0f0e0d),
    outline = Color(0xff56524a),
    ink = Color(0xffe6dcc8),
    muted = Color(0xff9a9386),
    lampOff = Color(0xff5a564f);
Color get accent => accentPreference.value.highlight;
Color get pressed => accentPreference.value.fill;
const radius = BorderRadius.all(Radius.circular(8));
const body = TextStyle(fontFamily: 'Plex', fontSize: 14, color: ink);
const readout = TextStyle(fontFamily: 'Plex', fontSize: 16, color: ink);
TextStyle label(double size) => TextStyle(
  fontFamily: 'Barlow',
  fontSize: size,
  letterSpacing: 1,
  color: ink,
  fontWeight: size >= 30 ? FontWeight.w700 : FontWeight.w600,
);
BoxDecoration frame([Color color = outline]) => BoxDecoration(
  borderRadius: radius,
  border: Border.all(color: color, width: 1.5),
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
