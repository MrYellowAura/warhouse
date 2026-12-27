import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'asset_image.dart';

const _values = [25000, 5000, 1000, 500, 100, 25, 5, 1];

const _colors = {
  25000: Color(0xFFD9A441),
  5000: Color(0xFF7A4B2A),
  1000: Color(0xFFE0C36A),
  500: Color(0xFF6B4C9A),
  100: Color(0xFF22292D),
  25: Color(0xFF2E7A47),
  5: Color(0xFFB3324A),
  1: Color(0xFFE9E2D2),
};

/// The chips a dealer would put out for [amount], largest first, at most
/// [limit] of them.
List<int> chipsFor(int amount, {int limit = 5}) {
  final out = <int>[];
  var rest = amount;
  for (final v in _values) {
    while (rest >= v && out.length < limit) {
      out.add(v);
      rest -= v;
    }
  }
  return out;
}

/// A small pile of chips for [amount]. The most valuable chip lies on top, so
/// that a bigger bet also looks bigger.
class ChipPile extends StatelessWidget {
  const ChipPile(this.amount, {super.key, required this.size, this.limit = 5});

  final int amount;

  /// Width of one chip.
  final double size;
  final int limit;

  static double _heightOf(double size) => size * 112 / 160;

  @override
  Widget build(BuildContext context) {
    final chips = chipsFor(amount, limit: limit).reversed.toList();
    final step = size * 14 / 160;
    final height = _heightOf(size) + step * (chips.length - 1).clamp(0, limit);
    return SizedBox(
      width: size,
      height: height,
      child: Stack(
        children: [
          for (final (i, value) in chips.indexed)
            Positioned(
              bottom: i * step,
              child: AssetPicture(
                'assets/chips/tilt_$value.webp',
                width: size,
                height: _heightOf(size),
                fallback: _DrawnChip(_colors[value]!),
              ),
            ),
        ],
      ),
    );
  }
}

class _DrawnChip extends StatelessWidget {
  const _DrawnChip(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    decoration: ShapeDecoration(
      color: color,
      shape: OvalBorder(
        side: BorderSide(color: Brand.ivory.withValues(alpha: 0.8), width: 1.5),
      ),
    ),
  );
}
