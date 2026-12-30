import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/panel.dart';
import 'desktop_gestures.dart';

/// View gestures stay local. Only the opt-in control layer sends pointer events.
class ZoomSurface extends StatefulWidget {
  const ZoomSurface({
    super.key,
    required this.child,
    required this.aspect,
    this.settings,
    this.pointer,
  });
  final Widget child;
  final double aspect;
  final VoidCallback? settings;
  final PointerCommand? pointer;

  @override
  State<ZoomSurface> createState() => _ZoomSurfaceState();
}

class _ZoomSurfaceState extends State<ZoomSurface>
    with SingleTickerProviderStateMixin {
  double zoom = 1, startZoom = 1;
  Offset shift = Offset.zero, anchor = Offset.zero, tap = Offset.zero;
  bool expanded = false;
  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 210),
  );
  VoidCallback? step;

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  void cancel() {
    animation.stop();
    if (step != null) animation.removeListener(step!);
    step = null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final viewport = c.biggest;
      final center = viewport.center(Offset.zero);
      final aspect = widget.aspect > 0 ? widget.aspect : viewport.aspectRatio;
      final fitted = applyBoxFit(
        BoxFit.contain,
        Size(aspect, 1),
        viewport,
      ).destination;

      Offset bounded(Offset position, double scale) {
        final x = math.max(0.0, (fitted.width * scale - viewport.width) / 2);
        final y = math.max(0.0, (fitted.height * scale - viewport.height) / 2);
        return Offset(position.dx.clamp(-x, x), position.dy.clamp(-y, y));
      }

      void animate(double target, Offset end) {
        cancel();
        final from = zoom;
        final origin = bounded(shift, zoom);
        final destination = bounded(end, target);
        step = () {
          final t = Curves.easeOutCubic.transform(animation.value);
          setState(() {
            zoom = from + (target - from) * t;
            shift = bounded(Offset.lerp(origin, destination, t)!, zoom);
          });
        };
        animation.addListener(step!);
        animation.forward(from: 0);
      }

      void reset() => animate(1, Offset.zero);
      final visible = bounded(shift, zoom);
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTapDown: (d) => tap = d.localPosition,
              onDoubleTap: () {
                if (zoom > 1.01) {
                  reset();
                } else {
                  animate(3, (center - tap) * 3);
                }
              },
              onScaleStart: (d) {
                cancel();
                startZoom = zoom;
                anchor =
                    (d.localFocalPoint - center - bounded(shift, zoom)) / zoom;
              },
              onScaleUpdate: (d) {
                setState(() {
                  zoom = (startZoom * d.scale).clamp(1.0, 8.0);
                  shift = bounded(
                    d.localFocalPoint - center - anchor * zoom,
                    zoom,
                  );
                });
              },
              child: IgnorePointer(
                child: Transform.translate(
                  offset: visible,
                  child: Transform.scale(
                    key: const ValueKey('desktop-zoom'),
                    scale: zoom,
                    child: widget.child,
                  ),
                ),
              ),
            ),
            if (widget.pointer != null)
              DesktopGestures(
                image: Rect.fromCenter(
                  center: center + visible,
                  width: fitted.width * zoom,
                  height: fitted.height * zoom,
                ),
                send: widget.pointer!,
              ),
            if (widget.pointer == null)
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  elevation: 4,
                  color: surface.withValues(alpha: .95),
                  shape: StadiumBorder(side: BorderSide(color: outline)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (expanded) ...[
                        IconButton(
                          tooltip: 'Reset zoom',
                          onPressed: reset,
                          icon: Icon(Icons.fit_screen, color: ink),
                        ),
                        if (widget.settings != null)
                          IconButton(
                            tooltip: 'Stream settings',
                            onPressed: widget.settings,
                            icon: Icon(Icons.tune, color: ink),
                          ),
                      ],
                      TextButton(
                        onPressed: () => setState(() => expanded = !expanded),
                        style: TextButton.styleFrom(
                          foregroundColor: accent,
                          minimumSize: const Size(64, 48),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${zoom.toStringAsFixed(1)}×',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Icon(
                              expanded
                                  ? Icons.chevron_right
                                  : Icons.chevron_left,
                              size: 19,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
