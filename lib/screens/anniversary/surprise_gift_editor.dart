import 'package:flutter/material.dart';

import '../../models/surprise_gift.dart';
import '../../services/auth_service.dart';
import '../../services/surprise_gifts_service.dart';
import '../../services/upload_service.dart';
import '../../widgets/anniversary/anniversary_presentation.dart';

const surpriseGiftIcons = <String, IconData>{
  'card_giftcard': Icons.card_giftcard_rounded,
  'favorite': Icons.favorite_rounded,
  'celebration': Icons.celebration_rounded,
  'redeem': Icons.redeem_rounded,
  'music_note': Icons.music_note_rounded,
  'flight': Icons.flight_rounded,
  'restaurant': Icons.restaurant_rounded,
};

String giftTypeLabel(SurpriseGiftType type) => switch (type) {
  SurpriseGiftType.fisico => 'Físico',
  SurpriseGiftType.digital => 'Digital',
  SurpriseGiftType.aplicacion => 'Aplicación',
};

enum _SongEdit { keep, replace, remove }

class SurpriseGiftEditor extends StatefulWidget {
  final SurpriseGiftsService service;
  final SurpriseGift? gift;

  const SurpriseGiftEditor({super.key, required this.service, this.gift});

  @override
  State<SurpriseGiftEditor> createState() => _SurpriseGiftEditorState();
}

class _SurpriseGiftEditorState extends State<SurpriseGiftEditor> {
  static const _palette = AnniversaryPalette();
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  final _initial = <String, String>{};
  final _dirty = <String>{};
  final _replacements = <String>{};
  late SurpriseGiftType _type;
  late String _icon;
  SurpriseGift? _original;
  SurpriseGift? _latestConflict;
  _SongEdit _songEdit = _SongEdit.keep;
  bool _saving = false;
  bool _uploading = false;
  bool _conflict = false;
  bool _deleted = false;
  bool _uncertainCreation = false;
  bool _creationChecked = false;
  String? _error;

  bool get _creating => _original == null;
  bool get _hidden => _original?.bloqueado == true;
  bool get _working => _saving || _uploading;

  @override
  void initState() {
    super.initState();
    _original = widget.gift;
    _type = _original?.giftType ?? SurpriseGiftType.fisico;
    _icon = _original?.icon ?? 'card_giftcard';
    final values = _values(_original);
    for (final entry in values.entries) {
      _initial[entry.key] = entry.value;
      _fields[entry.key] = TextEditingController(text: entry.value);
    }
  }

  Map<String, String> _values(SurpriseGift? gift) => {
    'title': gift?.title ?? '',
    'date': gift?.date ?? '',
    'hint': gift?.hint ?? '',
    'description': gift?.content?.description ?? '',
    'imageUrl': gift?.content?.imageUrl ?? '',
    'giftUrl': gift?.content?.giftUrl ?? '',
    'instructions': gift?.content?.instructions ?? '',
    'songTitle': gift?.content?.song?.title ?? '',
    'songArtist': gift?.content?.song?.artista ?? '',
    'songLink': gift?.content?.song?.link ?? '',
  };

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _text(String key) => _fields[key]!.text.trim();

  bool _include(String key, {bool secret = false}) {
    if (_creating) return true;
    if (secret && _hidden) return _replacements.contains(key);
    return _dirty.contains(key) && _text(key) != _initial[key]?.trim();
  }

  SurpriseGiftInput _input() => SurpriseGiftInput(
    title: _include('title') ? _text('title') : null,
    date: _include('date') ? _text('date') : null,
    hint: _include('hint') ? _text('hint') : null,
    giftType: _creating || _type != _original!.giftType ? _type : null,
    icon: _creating || _icon != _original!.icon ? _icon : null,
    description: _include('description', secret: true) ? _text('description') : null,
    imageUrl: _include('imageUrl', secret: true) ? _text('imageUrl') : null,
    giftUrl: _include('giftUrl', secret: true) ? _text('giftUrl') : null,
    instructions: _include('instructions', secret: true) ? _text('instructions') : null,
    replaceSong: _songEdit != _SongEdit.keep,
    song: _songEdit == _SongEdit.replace
        ? GiftSong(
            title: _text('songTitle'),
            artista: _text('songArtist'),
            link: _text('songLink'),
          )
        : null,
  );

  String? _length(String? value, int max, {bool required = false}) {
    final text = value?.trim() ?? '';
    if (required && text.isEmpty) return 'Este campo es obligatorio.';
    if (text.runes.length > max) return 'Máximo $max caracteres.';
    return null;
  }

