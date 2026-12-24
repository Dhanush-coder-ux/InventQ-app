import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// Static curved forest-green hero header for InventQ Sign In & Create Account.
/// Uses only existing [AppColors] tokens with subtle retail geometric motifs.
class AuthCurvedHero extends StatelessWidget {
  final bool compact;

  const AuthCurvedHero({
    super.key,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final height = (compact ? 148.0 : 210.0) + topPad;
    final logoHeight = compact ? 40.0 : 52.0;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Secondary soft sage back-wave for layered depth
          ClipPath(
            clipper: const _AuthWaveClipper(waveOffset: 10, depth: 26),
            child: ColoredBox(
              color: AppColors.primaryLight.withValues(alpha: 0.45),
            ),
          ),

          // Primary curved forest-green gradient surface
          ClipPath(
            clipper: const _AuthWaveClipper(waveOffset: 0, depth: 30),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.primaryDarker,
                    AppColors.primaryDark,
                    AppColors.primary,
                  ],
                  stops: [0.0, 0.45, 1.0],
                ),
              ),
              child: CustomPaint(
                painter: _RetailMotifPainter(compact: compact),
              ),
            ),
          ),

          // Hairline gold accent curve along the bottom wave contour
          IgnorePointer(
            child: CustomPaint(
              painter: const _WaveGoldAccentPainter(depth: 30),
            ),
          ),

          // Centered InventQ logo
          Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              topPad + (compact ? 10 : 18),
              24,
              compact ? 38 : 48,
            ),
            child: Center(
              child: SizedBox(
                height: logoHeight,
                child: Image.asset(
                  'assets/images/logo/inventQ.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthWaveClipper extends CustomClipper<Path> {
  final double waveOffset;
  final double depth;

  const _AuthWaveClipper({required this.waveOffset, required this.depth});

  @override
  Path getClip(Size size) {
    final h = size.height;
    final w = size.width;
    final path = Path()..lineTo(0, h - depth - waveOffset * 0.4);
    path.cubicTo(
      w * 0.24,
      h - waveOffset * 0.2,
      w * 0.48,
      h - depth * 1.45,
      w * 0.74,
      h - depth * 0.65,
    );
    path.cubicTo(
      w * 0.87,
      h - depth * 0.25,
      w * 0.95,
      h - depth * 0.55,
      w,
      h - depth * 0.9,
    );
    path
      ..lineTo(w, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant _AuthWaveClipper oldClipper) {
    return oldClipper.waveOffset != waveOffset || oldClipper.depth != depth;
  }
}

class _WaveGoldAccentPainter extends CustomPainter {
  final double depth;

  const _WaveGoldAccentPainter({required this.depth});

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final w = size.width;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        colors: [
          AppColors.accentGoldLight.withValues(alpha: 0.0),
          AppColors.accentGoldLight.withValues(alpha: 0.48),
          AppColors.ringGreen.withValues(alpha: 0.35),
          AppColors.accentGoldLight.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, h - depth * 2, w, depth * 2));

    final path = Path()..moveTo(0, h - depth);
    path.cubicTo(
      w * 0.24,
      h,
      w * 0.48,
      h - depth * 1.45,
      w * 0.74,
      h - depth * 0.65,
    );
    path.cubicTo(
      w * 0.87,
      h - depth * 0.25,
      w * 0.95,
      h - depth * 0.55,
      w,
      h - depth * 0.9,
    );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WaveGoldAccentPainter oldDelegate) =>
      oldDelegate.depth != depth;
}

class _RetailMotifPainter extends CustomPainter {
  final bool compact;

  const _RetailMotifPainter({required this.compact});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final orbPaint = Paint()..style = PaintingStyle.fill;
    orbPaint.color = AppColors.ringGreen.withValues(alpha: 0.09);
    canvas.drawCircle(Offset(w * 0.14, h * 0.32), compact ? 42 : 58, orbPaint);
    orbPaint.color = AppColors.accentGoldLight.withValues(alpha: 0.09);
    canvas.drawCircle(Offset(w * 0.88, h * 0.26), compact ? 38 : 52, orbPaint);

    final dotPaint = Paint()
      ..color = AppColors.primaryLight.withValues(alpha: 0.10);
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 4; col++) {
        canvas.drawCircle(
          Offset(18 + col * 10.0, h * 0.18 + row * 10.0),
          1.4,
          dotPaint,
        );
      }
    }

    if (compact) return;

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = AppColors.primaryLight.withValues(alpha: 0.20);
    final goldStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = AppColors.accentGoldLight.withValues(alpha: 0.34);

    // Left minimal receipt card
    canvas.save();
    canvas.translate(w * 0.10, h * 0.56);
    canvas.rotate(-0.14);
    final receiptRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-18, -22, 36, 44),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      receiptRect,
      Paint()..color = AppColors.surface.withValues(alpha: 0.07),
    );
    canvas.drawRRect(receiptRect, stroke);
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(
        Offset(-11, -10.0 + i * 7.5),
        Offset(i == 2 ? 2 : 11, -10.0 + i * 7.5),
        i == 0 ? goldStroke : stroke,
      );
    }
    canvas.drawLine(const Offset(-11, 13), const Offset(11, 13), goldStroke);
    canvas.restore();

    // Right minimal bar chart tile
    canvas.save();
    canvas.translate(w * 0.89, h * 0.54);
    canvas.rotate(0.12);
    final chartRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-20, -18, 40, 36),
      const Radius.circular(7),
    );
    canvas.drawRRect(
      chartRect,
      Paint()..color = AppColors.surface.withValues(alpha: 0.07),
    );
    canvas.drawRRect(chartRect, stroke);
    final barPaint = Paint()
      ..color = AppColors.ringGreen.withValues(alpha: 0.32);
    final goldBar = Paint()
      ..color = AppColors.accentGoldLight.withValues(alpha: 0.50);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, 1, 5, 11),
        const Radius.circular(1.5),
      ),
      barPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-3, -5, 5, 17),
        const Radius.circular(1.5),
      ),
      barPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6, -10, 5, 22),
        const Radius.circular(1.5),
      ),
      goldBar,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RetailMotifPainter oldDelegate) =>
      oldDelegate.compact != compact;
}
