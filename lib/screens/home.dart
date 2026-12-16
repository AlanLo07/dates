import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/phrase.dart';
import '../models/song_of_week.dart';
import '../services/auth_service.dart';
import '../services/events.dart';
import '../services/phrases_service.dart';
import '../utils/colors.dart';
import '../utils/anniversary_progress.dart';
import '../widgets/motion/ambient_orbs_background.dart';
import 'anniversary/anniversary_screen.dart';
import 'calendar/calendar.dart';
import 'checklist/checklist_menu_screen.dart';
import 'coupons/coupons_screen.dart';
import 'finances/couple_finances.dart';
import 'challenges/monthly_challenges_screen.dart';
import 'games/games_menu.dart';
import 'home/widgets/home_counter_strip.dart';
import 'home/widgets/home_hero_header.dart';
import 'home/widgets/home_locked_wedding_card.dart';
import 'home/widgets/home_menu_card.dart';
import 'home/widgets/home_section_header.dart';
import 'home/widgets/home_song_of_the_week_strip.dart';
import 'home/widgets/home_weekly_questions_card.dart';
import 'home/widgets/song_editor_sheet.dart';
import 'memories/memories.dart';
import 'phrases/type_phrases.dart';
import 'plans/input.dart';
import 'wedding/wedding.dart';
import 'notesboard_screen.dart';

import 'home/widgets/home_mascot_bubble.dart';
import 'wardrobe/wardrobe_screen.dart';

const String _heroImageUrl =
    'https://planes-crud-stack-images-052869941322.s3.us-east-2.amazonaws.com/assets/beso.jpeg';

final _weddingUnlockDate = DateTime(2026, 12, 18);

class HomeScreen extends StatefulWidget {
  final VoidCallback? onSignedOut;

  const HomeScreen({super.key, this.onSignedOut});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Duration _kFadeDuration = Duration(milliseconds: 420);
  static const Duration _kSlideDuration = Duration(milliseconds: 460);
  static const Duration _kListStagger = Duration(milliseconds: 80);

  late Duration _together;
  late Stream<Duration> _counterStream;

  SongOfWeek? _songOfWeek;
  bool _songLoading = true;
  bool _weeklyLoading = true;
  bool _loggingOut = false;
  String? _displayName;
  Map<PhraseType, LovePhrase> _weeklyPhrases = {};

  final AuthService _authService = AuthService.instance;
  final EventService _eventService = EventService();

  @override
  void initState() {
    super.initState();
    _together = _calcDuration();
    _counterStream = Stream.periodic(
      const Duration(seconds: 1),
      (_) => _calcDuration(),
    );
    _loadSong();
    _loadWeeklyPhrases();
    _loadDisplayName();
  }

