import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/surprise_gift.dart';
import '../../services/auth_service.dart';
import '../../services/surprise_gifts_service.dart';
import '../../widgets/anniversary/anniversary_presentation.dart';
import 'surprise_gift_editor.dart';

class SurpriseGiftsScreen extends StatefulWidget {
  final SurpriseGiftsService? service;

  const SurpriseGiftsScreen({super.key, this.service});

  @override
  State<SurpriseGiftsScreen> createState() => _SurpriseGiftsScreenState();
}

class _SurpriseGiftsScreenState extends State<SurpriseGiftsScreen>
    with WidgetsBindingObserver {
  static const _palette = AnniversaryPalette();
  late final SurpriseGiftsService _service;
  final _session = AuthService.instance.sessionState;
  List<SurpriseGift> _gifts = [];
  Timer? _refresh;
  String? _error;
  String? _expandedId;
  bool _loading = false;
  bool _busy = false;
  bool _sessionEnded = false;
  bool _foreground = true;
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? SurpriseGiftsService();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSessionChanged);
    _load();
    _refresh = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_foreground && ModalRoute.of(context)?.isCurrent == true) _load();
    });
  }

  void _onSessionChanged() {
    if (_session.value || !mounted) return;
    _sessionEnded = true;
    _epoch++;
    _refresh?.cancel();
    setState(() {
      _gifts = [];
      _expandedId = null;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      _load();
    }
  }

  @override
  void dispose() {
    _epoch++;
    _gifts = [];
    _refresh?.cancel();
    _session.removeListener(_onSessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || _busy || _sessionEnded || !_foreground) return;
    final epoch = ++_epoch;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final gifts = await _service.list();
      if (!mounted || _sessionEnded || epoch != _epoch) return;
      setState(() => _gifts = gifts);
    } catch (error) {
      if (!mounted || _sessionEnded || epoch != _epoch) return;
      setState(() => _error = surpriseGiftErrorMessage(error));
    } finally {
      if (mounted && epoch == _epoch) setState(() => _loading = false);
    }
  }

  void _replace(SurpriseGift gift) {
    setState(() {
      _gifts = [
        ..._gifts.where((item) => item.id != gift.id),
        gift,
      ]..sort((a, b) {
        final date = parseGiftDate(a.date).compareTo(parseGiftDate(b.date));
        return date == 0 ? a.id.compareTo(b.id) : date;
      });
    });
  }

  void _message(String message) {
    if (mounted && !_sessionEnded) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _recover(Object error) async {
    _message(surpriseGiftErrorMessage(error));
    if (error is SurpriseGiftsApiException &&
        {403, 404, 409}.contains(error.statusCode)) {
      await _load();
    }
  }

  Future<void> _select(SurpriseGift gift) async {
    if (_busy || _loading || _sessionEnded) return;
    if (_expandedId == gift.id) {
      setState(() => _expandedId = null);
      return;
    }
    setState(() => _busy = true);
    Object? failure;
    try {
      final latest = await _service.get(gift.id);
      if (!mounted || _sessionEnded) return;
      _replace(latest);
      setState(() => _expandedId = latest.id);
    } catch (error) {
      failure = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (failure != null) await _recover(failure);
  }

  Future<void> _open(SurpriseGift gift) async {
    if (_busy || _loading || !gift.bloqueado || !gift.canOpen) return;
    setState(() => _busy = true);
    Object? failure;
    try {
      final opened = await _service.open(gift.id);
      if (!mounted || _sessionEnded) return;
      _replace(opened);
      setState(() => _expandedId = opened.id);
      _message(opened.bloqueado
          ? 'El servidor mantiene este regalo bloqueado.'
          : '¡Su regalo ya está abierto para los dos!');
    } catch (error) {
      failure = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (failure != null) await _recover(failure);
  }

  Future<void> _edit([SurpriseGift? gift]) async {
    if (_busy || _loading || _sessionEnded) return;
    setState(() => _busy = true);
    try {
      final latest = gift == null ? null : await _service.get(gift.id);
      if (!mounted || _sessionEnded) return;
      final result = await Navigator.of(context).push<SurpriseGift>(
        MaterialPageRoute(
          builder: (_) => SurpriseGiftEditor(service: _service, gift: latest),
        ),
      );
      if (!mounted || _sessionEnded) return;
      if (result != null) {
        _replace(result);
        _message('Regalo guardado.');
      }
    } catch (error) {
      _message(surpriseGiftErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && !_sessionEnded) await _load();
  }

  Future<void> _delete(SurpriseGift gift) async {
    if (_busy || _loading || _sessionEnded) return;
    setState(() => _busy = true);
    Object? failure;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Eliminar regalo'),
          content: Text(
            '¿Eliminar "${gift.title}" para los dos?\n'
            'No se puede restaurar. La imagen subida no se elimina de S3.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Eliminar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || _sessionEnded) return;
      await _service.remove(gift.id);
      if (!mounted || _sessionEnded) return;
      setState(() {
        _gifts = _gifts.where((item) => item.id != gift.id).toList();
        if (_expandedId == gift.id) _expandedId = null;
      });
      _message('Regalo eliminado.');
    } catch (error) {
      failure = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (failure != null) await _recover(failure);
  }

  Future<void> _launch(String link, {bool song = false}) async {
    final validation = validateGiftLink(link, song: song);
    if (link.isEmpty || validation != null) {
      _message(validation ?? 'El enlace está vacío.');
      return;
    }
    try {
      if (!await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) {
        _message('No se pudo abrir el enlace.');
      }
    } catch (error) {
      debugPrint('[SurpriseGiftsScreen] Enlace fallido: ${error.runtimeType}');
      _message('No se pudo abrir el enlace.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _palette.background,
    appBar: AppBar(
      title: const Text('Regalos sorpresa'),
      backgroundColor: _palette.background,
      foregroundColor: _palette.ink,
      actions: [
        IconButton(
          tooltip: 'Actualizar regalos',
          onPressed: _loading || _busy ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _loading || _busy || _sessionEnded ? null : () => _edit(),
      backgroundColor: _palette.accent,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Text('Crear regalo'),
    ),
    body: _sessionEnded
        ? const Center(child: Text('La sesión ha finalizado.'))
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
                  children: [
                    const Text(
                      'Una sorpresa, una fecha, un momento para compartir.',
                      style: TextStyle(fontSize: 24, fontFamily: 'Georgia'),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Se habilitan a las 00:00 de Ciudad de México. '
                      'Abrir un regalo lo revela para ambos; la fecha por sí sola no lo abre.',
                      style: TextStyle(height: 1.6),
                    ),
                    const SizedBox(height: 20),
                    if (_loading || _busy) const LinearProgressIndicator(),
                    if (_error != null) ...[
                      const SizedBox(height: 20),
                      Text(_error!, style: const TextStyle(color: Colors.red)),
                      TextButton(onPressed: _load, child: const Text('Reintentar')),
                    ] else if (!_loading && _gifts.isEmpty) ...[
                      const SizedBox(height: 48),
                      Icon(Icons.card_giftcard_rounded, size: 64, color: _palette.accent),
                      const SizedBox(height: 16),
                      const Text(
                        'Todavía no hay regalos.\nCrea el primero para una fecha especial.',
                        textAlign: TextAlign.center,
                      ),
                    ] else
                      for (final gift in _gifts) _card(gift),
                  ],
                ),
              ),
            ),
          ),
  );

  Widget _card(SurpriseGift gift) {
    final expanded = _expandedId == gift.id;
    final enabled = !_busy && !_loading;
    return Card(
      key: ValueKey(gift.id),
      color: _palette.paper,
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(surpriseGiftIcons[gift.icon] ?? Icons.card_giftcard_rounded,
                    color: _palette.accent, size: 36),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(gift.title, style: const TextStyle(fontSize: 20)),
                      const SizedBox(height: 4),
                      Text('${giftTypeLabel(gift.giftType)} · ${gift.date}'),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: enabled,
                  tooltip: 'Opciones del regalo',
                  onSelected: (action) {
                    if (action == 'edit') _edit(gift);
                    if (action == 'delete') _delete(gift);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Editar')),
                    PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                  ],
                ),
              ],
            ),
            if (gift.hint.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Pista: ${gift.hint}'),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  gift.bloqueado ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
                  size: 18,
                  color: _palette.olive,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    gift.bloqueado
                        ? gift.canOpen ? 'Listo para abrir' : 'Guardado hasta ${gift.date}'
                        : 'Abierto y compartido',
                  ),
                ),
              ],
            ),
            if (gift.bloqueado && gift.canOpen) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: enabled ? () => _open(gift) : null,
                icon: const Icon(Icons.card_giftcard_rounded),
                label: const Text('Abrir regalo'),
              ),
            ],
            TextButton.icon(
              onPressed: enabled ? () => _select(gift) : null,
              icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(expanded ? 'Cerrar detalle' : 'Ver detalle'),
            ),
            if (expanded)
              if (gift.bloqueado)
                const Text('Contenido guardado y oculto.', textAlign: TextAlign.center)
              else if (gift.content case final content?)
                _content(content),
          ],
        ),
      ),
    );
  }

  Widget _content(SurpriseGiftContent content) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (content.imageUrl.isNotEmpty) ...[
        const SizedBox(height: 12),
        if (validateGiftLink(content.imageUrl) == null)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              content.imageUrl,
              fit: BoxFit.contain,
              height: 300,
              errorBuilder: (_, _, _) =>
                  const SizedBox(height: 80, child: Center(child: Text('No se pudo cargar la imagen.'))),
            ),
          )
        else
          const Text('El enlace de la imagen no es válido.'),
      ],
      if (content.description.isNotEmpty) ...[
        const SizedBox(height: 16),
        SelectableText(content.description, style: const TextStyle(fontSize: 17, height: 1.6)),
      ],
      if (content.instructions.isNotEmpty) ...[
        const SizedBox(height: 20),
        const Text('Para encontrar o usar tu regalo', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SelectableText(content.instructions),
      ],
      if (content.giftUrl.isNotEmpty) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => _launch(content.giftUrl),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Ver regalo'),
        ),
      ],
      if (content.song case final song?) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => _launch(song.link, song: true),
          icon: const Icon(Icons.music_note_rounded),
          label: Text(
            song.artista.isEmpty ? song.title : '${song.title} · ${song.artista}',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    ],
  );
}
