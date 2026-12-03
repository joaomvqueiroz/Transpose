import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Scalable wordmark: the lettering remains sharp at every screen density.
class TransponoWordmark extends StatelessWidget {
  const TransponoWordmark({super.key, this.fontSize = 24});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: -1, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 1100),
      curve: Curves.easeInOutCubic,
      builder: (context, glint, _) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(glint - 1.4, -0.7),
          end: Alignment(glint + 1.4, 0.7),
          colors: const [
            Color(0xFF77777E),
            Color(0xFFF7F7F8),
            Color(0xFF9E9EA4),
            Color(0xFFFFFFFF),
            Color(0xFF78787E),
          ],
          stops: const [0, .3, .52, .69, 1],
        ).createShader(bounds),
        child: Text(
          'Transpono',
          key: const Key('transponoWordmark'),
          maxLines: 1,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            letterSpacing: -.8,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// The Transpono chrome-bars symbol, drawn as vectors (sharp at any size).
class TransponoMark extends StatelessWidget {
  const TransponoMark({super.key, this.height = 120});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: height * 210 / 228,
    child: FittedBox(
      child: CustomPaint(
        painter: _ChromeBarsPainter(
          animation: const AlwaysStoppedAnimation<double>(0),
          reducedMotion: true,
        ),
        size: const Size(210, 228),
      ),
    ),
  );
}

/// A brief in-app launch screen, distinct from the launcher icon.
class TransponoLaunchGate extends StatefulWidget {
  const TransponoLaunchGate({
    super.key,
    required this.child,
    this.deferChild = false,
    this.revealWhen,
  });

  final Widget child;
  final bool deferChild;

  /// Keep the artwork visible while the first browser page prepares behind it.
  final ValueListenable<bool>? revealWhen;

  @override
  State<TransponoLaunchGate> createState() => _TransponoLaunchGateState();
}

class _TransponoLaunchGateState extends State<TransponoLaunchGate> {
  bool _visible = true;
  bool _mountedSplash = true;
  late bool _showChild;
  Timer? _homeTimer;
  Timer? _revealTimer;
  Timer? _maximumWaitTimer;
  bool _minimumElapsed = false;

  @override
  void initState() {
    super.initState();
    _showChild = !widget.deferChild;
    widget.revealWhen?.addListener(_tryReveal);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.deferChild) {
        _homeTimer = Timer(const Duration(milliseconds: 3300), () {
          if (!mounted) return;
          setState(() => _showChild = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _revealTimer = Timer(const Duration(milliseconds: 700), () {
              if (mounted) setState(() => _visible = false);
            });
          });
        });
        return;
      }
      _revealTimer = Timer(const Duration(milliseconds: 3000), () {
        _minimumElapsed = true;
        _tryReveal();
      });
      // A slow or blocked YouTube page must not trap the user on the splash.
      if (widget.revealWhen != null) {
        _maximumWaitTimer = Timer(const Duration(seconds: 10), () {
          if (mounted && _visible) setState(() => _visible = false);
        });
      }
    });
  }

  void _tryReveal() {
    if (!mounted ||
        !_minimumElapsed ||
        !_visible ||
        widget.revealWhen?.value == false) {
      return;
    }
    setState(() => _visible = false);
  }

  @override
  void dispose() {
    _homeTimer?.cancel();
    _revealTimer?.cancel();
    _maximumWaitTimer?.cancel();
    widget.revealWhen?.removeListener(_tryReveal);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Stack(
      children: [
        if (_showChild)
          widget.child
        else
          const ColoredBox(color: Color(0xFF080809), child: SizedBox.expand()),
        if (_mountedSplash)
          IgnorePointer(
            // Keep the player responsive while the brief visual reveal fades.
            ignoring:
                !_visible || (!widget.deferChild && widget.revealWhen == null),
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              onEnd: () {
                if (!_visible && mounted) {
                  setState(() => _mountedSplash = false);
                }
              },
              child: ColoredBox(
                color: const Color(0xFF080809),
                child: const TransponoLaunchArtwork(),
              ),
            ),
          ),
      ],
    );
  }
}

/// The opening artwork (assets/branding/transpono_abertura.jpg): the picture
/// stays still and only the loading bar moves. The bar was taken out of the
/// picture and is drawn here, at its place in the picture, filling up.
/// The splash needs no network fonts, scripts, or WebView to appear.
class TransponoLaunchArtwork extends StatefulWidget {
  const TransponoLaunchArtwork({super.key});

  @override
  State<TransponoLaunchArtwork> createState() => _TransponoLaunchArtworkState();
}

