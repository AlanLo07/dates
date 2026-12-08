import 'package:flutter/material.dart';

import '../../models/anniversary_moment.dart';
import '../../models/anniversary_timeline_entry.dart';
import '../../services/events.dart';
import '../../utils/anniversary_progress.dart';
import '../../widgets/anniversary/anniversary_presentation.dart';
import 'surprise_gifts_screen.dart';

class AnniversaryScreen extends StatefulWidget {
  const AnniversaryScreen({super.key});

  @override
  State<AnniversaryScreen> createState() => _AnniversaryScreenState();
}

class _AnniversaryScreenState extends State<AnniversaryScreen> {
  final _events = EventService();
  List<AnniversaryMoment> _moments = const [];
  List<AnniversaryTimelineEntry> _timeline = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final recuerdos = await _events.getRecuerdos(forceRefresh: true);
      final eventos = await _events.getEventos();
      final moments = AnniversaryMoment.fromRecuerdos(recuerdos);
      final timeline = AnniversaryTimelineEntry.fromCalendar(
        recuerdos: recuerdos,
        eventos: eventos,
      );
      if (!mounted) return;
      setState(() {
        _moments = moments;
        _timeline = timeline;
        _loading = false;
      });
    } catch (error) {
      debugPrint('[AnniversaryScreen] Error al cargar: ${error.runtimeType}');
      if (!mounted) return;
      setState(() {
        _error = error is FormatException
            ? 'Un recuerdo o evento tiene una fecha inválida. Revísala en el calendario.'
            : 'No pudimos cargar sus recuerdos y eventos. Inténtalo de nuevo.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const palette = AnniversaryPalette();
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        foregroundColor: palette.ink,
        title: const Text('Nuestro aniversario'),
        actions: [
          IconButton(
            tooltip: 'Regalos sorpresa',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SurpriseGiftsScreen()),
            ),
            icon: const Icon(Icons.card_giftcard_rounded),
          ),
          IconButton(
            tooltip: 'Actualizar recuerdos y eventos',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: palette.accent))
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded),
                    const SizedBox(height: 12),
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _load, child: const Text('Reintentar')),
                  ],
                ),
              ),
            )
          : AnniversaryPresentation(
              startDate: relationshipStartDate,
              moments: _moments,
              timeline: _timeline,
              palette: palette,
            ),
    );
  }
}
