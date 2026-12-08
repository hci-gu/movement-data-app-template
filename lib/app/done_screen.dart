import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import '../ui/theme.dart';
import 'participant_actions.dart';

class DoneScreen extends StatelessWidget {
  const DoneScreen({super.key});
  @override
  Widget build(BuildContext context) => AppScaffold(
    title: 'Klart',
    noBackButton: true,
    trailing: const ParticipantMenu(),
    child: Stack(
      children: [
        AppScrollBody(
          centerContent: true,
          children: [
            const Icon(
              CupertinoIcons.check_mark_circled_solid,
              size: 72,
              color: AppTheme.ocean,
            ),
            const SizedBox(height: 24),
            const Text(
              'Allt är inskickat',
              textAlign: TextAlign.center,
              style: AppTheme.heroTitle,
            ),
            const SizedBox(height: 12),
            const Text(
              'Dina svar och din rörelsedata har tagits emot. Du kan läsa dina svar och ditt samtycke via checklistan.',
              textAlign: TextAlign.center,
              style: AppTheme.body,
            ),
            const SizedBox(height: 24),
            CupertinoButton.filled(
              onPressed: () => context.goNamed('home'),
              child: const Text('Visa checklistan'),
            ),
          ],
        ),
        if (!MediaQuery.disableAnimationsOf(context))
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1600),
                builder: (context, progress, _) => progress == 1
                    ? const SizedBox.shrink()
                    : CustomPaint(
                        key: const ValueKey('completion-confetti'),
                        painter: _ConfettiPainter(progress),
                      ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  _ConfettiPainter(this.progress);

  static const _colors = [
    AppTheme.ocean,
    AppTheme.ocean,
    AppTheme.accent,
    Color(0xFF816BB3),
    Color(0xFFE2AD38),
  ];
  static final _pieces = _makePieces();

  static List<
    ({double angle, double speed, double spin, double width, Color color})
  >
  _makePieces() {
    final random = math.Random(15);
    return List.generate(36, (index) {
      return (
        angle: math.pi * (1.05 + random.nextDouble() * .9),
        speed: .32 + random.nextDouble() * .43,
        spin: (random.nextDouble() - .5) * 22,
        width: 4 + random.nextDouble() * 4,
        color: _colors[index % _colors.length],
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final time = progress;
    final opacity = ((1 - time) * 3).clamp(0.0, 1.0);
    final paint = Paint();
    for (final piece in _pieces) {
      final distance = size.width * piece.speed * time;
      final x = size.width * .5 + math.cos(piece.angle) * distance;
      final y =
          size.height * (.36 + .7 * time * time) +
          math.sin(piece.angle) * distance;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(piece.angle + piece.spin * time);
      paint.color = piece.color.withValues(alpha: opacity);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: piece.width, height: 5),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
