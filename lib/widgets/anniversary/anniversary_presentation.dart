import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';

import '../../models/anniversary_moment.dart';
import '../../utils/anniversary_progress.dart';

class AnniversaryPalette {
  final Color background;
  final Color paper;
  final Color ink;
  final Color accent;
  final Color olive;

  const AnniversaryPalette({
    this.background = const Color(0xFFF6F1E9),
    this.paper = const Color(0xFFFFFCF7),
    this.ink = const Color(0xFF342B27),
    this.accent = const Color(0xFF92583F),
    this.olive = const Color(0xFF58634B),
  });
}

class AnniversaryPresentation extends StatefulWidget {
  final DateTime startDate;
  final List<AnniversaryMoment> moments;
  final AnniversaryPalette palette;
  final String? musicUrl;
  final DateTime? now;

  const AnniversaryPresentation({
    super.key,
    required this.startDate,
    required this.moments,
    this.palette = const AnniversaryPalette(),
    this.musicUrl,
    this.now,
  });

  @override
  State<AnniversaryPresentation> createState() =>
      _AnniversaryPresentationState();
}

class _AnniversaryPresentationState extends State<AnniversaryPresentation>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _pages = PageController();
  final _albumKey = GlobalKey();
  Timer? _clock;
  int _index = 0;

  AnniversaryPalette get _palette => widget.palette;
  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  void didUpdateWidget(AnniversaryPresentation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moments != widget.moments) {
      _index = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(0);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _scroll.dispose();
    _pages.dispose();
    super.dispose();
  }

  Widget _entrance(Widget child) {
    if (_reduceMotion) return child;
    return child
        .animate()
        .fadeIn(duration: 650.ms)
        .scale(
          begin: const Offset(0.96, 0.96),
          end: const Offset(1, 1),
          duration: 650.ms,
          curve: Curves.easeOutCubic,
        );
  }

  void _openAlbum() {
    final albumContext = _albumKey.currentContext;
    if (albumContext == null) return;
    Scrollable.ensureVisible(
      albumContext,
      duration: _reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
    );
  }

  void _move(int delta) {
    if (_reduceMotion) {
      _pages.jumpToPage(_index + delta);
      return;
    }
    _pages.animateToPage(
      _index + delta,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
  }

  Text _eyebrow(String text, {Color? color}) => Text(
    text.toUpperCase(),
    textAlign: TextAlign.center,
    style: TextStyle(
      color: color ?? _palette.accent,
      fontSize: 11,
      letterSpacing: 2.4,
      fontWeight: FontWeight.w600,
    ),
  );

  Text _heading(String text, {double size = 38, Color? color}) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontFamily: 'Georgia',
      fontFamilyFallback: const ['Times New Roman', 'serif'],
      fontSize: size,
      height: 1.15,
      color: color ?? _palette.ink,
      fontWeight: FontWeight.w400,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final progress = AnniversaryProgress(
      startDate: widget.startDate,
      now: widget.now ?? DateTime.now(),
    );
    final photos = widget.moments.where((m) => m.imageUrl.isNotEmpty).toList();
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final musicUrl = widget.musicUrl;
    final random = Random();
    int randomPhoto = random.nextInt(photos.length);
    return Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(
          context,
        ).textTheme.apply(bodyColor: _palette.ink, displayColor: _palette.ink),
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hero(
              progress,
              photos.isEmpty ? '' : photos.elementAt(randomPhoto).imageUrl,
              wide,
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 48 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 64),
                      _eyebrow('Cada etapa merece celebrarse'),
                      const SizedBox(height: 18),
                      _heading('Todo lo que hemos vivido,\ntodo lo que viene.'),
                      const SizedBox(height: 18),
                      Text(
                        progress.isAnnualAnniversary
                            ? 'Hoy celebramos ${progress.label}. Un nuevo capítulo para seguir descubriéndonos.'
                            : progress.isMonthlyAnniversary
                            ? 'Hoy cumplimos ${progress.label}. Los pequeños aniversarios también son nuestros.'
                            : '${progress.label}. Cada día suma algo que solo tú y yo entendemos.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, height: 1.7),
                      ),
                      if (musicUrl != null && musicUrl.trim().isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Center(
                          child: _MusicButton(
                            key: ValueKey(musicUrl),
                            url: musicUrl,
                            color: _palette.accent,
                          ),
                        ),
                      ],
                      const SizedBox(height: 64),
                      _album(wide),
                      const SizedBox(height: 64),
                      _eyebrow('Nuestra historia, hasta hoy'),
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 24,
                        runSpacing: 24,
                        children: [
                          _stat('${progress.daysTogether}', 'días compartidos'),
                          _stat('${progress.completedMonths}', 'meses juntos'),
                          _stat('${photos.length}', 'fotos para volver'),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        progress.isAnnualAnniversary
                            ? '¡Feliz aniversario!'
                            : progress.isMonthlyAnniversary
                            ? '¡Feliz mes juntos!'
                            : 'Faltan ${progress.daysToNextMilestone} días para ${progress.today.isBefore(progress.start) ? 'comenzar' : 'nuestro próximo mes juntos'}.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _palette.olive),
                      ),
                      const SizedBox(height: 64),
                      Container(
                        padding: EdgeInsets.all(wide ? 48 : 24),
                        decoration: BoxDecoration(
                          color: _palette.paper,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: _palette.accent.withValues(alpha: 0.18),
                          ),
                        ),
                        child: Column(
                          children: [
                            _eyebrow('Para ti, en cada versión de nosotros'),
                            const SizedBox(height: 24),
                            _heading('Mi lugar es contigo.', size: 32),
                            const SizedBox(height: 20),
                            const Text(
                              'Me quedo con nuestras conversaciones, con los planes que cambiaron y con los que todavía soñamos. '
                              'Me quedo con lo que aprendemos al caminar juntos, incluso cuando el camino se complica.\n\n'
                              'Que nunca nos falten las ganas de cuidarnos, de volver a intentarlo y de hacer espacio para una aventura más.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16, height: 1.8),
                            ),
                            const SizedBox(height: 24),
                            Icon(
                              Icons.favorite_rounded,
                              color: _palette.accent,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 56),
                      _heading('Nos quedan muchas\npáginas por escribir.'),
                      const SizedBox(height: 24),
                      Center(
                        child: TextButton.icon(
                          onPressed: _openAlbum,
                          style: TextButton.styleFrom(
                            foregroundColor: _palette.accent,
                          ),
                          icon: const Icon(Icons.photo_album_outlined),
                          label: const Text('Volver a nuestros momentos'),
                        ),
                      ),
                      const SizedBox(height: 48),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero(AnniversaryProgress progress, String image, bool wide) {
    return ClipRect(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _scroll,
              child: _MomentPhoto(url: image, palette: _palette),
              builder: (context, child) => Transform.scale(
                scale: _reduceMotion ? 1 : 1.2,
                child: Transform.translate(
                  offset: Offset(
                    0,
                    _reduceMotion || !_scroll.hasClients
                        ? 0
                        : (_scroll.offset * 0.12).clamp(0.0, 40.0).toDouble(),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.28),
                    Colors.black.withValues(alpha: 0.72),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: wide ? 100 : 64,
            ),
            child: _entrance(
              Column(
                children: [
                  _eyebrow('Tú y yo / Nuestro universo', color: Colors.white),
                  const SizedBox(height: 64),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: Colors.white38),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      child: Text(
                        progress.label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _heading(
                    'Qué bonito\nhacer vida contigo.',
                    size: wide ? 72 : 46,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Un momento a la vez. Una historia muy nuestra.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 48),
                  IconButton(
                    tooltip: 'Descubrir nuestros momentos',
                    onPressed: _openAlbum,
                    icon: const Icon(Icons.south_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _album(bool wide) {
    return Column(
      key: _albumKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _eyebrow('01 / El álbum que sigue creciendo'),
        const SizedBox(height: 16),
        _heading('Hay días que se quedan.'),
        const SizedBox(height: 12),
        const Text(
          'Desliza o usa las flechas para recorrer nuestros recuerdos.',
          textAlign: TextAlign.center,
          style: TextStyle(height: 1.6),
        ),
        const SizedBox(height: 28),
        if (widget.moments.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            color: _palette.paper,
            child: const Column(
              children: [
                Icon(Icons.add_photo_alternate_outlined, size: 48),
                SizedBox(height: 16),
                Text(
                  'Aquí comienza nuestro álbum.\nAgrega recuerdos en el calendario y aparecerán en esta presentación.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.6),
                ),
              ],
            ),
          )
        else ...[
          SizedBox(
            height: wide ? 470 : 620,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: PageView.builder(
                controller: _pages,
                itemCount: widget.moments.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) {
                  final moment = widget.moments[index];
                  return AnimatedBuilder(
                    animation: _pages,
                    builder: (context, _) {
                      final page =
                          _pages.hasClients &&
                              _pages.position.hasContentDimensions
                          ? (_pages.page ?? _index.toDouble())
                          : _index.toDouble();
                      final delta = (page - index).clamp(-1.0, 1.0).toDouble();
                      final distance = delta.abs();
                      return Opacity(
                        opacity: _reduceMotion ? 1 : 1 - distance * 0.45,
                        child: Transform.scale(
                          scale: _reduceMotion ? 1 : 1 - distance * 0.05,
                          child: _moment(moment, wide, delta),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Momento anterior',
                onPressed: _index > 0 ? () => _move(-1) : null,
                icon: const Icon(Icons.west_rounded),
              ),
              const SizedBox(width: 16),
              Flexible(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    '${_index + 1} / ${widget.moments.length}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              IconButton(
                tooltip: 'Siguiente momento',
                onPressed: _index < widget.moments.length - 1
                    ? () => _move(1)
                    : null,
                icon: const Icon(Icons.east_rounded),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _moment(AnniversaryMoment moment, bool wide, double delta) {
    final image = ClipRect(
      child: Transform.translate(
        offset: Offset(_reduceMotion ? 0 : delta * 28, 0),
        child: Transform.scale(
          scale: _reduceMotion ? 1 : 1.16,
          child: _MomentPhoto(url: moment.imageUrl, palette: _palette),
        ),
      ),
    );
    final details = Padding(
      padding: EdgeInsets.all(wide ? 32 : 24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(moment.emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 16),
            Text(
              DateFormat('dd / MM / yyyy').format(moment.date),
              style: TextStyle(
                color: _palette.accent,
                fontSize: 12,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              moment.title,
              style: TextStyle(
                fontFamily: 'Georgia',
                fontSize: wide ? 32 : 27,
                height: 1.2,
                color: _palette.ink,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              moment.description,
              style: const TextStyle(fontSize: 16, height: 1.7),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _palette.paper,
        borderRadius: BorderRadius.circular(16),
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 6, child: image),
                Expanded(flex: 5, child: details),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: image),
                Expanded(child: details),
              ],
            ),
    );
  }

  Widget _stat(String value, String label) => SizedBox(
    width: 220,
    child: Column(
      children: [
        _heading(value, size: 46),
        const SizedBox(height: 8),
        Text(label, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _MomentPhoto extends StatelessWidget {
  final String url;
  final AnniversaryPalette palette;

  const _MomentPhoto({required this.url, required this.palette});

  Widget _placeholder({bool failed = false}) => ColoredBox(
    color: palette.olive,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failed ? Icons.broken_image_outlined : Icons.favorite_outline,
              size: 42,
              color: Colors.white70,
            ),
            if (failed) ...[
              const SizedBox(height: 12),
              const Text(
                'No se pudo cargar la foto',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return _placeholder();
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      excludeFromSemantics: true,
      frameBuilder: (context, child, frame, synchronouslyLoaded) =>
          frame != null || synchronouslyLoaded ? child : _placeholder(),
      errorBuilder: (context, error, stackTrace) => _placeholder(failed: true),
    );
  }
}

class _MusicButton extends StatefulWidget {
  final String url;
  final Color color;

  const _MusicButton({super.key, required this.url, required this.color});

  @override
  State<_MusicButton> createState() => _MusicButtonState();
}

class _MusicButtonState extends State<_MusicButton>
    with WidgetsBindingObserver {
  final _player = AudioPlayer();
  StreamSubscription<PlayerException>? _errors;
  bool _loaded = false;
  bool _busy = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _errors = _player.errorStream.listen(_showError);
  }

  void _showError(Object error) {
    debugPrint('[AnniversaryMusic] Error de audio: ${error.runtimeType}');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo reproducir la música. Revisa la URL y su acceso.',
        ),
      ),
    );
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_player.playing) {
        await _player.pause();
      } else {
        if (!_loaded) {
          await _player.setUrl(widget.url);
          if (!mounted) return;
          await _player.setLoopMode(LoopMode.one);
          _loaded = true;
        }
        if (!mounted || !_foreground) return;
        // play() termina al pausar; no bloqueamos el boton durante la cancion.
        unawaited(_player.play().catchError(_showError));
      }
    } on PlayerException catch (error) {
      _showError(error);
    } on PlayerInterruptedException catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && _player.playing) {
      unawaited(_player.pause().catchError(_showError));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_errors?.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<PlayerState>(
    stream: _player.playerStateStream,
    builder: (context, snapshot) {
      final playing = snapshot.data?.playing ?? false;
      return OutlinedButton.icon(
        onPressed: _busy ? null : _toggle,
        style: OutlinedButton.styleFrom(foregroundColor: widget.color),
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(playing ? Icons.pause_rounded : Icons.music_note_rounded),
        label: Text(
          playing ? 'Pausar nuestra música' : 'Escuchar nuestra música',
        ),
      );
    },
  );
}
