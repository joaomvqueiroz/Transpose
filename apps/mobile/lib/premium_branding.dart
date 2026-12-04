import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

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
        _homeTimer = Timer(
          transponoLaunchLength + const Duration(milliseconds: 300),
          () {
            if (!mounted) return;
            setState(() => _showChild = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _revealTimer = Timer(const Duration(milliseconds: 700), () {
                if (mounted) setState(() => _visible = false);
              });
            });
          },
        );
        return;
      }
      _revealTimer = Timer(transponoLaunchLength, () {
        _minimumElapsed = true;
        _tryReveal();
      });
      // A slow or blocked YouTube page must not trap the user on the splash.
      if (widget.revealWhen != null) {
        _maximumWaitTimer = Timer(
          transponoLaunchLength + const Duration(seconds: 4),
          () {
            if (mounted && _visible) setState(() => _visible = false);
          },
        );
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

/// How long the opening video lasts: the splash stays up at least this long,
/// so the video reaches the choice screen it ends on.
const Duration transponoLaunchLength = Duration(milliseconds: 10800);

/// The opening video (assets/branding/transpono_abertura.mp4, 10.8 s,
/// without sound). Both branding videos are 1080×2340, an iPhone's shape:
/// 1080×1920 artwork with its top and bottom edges drawn out, so covering
/// the screen never crops the wordmark at the sides. It ends on the choice screen ("Onde queres ouvir?"),
/// whose looping background is [TransponoChoiceBackdrop], so the reveal
/// reads as one continuous shot. Its first frame (transpono_abertura.jpg)
/// shows until the video starts, and stays if the video cannot play or
/// motion is reduced. The splash needs no network fonts, scripts, or WebView.
class TransponoLaunchArtwork extends StatelessWidget {
  const TransponoLaunchArtwork({super.key});

  static const String video = 'assets/branding/transpono_abertura.mp4';
  static const String poster = 'assets/branding/transpono_abertura.jpg';

  @override
  Widget build(BuildContext context) => const TransponoBrandVideo(
    video: video,
    poster: poster,
    posterKey: Key('launchArtwork'),
    videoKey: Key('launchVideo'),
  );
}

/// The choice screen's background: the character, the wordmark and
/// "Onde queres ouvir?" over a slow glow, looping without sound (transpono_fundo_opcoes.mp4, 6 s).
class TransponoChoiceBackdrop extends StatelessWidget {
  const TransponoChoiceBackdrop({super.key, this.fit = BoxFit.cover});

  static const String video = 'assets/branding/transpono_fundo_opcoes.mp4';
  static const String poster = 'assets/branding/transpono_fundo_opcoes.jpg';

  /// The video's own size, used to line the choices up under the wordmark.
  static const Size size = Size(1080, 2340);

  /// Where, as a fraction of the video's height, the choices may start:
  /// just under the "Onde queres ouvir?" the video draws.
  static const double choicesTop = .3820;

  final BoxFit fit;

  @override
  Widget build(BuildContext context) => TransponoBrandVideo(
    video: video,
    poster: poster,
    looping: true,
    fit: fit,
    posterKey: const Key('choiceBackdrop'),
    videoKey: const Key('choiceBackdropVideo'),
  );
}

/// A full-bleed branding video without sound, top-aligned. Its poster (the
/// first frame) shows until playback starts, and stays when the video cannot
/// play (tests, an old device) or motion is reduced.
class TransponoBrandVideo extends StatefulWidget {
  const TransponoBrandVideo({
    super.key,
    required this.video,
    required this.poster,
    this.looping = false,
    this.fit = BoxFit.cover,
    this.posterKey,
    this.videoKey,
  });

  final String video;
  final String poster;
  final bool looping;
  final BoxFit fit;
  final Key? posterKey;
  final Key? videoKey;

  @override
  State<TransponoBrandVideo> createState() => _TransponoBrandVideoState();
}

class _TransponoBrandVideoState extends State<TransponoBrandVideo> {
  VideoPlayerController? _video;
  bool _playing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_video != null || MediaQuery.disableAnimationsOf(context)) return;
    // mixWithOthers: opening the app does not stop music already playing
    // in another app.
    final video = VideoPlayerController.asset(
      widget.video,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = video;
    unawaited(_start(video));
  }

  Future<void> _start(VideoPlayerController video) async {
    try {
      await video.initialize();
      await video.setVolume(0);
      await video.setLooping(widget.looping);
      if (!mounted) return;
      await video.play();
      if (mounted) setState(() => _playing = true);
    } on Object {
      // No video: the first frame stays.
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? video = _video;
    return ColoredBox(
      color: const Color(0xFF03030C),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            widget.poster,
            key: widget.posterKey,
            fit: widget.fit,
            alignment: Alignment.topCenter,
            gaplessPlayback: true,
          ),
          if (video != null && _playing)
            FittedBox(
              key: widget.videoKey,
              fit: widget.fit,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: video.value.size.width,
                height: video.value.size.height,
                child: VideoPlayer(video),
              ),
            ),
        ],
      ),
    );
  }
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
