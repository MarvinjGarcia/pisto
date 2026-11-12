import 'package:flutter/material.dart';

import '../categories/category.dart';

/// HSV controls retain the chosen hue even at zero saturation or brightness.
class AccountColorPicker extends StatefulWidget {
  const AccountColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
    this.enabled = true,
  });
  final String color;
  final ValueChanged<String> onChanged;
  final bool enabled;
  @override
  State<AccountColorPicker> createState() => _AccountColorPickerState();
}

class _AccountColorPickerState extends State<AccountColorPicker> {
  late HSVColor _value = HSVColor.fromColor(categoryColor(widget.color));
  String? _emitted;

  @override
  void didUpdateWidget(covariant AccountColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.color != oldWidget.color && widget.color != _emitted) {
      _value = HSVColor.fromColor(categoryColor(widget.color));
    }
  }

  void _change(HSVColor value) {
    setState(() => _value = value);
    final hex = value.toColor().toARGB32().toRadixString(16).substring(2);
    _emitted = '#$hex';
    widget.onChanged(_emitted!);
  }

  Widget _bar(
    String label,
    double value,
    List<Color> colors,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        SizedBox(
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 12,
                right: 12,
                child: Container(
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(colors: colors),
                  ),
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 12,
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  disabledActiveTrackColor: Colors.transparent,
                  disabledInactiveTrackColor: Colors.transparent,
                  thumbColor: widget.enabled ? Colors.white : Colors.grey,
                  overlayColor: Colors.white.withValues(alpha: .16),
                ),
                child: Semantics(
                  label: label,
                  child: Slider(
                    value: value,
                    label: label == 'Tono'
                        ? '${(value * 360).round()}°'
                        : '${(value * 100).round()} %',
                    onChanged: widget.enabled ? onChanged : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            'Color personalizado',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Text(
            widget.color.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
      const SizedBox(height: 12),
      _bar('Tono', _value.hue / 360, [
        for (var h = 0; h <= 360; h += 60)
          HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
      ], (v) => _change(_value.withHue(v * 360))),
      _bar('Saturación', _value.saturation, [
        _value.withSaturation(0).toColor(),
        _value.withSaturation(1).toColor(),
      ], (v) => _change(_value.withSaturation(v))),
      _bar('Brillo', _value.value, [
        Colors.black,
        _value.withValue(1).toColor(),
      ], (v) => _change(_value.withValue(v))),
    ],
  );
}
