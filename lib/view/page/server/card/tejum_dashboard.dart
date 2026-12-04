import 'package:material_ui/material_ui.dart';
import 'package:server_box/data/store/stores.dart';

const tejumAccents = [
  Color(0xFF2563EB),
  Color(0xFF7C3AED),
  Color(0xFF0891B2),
  Color(0xFFB45309),
  Color(0xFFDB2777),
  Color(0xFF475569),
];

Color tejumServerAccent(String id) {
  for (final value in Stores.setting.tejumServerColors.fetch()) {
    final split = value.lastIndexOf('|');
    if (split < 0 || value.substring(0, split) != id) continue;
    final index = int.tryParse(value.substring(split + 1));
    if (index != null && index >= 0 && index < tejumAccents.length) {
      return tejumAccents[index];
    }
  }
  return tejumAccents[id.codeUnits.fold<int>(
    0,
    (hash, unit) => (hash * 31 + unit) % tejumAccents.length,
  )];
}

double tejumDockWidth() => switch (Stores.setting.tejumDockSize.fetch()) {
  'small' => 40,
  'large' => 52,
  _ => 44,
};

class TejumTrend extends StatelessWidget {
  const TejumTrend({
    super.key,
    required this.samples,
    required this.times,
    required this.color,
  });
  final List<double?> samples;
  final List<int> times;
  final Color color;
  @override
  Widget build(BuildContext context) {
    if (samples.whereType<double>().where((v) => v.isFinite).length < 2 ||
        samples.length != times.length)
      return const SizedBox.shrink();
    return SizedBox(
      height: 16,
      width: double.infinity,
      child: CustomPaint(painter: _TrendPainter(samples, times, color)),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.samples, this.times, this.color);
  final List<double?> samples;
  final List<int> times;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (times.length < 2 || times.last <= times.first) return;
    final valid = samples.whereType<double>().where((v) => v.isFinite);
    if (valid.isEmpty) return;
    final low = valid.reduce((a, b) => a < b ? a : b);
    final high = valid.reduce((a, b) => a > b ? a : b);
    final path = Path();
    var connected = false;
    for (var i = 0; i < samples.length; i++) {
      final value = samples[i];
      if (value == null || !value.isFinite) {
        connected = false;
        continue;
      }
      final x =
          (times[i] - times.first) / (times.last - times.first) * size.width;
      final y = high == low
          ? size.height / 2
          : 1 + (high - value) / (high - low) * (size.height - 2);
      if (connected) {
        path.lineTo(x, y);
      } else {
        path.moveTo(x, y);
      }
      connected = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => true;
}
