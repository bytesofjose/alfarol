import 'package:flutter/material.dart';

class HuskyMascot extends StatelessWidget {
  const HuskyMascot({super.key, this.size = 64, this.happy = false});

  final double size;
  final bool happy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _HuskyPainter(happy: happy)),
    );
  }
}

class _HuskyPainter extends CustomPainter {
  _HuskyPainter({required this.happy});

  final bool happy;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final fur = Paint()..color = const Color(0xFF5B6B7A);
    final furDark = Paint()..color = const Color(0xFF3E4A56);
    final cream = Paint()..color = const Color(0xFFF4EFE6);
    final pink = Paint()..color = const Color(0xFFE8A0A0);
    final eyeBlue = Paint()..color = const Color(0xFF7FD4F2);
    final pupil = Paint()..color = const Color(0xFF10222E);
    final nose = Paint()..color = const Color(0xFF1A1A1A);

    Path circle(Offset c, double r) => Path()..addOval(Rect.fromCircle(center: c, radius: r));

    canvas.drawPath(circle(Offset(w * 0.5, w * 0.52), w * 0.46), fur);
    final earL = Path()
      ..moveTo(w * 0.08, w * 0.42)
      ..lineTo(w * 0.10, w * 0.04)
      ..lineTo(w * 0.36, w * 0.26)
      ..close();
    final earR = Path()
      ..moveTo(w * 0.92, w * 0.42)
      ..lineTo(w * 0.90, w * 0.04)
      ..lineTo(w * 0.64, w * 0.26)
      ..close();
    canvas.drawPath(earL, furDark);
    canvas.drawPath(earR, furDark);
    canvas.drawPath(circle(Offset(w * 0.5, w * 0.58), w * 0.34), cream);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.5, w * 0.66), width: w * 0.30, height: w * 0.24), cream);
    canvas.drawCircle(Offset(w * 0.35, w * 0.50), w * 0.075, eyeBlue);
    canvas.drawCircle(Offset(w * 0.65, w * 0.50), w * 0.075, eyeBlue);
    canvas.drawCircle(Offset(w * 0.35, w * 0.50), w * 0.032, pupil);
    canvas.drawCircle(Offset(w * 0.65, w * 0.50), w * 0.032, pupil);
    canvas.drawCircle(Offset(w * 0.33, w * 0.475), w * 0.012, cream);
    canvas.drawCircle(Offset(w * 0.63, w * 0.475), w * 0.012, cream);
    final noseRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, w * 0.62), width: w * 0.13, height: w * 0.09),
      Radius.circular(w * 0.03),
    );
    canvas.drawRRect(noseRect, nose);
    canvas.drawLine(Offset(w * 0.5, w * 0.665), Offset(w * 0.5, w * 0.71), nose..strokeWidth = w * 0.015);
    final mouth = Path();
    if (happy) {
      mouth.moveTo(w * 0.36, w * 0.70);
      mouth.quadraticBezierTo(w * 0.5, w * 0.82, w * 0.64, w * 0.70);
    } else {
      mouth.moveTo(w * 0.40, w * 0.73);
      mouth.quadraticBezierTo(w * 0.5, w * 0.77, w * 0.60, w * 0.73);
    }
    canvas.drawPath(mouth, Paint()..color = const Color(0xFF1A1A1A)..style = PaintingStyle.stroke..strokeWidth = w * 0.018..strokeCap = StrokeCap.round);
    canvas.drawCircle(Offset(w * 0.28, w * 0.62), w * 0.05, pink..style = PaintingStyle.fill);
    canvas.drawCircle(Offset(w * 0.72, w * 0.62), w * 0.05, pink);
  }

  @override
  bool shouldRepaint(covariant _HuskyPainter old) => old.happy != happy;
}