class _TransponoLaunchArtworkState extends State<TransponoLaunchArtwork>
    with SingleTickerProviderStateMixin {
  // About as long as the gate keeps the artwork up (3 s at least).
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  )..forward();

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion && _fill.isAnimating) _fill.value = 1;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            _LaunchBarPainter.asset,
            key: const Key('launchArtwork'),
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
          AnimatedBuilder(
            animation: _fill,
            builder: (context, _) => CustomPaint(
              key: const Key('launchProgress'),
              painter: _LaunchBarPainter(
                progress: Curves.easeInOutCubic.transform(_fill.value),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }
}

/// The loading bar, placed where it was in the picture (941 × 1672,
/// scaled like BoxFit.cover): a dark track with a glowing outline, filled
/// cyan to violet.
class _LaunchBarPainter extends CustomPainter {
  const _LaunchBarPainter({required this.progress});

  static const String asset = 'assets/branding/transpono_abertura.jpg';
  static const Size picture = Size(941, 1672);
  static const Rect bar = Rect.fromLTRB(216, 1127, 722, 1165);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = math.max(
      size.width / picture.width,
      size.height / picture.height,
    );
    final Offset origin = Offset(
      (size.width - picture.width * scale) / 2,
      (size.height - picture.height * scale) / 2,
    );
    final Rect track = Rect.fromLTRB(
      origin.dx + bar.left * scale,
      origin.dy + bar.top * scale,
      origin.dx + bar.right * scale,
      origin.dy + bar.bottom * scale,
    );
    final Radius round = Radius.circular(track.height / 2);
    final RRect trackShape = RRect.fromRectAndRadius(track, round);
    final Shader along = const LinearGradient(
      colors: [
        Color(0xFF09F1FD),
        Color(0xFF0096FE),
        Color(0xFF484FFC),
        Color(0xFF7137FE),
        Color(0xFF9B2BFF),
      ],
      stops: [0, .28, .5, .74, 1],
    ).createShader(track);

    // Track: dark inside, thin glowing outline.
    canvas.drawRRect(trackShape, Paint()..color = const Color(0xFF0E0158));
    canvas.drawRRect(
      trackShape,
      Paint()
        ..shader = along
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * scale
        ..maskFilter = MaskFilter.blur(BlurStyle.solid, 2 * scale),
    );

    final double width = track.width * progress.clamp(0.0, 1.0);
    if (width < track.height * .3) return;
    final RRect fillShape = RRect.fromRectAndRadius(
      Rect.fromLTWH(track.left, track.top, math.max(width, track.height), track.height),
      round,
    );
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(track.left - 20 * scale, track.top - 20 * scale,
        width + 40 * scale, track.height + 40 * scale));
    // Glow around the filled part.
    canvas.drawRRect(
      fillShape,
      Paint()
        ..shader = along
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * scale),
    );
    canvas.drawRRect(fillShape, Paint()..shader = along);
    // Light rim along the top and bottom, as in the picture.
    canvas.drawRRect(
      fillShape.deflate(1.2 * scale),
      Paint()
        ..color = const Color(0xA6E8F8FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * scale,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LaunchBarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _ChromeBarsPainter extends CustomPainter {
  _ChromeBarsPainter({required this.animation, required this.reducedMotion})
    : super(repaint: animation);

  final Animation<double> animation;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    const widths = [25.0, 28.0, 32.0, 28.0, 25.0];
    const heights = [78.0, 154.0, 228.0, 140.0, 68.0];
    var x = 8.0;
    for (var i = 0; i < widths.length; i++) {
      final pulse = reducedMotion
          ? 1.0
          : 1 + .035 * math.sin(animation.value * math.pi * 2 + i * 1.4);
      final height = heights[i] * pulse;
      final rect = Rect.fromCenter(
        center: Offset(x + widths[i] / 2, size.height / 2),
        width: widths[i],
        height: height,
      );
      final rrect = RRect.fromRectAndRadius(
        rect,
        Radius.circular(widths[i] / 2),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = const Color(0x55CBD5E1)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0, .19, .35, .5, .68, .85, 1],
            colors: [
              Color(0xFF7A828E),
              Color(0xFFE2E8F0),
              Colors.white,
              Color(0xFF94A3B8),
              Color(0xFFF8FAFC),
              Color(0xFF64748B),
              Color(0xFFCBD5E1),
            ],
          ).createShader(rect),
      );
      canvas.drawRRect(
        rrect.deflate(1),
        Paint()
          ..color = const Color(0x70FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      x += widths[i] + 14;
    }
  }

  @override
  bool shouldRepaint(covariant _ChromeBarsPainter oldDelegate) =>
      oldDelegate.reducedMotion != reducedMotion;
}