  String? _dateError(String? value) {
    try {
      final date = parseGiftDate(value?.trim() ?? '');
      if ((_creating || _include('date')) &&
          !date.isAfter(giftMexicoToday(DateTime.now()))) {
        return 'Elige una fecha futura en Ciudad de México (no hoy).';
      }
      return null;
    } on FormatException {
      return 'Indica una fecha válida en dd-mm-yyyy.';
    }
  }

  Future<void> _pickDate() async {
    final mexico = giftMexicoToday(DateTime.now());
    final tomorrow = mexico.add(const Duration(days: 1));
    DateTime current = tomorrow;
    try {
      current = parseGiftDate(_text('date'));
    } on FormatException {
      // El campo inicial vacio usa manana; el validador informa fechas invalidas.
    }
    if (current.isBefore(tomorrow)) current = tomorrow;
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
      lastDate: DateTime(9999, 12, 31),
      helpText: 'Fecha de apertura · Ciudad de México',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _fields['date']!.text = formatGiftDate(selected);
      _dirty.add('date');
    });
  }

  bool _hasContent(SurpriseGiftInput input) {
    final existing = _original?.content;
    return [
      input.description ?? existing?.description ?? '',
      input.imageUrl ?? existing?.imageUrl ?? '',
      input.giftUrl ?? existing?.giftUrl ?? '',
      input.instructions ?? existing?.instructions ?? '',
    ].any((value) => value.isNotEmpty) ||
        (input.replaceSong ? input.song != null : existing?.song != null);
  }

  Future<void> _save() async {
    if (_working || _conflict || _deleted || _uncertainCreation) return;
    setState(() => _error = null);
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Revisa los campos marcados antes de guardar.');
      return;
    }
    final input = _input();
    if (!_hidden && !_hasContent(input)) {
      setState(() => _error =
          'Agrega al menos un mensaje, imagen, canción, enlace o instrucciones.');
      return;
    }
    if (!_creating && input.toJson().isEmpty) {
      setState(() => _error = 'No hay cambios para guardar.');
      return;
    }
    setState(() => _saving = true);
    try {
      final result = _creating
          ? await widget.service.create(input)
          : await widget.service.update(
              _original!.id,
              input,
              version: _original!.version,
            );
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = surpriseGiftErrorMessage(error);
        if (!_creating && error is SurpriseGiftsApiException && error.statusCode == 404) {
          _deleted = true;
        }
        if (!_creating && error is SurpriseGiftsApiException && error.statusCode == 409) {
          _conflict = true;
        }
        if (_creating &&
            error is! AuthException &&
            (error is! SurpriseGiftsApiException || error.statusCode >= 500)) {
          _uncertainCreation = true;
          _creationChecked = false;
        }
      });
      if (_conflict) await _fetchConflict();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _fetchConflict() async {
    try {
      final latest = await widget.service.get(_original!.id);
      if (mounted) setState(() => _latestConflict = latest);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = surpriseGiftErrorMessage(error);
        if (error is SurpriseGiftsApiException && error.statusCode == 404) {
          _deleted = true;
        }
      });
    }
  }

  void _acceptConflict() {
    final latest = _latestConflict!;
    final changed = _input().toJson().keys.toSet();
    final values = _values(latest);
    setState(() {
      for (final entry in values.entries) {
        final songField = entry.key.startsWith('song');
        if (!changed.contains(entry.key) &&
            !(songField && _songEdit != _SongEdit.keep)) {
          _fields[entry.key]!.text = entry.value;
        }
        _initial[entry.key] = entry.value;
      }
      _dirty.addAll(changed);
      if (!changed.contains('giftType')) _type = latest.giftType;
      if (!changed.contains('icon')) _icon = latest.icon;
      _original = latest;
      // Una apertura concurrente impide reprogramar incluso si ya habia borrador.
      if (!latest.bloqueado) {
        _fields['date']!.text = latest.date;
        _dirty.remove('date');
      }
      _conflict = false;
      _latestConflict = null;
      _error = 'Revisión aplicada. Verifica el formulario antes de guardar de nuevo.'
          '${!latest.bloqueado && changed.contains('date') ? '\nEl regalo ya fue abierto: no se puede cambiar su fecha.' : ''}';
    });
  }

  Future<void> _checkCreation() async {
    if (_working) return;
    setState(() => _saving = true);
    try {
      final gifts = await widget.service.list();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Listado actual del servidor'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Comprueba si tu regalo ya aparece. No reintentes si está aquí: '
                    'POST no tiene idempotencia.',
                  ),
                  const SizedBox(height: 16),
                  if (gifts.isEmpty) const Text('No hay regalos en el servidor.'),
                  for (final gift in gifts)
                    ListTile(title: Text(gift.title), subtitle: Text(gift.date)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Ya revisé el listado'),
            ),
          ],
        ),
      );
      if (mounted) setState(() => _creationChecked = true);
    } catch (error) {
      if (mounted) setState(() => _error = surpriseGiftErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _upload() async {
    if (_working) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await UploadService().pickAndUpload(sensitive: true);
      if (!mounted || url == null) return;
      if (validateGiftLink(url) != null) {
        setState(() => _error = 'La subida no devolvió una URL HTTPS válida.');
        return;
      }
      setState(() {
        _fields['imageUrl']!.text = url;
        _dirty.add('imageUrl');
      });
    } catch (error) {
      debugPrint('[SurpriseGiftEditor] Subida fallida: ${error.runtimeType}');
      if (mounted) {
        setState(() => _error = 'No se pudo subir la imagen. Tu formulario se conserva.');
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _field(
    String key,
    String label, {
    int max = 2048,
    int lines = 1,
    bool required = false,
    bool secret = false,
    bool link = false,
    bool songLink = false,
    bool enabled = true,
  }) {
    final replace = !_hidden || !secret || _replacements.contains(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_hidden && secret)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Reemplazar $label'),
              subtitle: const Text(
                'Contenido guardado y oculto. Déjalo desactivado para conservarlo.',
              ),
              value: replace,
              onChanged: _working ? null : (value) => setState(() {
                if (value) {
                  _replacements.add(key);
                } else {
                  _replacements.remove(key);
                }
              }),
            ),
          TextFormField(
            key: ValueKey('gift-field-$key'),
            controller: _fields[key],
            enabled: !_working && enabled && replace,
            maxLines: lines,
            keyboardType: link ? TextInputType.url : TextInputType.multiline,
            autocorrect: !link,
            enableSuggestions: !link,
            onChanged: (_) => _dirty.add(key),
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
              helperText: _hidden && secret && replace
                  ? 'Vacío elimina este componente; desactiva para conservar.'
                  : null,
              helperMaxLines: 3,
            ),
            validator: (value) {
              if (!enabled || !replace) return null;
              final length = _length(value, max, required: required);
              if (length != null) return length;
              if (link) return validateGiftLink(value?.trim() ?? '', song: songLink);
              return null;
            },
          ),
          if (key == 'imageUrl')
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _working || !replace ? null : _upload,
                icon: const Icon(Icons.upload_rounded),
                label: Text(_uploading ? 'Subiendo imagen…' : 'Seleccionar y subir imagen'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _notice(String message) => Container(
    margin: const EdgeInsets.only(bottom: 20),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _palette.paper,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _palette.accent.withValues(alpha: 0.3)),
    ),
    child: Text(message, style: const TextStyle(height: 1.5)),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_working,
    child: Scaffold(
      backgroundColor: _palette.background,
      appBar: AppBar(
        backgroundColor: _palette.background,
        foregroundColor: _palette.ink,
        title: Text(_creating ? 'Nuevo regalo sorpresa' : 'Editar regalo'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                _notice('El título, la pista, el tipo y el icono son públicos para los dos. '
                    'No escribas secretos en ellos. La apertura se comparte.'),
                _field('title', 'Título público', max: 200, required: true),
                TextFormField(
                  key: const ValueKey('gift-field-date'),
                  controller: _fields['date'],
                  readOnly: true,
                  enabled: !_working && (_creating || _hidden),
                  onTap: _pickDate,
                  validator: _dateError,
                  decoration: InputDecoration(
                    labelText: 'Fecha de apertura (dd-mm-yyyy)',
                    border: const OutlineInputBorder(),
                    suffixIcon: const Icon(Icons.calendar_month_rounded),
                    helperText: _original?.abierta == true
                        ? 'Un regalo abierto no se puede reprogramar.'
                        : '00:00 de America/Mexico_City · No se puede crear para hoy.',
                    helperMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<SurpriseGiftType>(
                  isExpanded: true,
                  initialValue: _type,
                  key: ValueKey('type-${_original?.version ?? 0}'),
                  decoration: const InputDecoration(labelText: 'Tipo de regalo'),
                  items: [
                    for (final type in SurpriseGiftType.values)
                      DropdownMenuItem(value: type, child: Text(giftTypeLabel(type))),
                  ],
                  onChanged: _working ? null : (type) {
                    if (type != null) setState(() => _type = type);
                  },
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _icon,
                  key: ValueKey('icon-${_original?.version ?? 0}'),
                  decoration: const InputDecoration(labelText: 'Icono público'),
                  items: [
                    for (final entry in surpriseGiftIcons.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Row(children: [
                          Icon(entry.value),
                          const SizedBox(width: 12),
                          Flexible(child: Text(entry.key, overflow: TextOverflow.ellipsis)),
                        ]),
                      ),
                    if (!surpriseGiftIcons.containsKey(_icon))
                      DropdownMenuItem(
                        value: _icon,
                        child: Text(_icon, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _working ? null : (icon) {
                    if (icon != null) setState(() => _icon = icon);
                  },
                ),
                const SizedBox(height: 20),
                _field('hint', 'Pista pública', max: 300, lines: 2),
                const Divider(),
                const SizedBox(height: 16),
                const Text('Dentro de la sorpresa', style: TextStyle(fontSize: 24, fontFamily: 'Georgia')),
                const SizedBox(height: 16),
                _field('description', 'Mensaje', max: 5000, lines: 4, secret: true),
                _field('instructions', 'Instrucciones', max: 2000, lines: 3, secret: true),
                _field('giftUrl', 'Enlace del regalo', secret: true, link: true),
                _field('imageUrl', 'Imagen', secret: true, link: true),
                _notice('Las imágenes se suben a un bucket público. El bloqueo oculta su URL '
                    'en este CRUD, pero no protege un archivo cuyo enlace alguien ya conoce. '
                    'No subas material confidencial.'),
                DropdownButtonFormField<_SongEdit>(
                  isExpanded: true,
                  initialValue: _songEdit,
                  decoration: const InputDecoration(labelText: 'Canción'),
                  items: [
                    DropdownMenuItem(
                      value: _SongEdit.keep,
                      child: Text(
                        _creating ? 'Sin canción' : 'Conservar canción actual',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const DropdownMenuItem(
                      value: _SongEdit.replace,
                      child: Text('Agregar o reemplazar canción', overflow: TextOverflow.ellipsis),
                    ),
                    if (!_creating)
                      const DropdownMenuItem(value: _SongEdit.remove, child: Text('Quitar canción')),
                  ],
                  onChanged: _working ? null : (mode) {
                    if (mode != null) setState(() => _songEdit = mode);
                  },
                ),
                const SizedBox(height: 12),
                if (_hidden)
                  _notice('La canción guardada está oculta. Conservar no envía el campo; '
                      'reemplazar envía la canción completa y quitar envía null.')
                else if (_original?.content?.song case final song?)
                  _notice('Canción actual: ${song.title}'
                      '${song.artista.isEmpty ? '' : ' · ${song.artista}'}'),
                if (_songEdit == _SongEdit.replace) ...[
                  _field('songTitle', 'Título de la canción', max: 200, required: true),
                  _field('songArtist', 'Artista', max: 200),
                  _field('songLink', 'Enlace de la canción', required: true, link: true, songLink: true),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                if (_deleted) ...[
                  _notice('Este regalo ya no está disponible. No se reenviará tu edición.'),
                  TextButton(
                    onPressed: _working ? null : () => Navigator.pop(context),
                    child: const Text('Volver al listado'),
                  ),
                ] else if (_conflict) ...[
                  _notice('El regalo cambió. Conservamos tus cambios sin reenviarlos. '
                      'Revisa los datos actuales y decide si quieres reconciliar tu edición.'
                      '${_latestConflict == null ? '' : '\nVersión ${_latestConflict!.version}: ${_latestConflict!.title}'
                      '\nFecha: ${_latestConflict!.date}'
                      '\nPista: ${_latestConflict!.hint}'
                      '\nEstado: ${_latestConflict!.bloqueado ? 'Bloqueado' : 'Abierto'}'}'),
                  OutlinedButton(
                    onPressed: _working ? null : () async {
                      setState(() => _saving = true);
                      await _fetchConflict();
                      if (mounted) setState(() => _saving = false);
                    },
                    child: const Text('Consultar cambios del servidor'),
                  ),
                  if (_latestConflict != null)
                    TextButton(
                      onPressed: _working ? null : _acceptConflict,
                      child: const Text('Revisé los cambios: reconciliar mi edición'),
                    ),
                ] else if (_uncertainCreation) ...[
                  _notice('No sabemos si el servidor creó el regalo. '
                      'Consulta el listado antes de repetir; podrías duplicarlo.'),
                  OutlinedButton(
                    onPressed: _working ? null : _checkCreation,
                    child: const Text('Consultar listado antes de reintentar'),
                  ),
                  TextButton(
                    onPressed: _working ? null : () => Navigator.pop(context),
                    child: const Text('Volver al listado sin reenviar'),
                  ),
                  if (_creationChecked)
                    TextButton(
                      onPressed: _working ? null : () => setState(() {
                        _uncertainCreation = false;
                        _creationChecked = false;
                        _error = null;
                      }),
                      child: const Text('Confirmo que no aparece: permitir reintento'),
                    ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _working || _conflict || _deleted || _uncertainCreation ? null : _save,
                  style: FilledButton.styleFrom(backgroundColor: _palette.accent),
                  icon: _working
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.card_giftcard_rounded),
                  label: Text(_saving ? 'Guardando…' : 'Guardar regalo'),
                ),
                const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
