import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';
import 'controls.dart';
import 'paint.dart';
import 'profiles.dart';

class PadEditor extends StatefulWidget {
  final PadProfile initial;
  final Session session;
  final Future<bool> Function(PadProfile) save;
  final VoidCallback cancel;
  const PadEditor({
    super.key,
    required this.initial,
    required this.session,
    required this.save,
    required this.cancel,
  });
  @override
  State<PadEditor> createState() => _PadEditorState();
}

class _PadEditorState extends State<PadEditor> {
  late PadProfile draft = widget.initial.copy();
  String selected = 'a';
  String? warning;
  bool sizeMode = true, busy = false, top = false;
  bool compact = false;
  Offset? grab;
  final preview = Controls();

  void edit(Layout current, {Offset? center, double? scale, double? opacity}) {
    final z = current.zones[selected]!;
    final p = draft.placements[selected];
    final point = center ?? z.center;
    final next = Placement(
      point.dx / current.size.width,
      point.dy / current.size.height,
      scale ?? p?.scale ?? 1,
      opacity ?? p?.opacity ?? 1,
    );
    final candidate = draft.copy();
    if (current.fallback) candidate.placements.clear();
    candidate.placements[selected] = next;
    final layout = Layout(current.size, candidate);
    setState(() {
      if (layout.fallback) {
        warning = 'NO SPACE';
      } else {
        draft = candidate;
        warning = null;
      }
    });
  }

  Future<void> commit() async {
    setState(() => busy = true);
    final ok = await widget.save(draft);
    if (mounted && !ok) {
      setState(() {
        busy = false;
        warning = 'SAVE FAILED';
      });
    }
  }

  String get title =>
      const {
        'ls': 'L3',
        'rs': 'R3',
        'leftStick': 'LEFT STICK',
        'rightStick': 'RIGHT STICK',
        'dpad': 'D-PAD',
      }[selected] ??
      selected.toUpperCase();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final layout = Layout(box.biggest, draft);
      final current = layout.zones[selected]!;
      final placement = draft.placements[selected];
      final value = sizeMode
          ? placement?.scale ?? 1.0
          : placement?.opacity ?? 1.0;
      final width = math.min(310.0, box.maxWidth - 12);
      void pick(Offset pos) {
        final zone = layout.hit(pos);
        grab = null;
        if (zone == null) return;
        HapticFeedback.selectionClick();
        setState(() {
          selected = zone.key;
          grab = pos - zone.center;
          warning = null;
        });
      }

      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (e) => pick(e.localPosition),
            onPanUpdate: (e) {
              if (grab == null || busy) return;
              edit(Layout(box.biggest, draft), center: e.localPosition - grab!);
            },
            child: ColoredBox(
              color: background,
              child: CustomPaint(
                painter: PadPainter(layout, preview, widget.session),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: current.rect.inflate(2),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: current.round ? BoxShape.circle : BoxShape.rectangle,
                  border: Border.all(color: accent, width: 2),
                ),
              ),
            ),
          ),
          Align(
            alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
            child: Container(
              width: width,
              padding: const EdgeInsets.all(6),
              decoration: frame().copyWith(color: background),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => compact = !compact),
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              children: [
                                Icon(
                                  compact
                                      ? Icons.unfold_more
                                      : Icons.unfold_less,
                                  color: ink,
                                  size: 18,
                                  semanticLabel: compact
                                      ? 'Expand tools'
                                      : 'Collapse tools',
                                ),
                                Expanded(
                                  child: Text(
                                    warning ??
                                        (layout.fallback
                                            ? 'RESET TO FIT'
                                            : '$title   ${(value * 100).round()}%'),
                                    style: label(15),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      KeyFace(
                        action: () => setState(() => top = !top),
                        child: Icon(
                          top
                              ? Icons.vertical_align_bottom
                              : Icons.vertical_align_top,
                          color: ink,
                          semanticLabel: 'Move tools',
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 94,
                        child: KeyFace(
                          action: () => setState(() => sizeMode = !sizeMode),
                          child: FittedBox(
                            child: Text(
                              sizeMode ? 'SIZE' : 'OPACITY',
                              style: label(15),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!compact)
                    Slider(
                      value: value,
                      min: sizeMode ? .65 : .30,
                      max: sizeMode ? 1.6 : 1,
                      divisions: sizeMode ? 19 : 14,
                      activeColor: accent,
                      inactiveColor: outline,
                      onChanged: busy
                          ? null
                          : (v) => edit(
                              Layout(box.biggest, draft),
                              scale: sizeMode ? v : null,
                              opacity: sizeMode ? null : v,
                            ),
                    ),
                  if (!compact)
                    Row(
                      children: [
                        for (final item in <(String, VoidCallback)>[
                          ('CANCEL', widget.cancel),
                          (
                            'RESET',
                            () => setState(() {
                              draft.placements.clear();
                              warning = null;
                            }),
                          ),
                          ('SAVE', commit),
                        ])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: KeyFace(
                                highlight: item.$1 == 'SAVE',
                                action: busy ? null : item.$2,
                                child: FittedBox(
                                  child: Text(item.$1, style: label(16)),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class Tuning extends StatelessWidget {
  final Profiles profiles;
  final VoidCallback edit;
  final VoidCallback changed;
  final bool disabled;
  const Tuning(
    this.profiles, {
    super.key,
    required this.edit,
    required this.changed,
    required this.disabled,
  });

  Widget slider(
    String title,
    double value,
    double min,
    double max,
    ValueChanged<double> change,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: label(16))),
            Text('${(value * 100).round()}%', style: readout),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: ((max - min) * 100).round(),
          activeColor: accent,
          inactiveColor: outline,
          onChanged: disabled
              ? null
              : (v) {
                  change(v);
                  changed();
                },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = profiles.current;
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: KeyFace(
                    highlight: profiles.active == i,
                    action: disabled
                        ? null
                        : () {
                            profiles.active = i;
                            changed();
                          },
                    child: FittedBox(
                      child: Text('SLOT 0${i + 1}', style: label(16)),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        KeyFace(
          action: disabled ? null : edit,
          child: Text('EDIT LAYOUT', style: label(18)),
        ),
        const SizedBox(height: 12),
        slider('SENSITIVITY', p.sensitivity, .5, 2, (v) => p.sensitivity = v),
        slider('DEAD ZONE', p.deadZone, 0, .4, (v) => p.deadZone = v),
        slider('RUMBLE', p.rumble, 0, 1, (v) => p.rumble = v),
        KeyFace(
          action: disabled
              ? null
              : () {
                  profiles.slots[profiles.active] = PadProfile();
                  changed();
                },
          child: Text('RESET SLOT', style: label(16)),
        ),
      ],
    );
  }
}