  Future<void> _loadDisplayName() async {
    final cachedName = await _authService.getDisplayName();
    final email = await _authService.getEmail();
    if (mounted && cachedName != null && cachedName != email) {
      setState(() => _displayName = cachedName);
    }
    try {
      final me = await _authService.getMe();
      if (mounted && me != null && me.name.isNotEmpty && me.name != me.email) {
        setState(() => _displayName = me.name);
      }
    } catch (_) {
      // se conserva el nombre en caché si /auth/me falla
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await _authService.signOut();
      if (mounted) widget.onSignedOut?.call();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cerrar la sesión: $error')),
      );
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  Duration _calcDuration() {
    return DateTime.now().difference(relationshipStartDate);
  }

  Future<void> _loadSong() async {
    setState(() => _songLoading = true);
    try {
      final song = await _eventService.getSongOfWeek();
      if (mounted) {
        setState(() {
          _songOfWeek = song;
          _songLoading = false;
        });
      }
      if (song == null) {
        await _setRandomSong(notify: false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _songLoading = false);
      }
    }
  }

  Future<void> _loadWeeklyPhrases() async {
    setState(() => _weeklyLoading = true);
    try {
      final all = await PhrasesService().getPhrases();
      final byType = <PhraseType, LovePhrase>{};
      for (final type in PhraseType.values) {
        final options = all.where((p) => p.type == type).toList();
        if (options.isEmpty) {
          continue;
        }
        byType[type] = _pickWeeklyPhrase(options, type);
      }
      if (mounted) {
        setState(() {
          _weeklyPhrases = byType;
          _weeklyLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _weeklyLoading = false);
      }
    }
  }

  LovePhrase _pickWeeklyPhrase(List<LovePhrase> options, PhraseType type) {
    final seedText = '${SongOfWeek.currentWeekKey()}-${type.name}';
    final seed = seedText.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return options[seed % options.length];
  }

  List<WeeklyHighlightItem> _buildWeeklyItems() {
    final items = <WeeklyHighlightItem>[];

    final cancionFromPhrases = _weeklyPhrases[PhraseType.cancion];
    final songTitle =
        _songOfWeek?.title ?? cancionFromPhrases?.title ?? 'Sin canción';
    final songSubtitle =
        _songOfWeek?.artista ??
        cancionFromPhrases?.credits ??
        'Toca ✏️ para elegir';
    final songUrl = _songOfWeek?.link ?? cancionFromPhrases?.link ?? '';
    items.add(
      WeeklyHighlightItem(
        type: PhraseType.cancion,
        title: songTitle,
        subtitle: songSubtitle,
        url: songUrl,
        canEdit: true,
        imageUrl: '',
      ),
    );

    for (final type in PhraseType.values.where(
      (t) => t != PhraseType.cancion,
    )) {
      final phrase = _weeklyPhrases[type];
      if (phrase == null) {
        continue;
      }
      items.add(
        WeeklyHighlightItem(
          type: type,
          title: phrase.title.isNotEmpty ? phrase.title : phrase.text,
          subtitle: phrase.credits.isNotEmpty ? phrase.credits : phrase.text,
          url: phrase.link,
        ),
      );
    }

    return items;
  }

  Future<void> _setRandomSong({bool notify = true}) async {
    try {
      final phrases = await PhrasesService().getPhrasesByType(
        PhraseType.cancion,
      );
      if (phrases.isEmpty) {
        return;
      }
      phrases.shuffle();
      final picked = phrases.first;

      final newSong = SongOfWeek(
        id: '',
        title: picked.title,
        artista: picked.credits,
        link: picked.link,
        setBy: 'random',
        weekKey: SongOfWeek.currentWeekKey(),
      );

      final saved = _songOfWeek?.id.isNotEmpty == true
          ? await _eventService.updateSongOfWeek(
              newSong.copyWith(id: _songOfWeek!.id),
            )
          : await _eventService.setSongOfWeek(newSong);

      if (mounted) {
        setState(() => _songOfWeek = saved);
        if (notify) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('🎲 Nueva canción: ${saved.title}'),
              backgroundColor: AppColors.violeta,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _mostrarEditorCancion() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SongEditorSheet(
        current: _songOfWeek,
        onRandom: () async {
          Navigator.pop(context);
          await _setRandomSong();
        },
        onSave: (title, artista, link) async {
          Navigator.pop(context);
          await _saveSongManually(title, artista, link);
        },
      ),
    );
  }

  Future<void> _saveSongManually(
    String title,
    String artista,
    String link,
  ) async {
    try {
      final newSong = SongOfWeek(
        id: _songOfWeek?.id ?? '',
        title: title,
        artista: artista,
        link: link,
        setBy: 'manual',
        weekKey: SongOfWeek.currentWeekKey(),
      );

      final saved = newSong.id.isNotEmpty
          ? await _eventService.updateSongOfWeek(newSong)
          : await _eventService.setSongOfWeek(newSong);

      if (mounted) {
        setState(() => _songOfWeek = saved);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al guardar: $e')));
      }
    }
  }

  Future<void> _launchUrl(String url) async {
    if (url.isEmpty) {
      return;
    }
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.lavanda,
      body: Stack(
        children: [
          AmbientOrbsBackground(
            colors: const [
              Color(0xFFD8C9E7),
              Color(0xFFA9D1DF),
              Color(0xFFF8BBD0),
            ],
            child: SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HomeHeroHeader(
                      imageUrl: _heroImageUrl,
                      greetingName: _displayName,
                    ),
                    HomeCounterStrip(stream: _counterStream, initial: _together)
                        .animate()
                        .fadeIn(duration: _kFadeDuration)
                        .slideY(begin: 0.06, duration: _kSlideDuration),
                    // Recomendaciones Spotify temporalmente desactivadas:
                    // la API no está cargando canciones ni imágenes en Home.
                    HomeWeeklyHighlightsStrip(
                          items: _buildWeeklyItems(),
                          isLoading: _songLoading || _weeklyLoading,
                          onTapItem: (item) => _launchUrl(item.url),
                          onSongEdit: _mostrarEditorCancion,
                        )
                        .animate()
                        .fadeIn(delay: 100.ms, duration: _kFadeDuration)
                        .slideY(
                          begin: 0.08,
                          delay: 100.ms,
                          duration: _kSlideDuration,
                        ),
                    const SizedBox(height: 12),
                    const HomeSectionHeader()
                        .animate()
                        .fadeIn(delay: 160.ms, duration: _kFadeDuration)
                        .slideX(
                          begin: -0.05,
                          delay: 160.ms,
                          duration: _kSlideDuration,
                        ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HomeMenuCard(
                            index: 0,
                            emoji: '✨',
                            icon: Icons.favorite_rounded,
                            title: 'Generar Cita',
                            subtitle: '¿Qué hacemos hoy? Que la suerte decida',
                            destination: const InputScreen(),
                            gradientColors: const [
                              Color(0xFFB0B6E8),
                              Color(0xFF796B9B),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 1,
                            emoji: '📅',
                            icon: Icons.calendar_month_rounded,
                            title: 'Fechas Importantes',
                            subtitle: 'Nuestros momentos más especiales',
                            destination: const CalendarScreen(),
                            gradientColors: const [
                              Color(0xFFA9D1DF),
                              Color(0xFF6BAED6),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 2,
                            emoji: '💬',
                            icon: Icons.auto_stories_rounded,
                            title: "De mí pa' ti",
                            subtitle: 'Adivina la frase que te dedico',
                            destination: const TypePhrasesScreen(),
                            gradientColors: const [
                              Color(0xFFD8C9E7),
                              Color(0xFF9C8DC4),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 3,
                            emoji: '🗺️',
                            icon: Icons.explore_rounded,
                            title: 'Nuestras Aventuras',
                            subtitle:
                                'Checklist de todos los lugares que fuimos',
                            destination: ExperienceMenuScreen(),
                            gradientColors: const [
                              Color(0xFFFFCDD2),
                              Color(0xFFE57373),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 4,
                            emoji: '💸',
                            icon: Icons.savings_rounded,
                            title: 'Finanzas de Pareja',
                            subtitle:
                                'Suscripciones, semana, vacaciones y gustos',
                            destination: const CoupleFinancesScreen(),
                            gradientColors: const [
                              Color(0xFF6A88D6),
                              Color(0xFF3456A1),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 5,
                            emoji: '🔒',
                            icon: Icons.favorite_border_rounded,
                            title: 'Juegos para dos',
                            subtitle: 'Dado, ruleta y Kamasutra',
                            destination: const GamesMenuScreen(),
                            gradientColors: const [
                              Color(0xFFF48FB1),
                              Color(0xFFAD1457),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 6,
                            emoji: '✅',
                            icon: Icons.checklist_rounded,
                            title: 'Checklists',
                            subtitle: 'Súper, viaje, deseos y más listas',
                            destination: const ChecklistMenuScreen(),
                            gradientColors: const [
                              Color(0xFF81C784),
                              Color(0xFF388E3C),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 7,
                            emoji: '🎟️',
                            icon: Icons.card_giftcard_rounded,
                            title: 'Cupones',
                            subtitle: 'Regalos para canjear cuando quieras',
                            destination: const CouponsScreen(),
                            gradientColors: const [
                              Color(0xFFFFCC80),
                              Color(0xFFF57C00),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 8,
                            emoji: '📝',
                            icon: Icons.note_rounded,
                            title: 'Pizarrón de Notas',
                            subtitle: 'Dejar notas, recordatorios y mensajes',
                            destination: const NotesboardScreen(),
                            gradientColors: const [
                              Color(0xFFE8D5F2),
                              Color(0xFFC4B5D1),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          // if (DateTime.now().isAfter(_weddingUnlockDate))
                          if (true)
                            HomeMenuCard(
                              index: 9,
                              emoji: '💍',
                              icon: Icons.favorite,
                              title: 'Nuestra Boda',
                              subtitle: 'Todo en un solo lugar',
                              destination: const WeddingScreen(),
                              gradientColors: const [
                                Color(0xFFF8BBD0),
                                Color(0xFFE91E63),
                              ],
                              fadeDuration: _kFadeDuration,
                              slideDuration: _kSlideDuration,
                              stagger: _kListStagger,
                            )
                          else
                            HomeLockedWeddingCard(
                              daysLeft: _weddingUnlockDate
                                  .difference(DateTime.now())
                                  .inDays,
                            ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 10,
                            emoji: '🎯',
                            icon: Icons.celebration_rounded,
                            title: 'Reto del mes',
                            subtitle: 'Un reto elegido juntos cada mes',
                            destination: const MonthlyChallengesScreen(),
                            gradientColors: const [
                              Color(0xFFFFD180),
                              Color(0xFFEF6C48),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 11,
                            emoji: '💌',
                            icon: Icons.auto_awesome_rounded,
                            title: 'Nuestro aniversario',
                            subtitle: 'Una historia que crece con nosotros',
                            destination: const AnniversaryScreen(),
                            gradientColors: const [
                              Color(0xFFBD795F),
                              Color(0xFF784939),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeMenuCard(
                            index: 12,
                            emoji: '👕',
                            icon: Icons.checkroom_rounded,
                            title: 'Nuestro armario',
                            subtitle: 'Ropa que tenemos y conjuntos al azar',
                            destination: const WardrobeScreen(),
                            gradientColors: const [
                              Color(0xFF80CBC4),
                              Color(0xFF388E8E),
                            ],
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                          const SizedBox(height: 14),
                          HomeWeeklyQuestionsCard(
                            index: 13,
                            fadeDuration: _kFadeDuration,
                            slideDuration: _kSlideDuration,
                            stagger: _kListStagger,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(right: 16, bottom: 16, child: HomeMascotBubble()),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: Material(
                color: Colors.black38,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Cerrar sesión',
                  onPressed: _loggingOut ? null : _logout,
                  icon: _loggingOut
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.logout_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
