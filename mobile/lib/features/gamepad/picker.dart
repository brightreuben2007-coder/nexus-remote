import 'package:flutter/material.dart';

import '../../core/theme/panel.dart';
import '../connection/session.dart';
import 'controls.dart';
import 'paint.dart';
import 'profiles.dart';

class PadPicker extends StatefulWidget {
  const PadPicker(this.draft, this.session, {super.key});
  final PadProfile draft;
  final Session session;
  @override
  State<PadPicker> createState() => _PadPickerState();
}

class _PadPickerState extends State<PadPicker> {
  @override
  Widget build(BuildContext context) {
    final pad = widget.draft;
    final model = pad.model;
    const size = Size(780, 360);
    return Dialog(
      backgroundColor: background,
      insetPadding: const EdgeInsets.all(10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: outline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800, maxHeight: 420),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: ListView(
                padding: const EdgeInsets.all(4),
                children: [
                  for (final item in PadModel.values)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                      ),
                      selected: item == model,
                      selectedTileColor: accent.withAlpha(32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      title: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          item.title.toUpperCase(),
                          style: label(18)
                              .copyWith(color: item == model ? accent : ink),
                        ),
                      ),
                      trailing: item == model
                          ? Icon(Icons.check, color: accent, size: 18)
                          : null,
                      onTap: () => setState(() {
                        pad.model = item;
                        if (!item.native) pad.compatibility = true;
                      }),
                    ),
                ],
              ),
            ),
            VerticalDivider(width: 1, color: outline),
            Expanded(
              flex: 8,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Expanded(
                      child: FittedBox(
                        child: CustomPaint(
                          size: size,
                          painter: PadPainter(
                            Layout(size, pad),
                            Controls()..profile = pad,
                            widget.session,
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'WINDOWS COMPATIBILITY',
                            style: label(17),
                          ),
                        ),
                        Switch(
                          activeThumbColor: accent,
                          value: pad.compatibility,
                          onChanged: model.native
                              ? (value) =>
                                    setState(() => pad.compatibility = value)
                              : null,
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        pad.compatibility
                            ? 'Windows sees Xbox 360'
                            : 'VIIPER  /  ${model.title}${model.sony ? "" : "  /  No rumble"}',
                        style: readout.copyWith(fontSize: 12, color: muted),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text('CANCEL', style: label(17)),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                          ),
                          onPressed: () => Navigator.pop(context, pad),
                          child: Text(
                            'APPLY',
                            style: label(17).copyWith(
                              color: accent.computeLuminance() > .179
                                  ? Colors.black
                                  : Colors.white,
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
        ),
      ),
    );
  }
}
