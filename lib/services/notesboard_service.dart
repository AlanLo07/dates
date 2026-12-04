import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/notesboard_note.dart';
import 'api_config.dart';
import 'authenticated_http_client.dart' as http;

class NotesboardApiException implements Exception {
  const NotesboardApiException(this.message, this.statusCode);

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

class NotesboardService {
  NotesboardService();

  final String _baseUrl = ApiConfig.baseUrl + '/notesboard';

  static const Map<String, String> _headers = {
    'Content-Type': 'application/json',
  };

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  dynamic _decode(http.Response response) {
    final dynamic data = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = data is Map
          ? (data['error'] ?? data['message'] ?? 'Error en Notesboard API')
                .toString()
          : 'Error en Notesboard API';
      throw NotesboardApiException(message, response.statusCode);
    }
    return data;
  }

  List<NotesboardNote> _notesFromResponse(dynamic data) {
    final dynamic notes = data is List
        ? data
        : data is Map
        ? (data['items'] ?? const [])
        : const [];
    return (notes as List)
        .whereType<Map>()
        .map((note) => NotesboardNote.fromJson(Map<String, dynamic>.from(note)))
        .toList();
  }

  /// Obtener todas las notas
  Future<List<NotesboardNote>> getAllNotes({String? author}) async {
    debugPrint('🔵 [NotesboardService] getAllNotes: GET iniciado');
    final uri = author != null ? _uri('?author=$author') : _uri('');
    final response = await http.get(uri, headers: _headers);
    debugPrint(
      '⚪️ [NotesboardService] getAllNotes: respuesta HTTP ${response.statusCode}',
    );
    final notes = _notesFromResponse(_decode(response));
    debugPrint(
      '🟢 [NotesboardService] getAllNotes: parseadas ${notes.length} notas',
    );
    return notes;
  }

  /// Obtener una nota por ID
  Future<NotesboardNote> getNoteById(String id) async {
    debugPrint('🔵 [NotesboardService] getNoteById: GET iniciado (id: $id)');
    final response = await http.get(_uri('/$id'), headers: _headers);
    debugPrint(
      '⚪️ [NotesboardService] getNoteById: respuesta HTTP ${response.statusCode}',
    );
    final data = _decode(response);
    final note = NotesboardNote.fromJson(Map<String, dynamic>.from(data));
    debugPrint('🟢 [NotesboardService] getNoteById: nota obtenida');
    return note;
  }

  /// Crear una nueva nota
  Future<NotesboardNote> createNote({
    required String message,
    required String author,
    String emoji = '💝',
  }) async {
    debugPrint('🔵 [NotesboardService] createNote: POST iniciado');
    final body = jsonEncode({
      'message': message,
      'author': author,
      'emoji': emoji,
    });
    debugPrint('📤 [NotesboardService] createNote: enviando body: $body');
    final response = await http.post(_uri(''), headers: _headers, body: body);
    debugPrint(
      '⚪️ [NotesboardService] createNote: respuesta HTTP ${response.statusCode}',
    );
    final data = _decode(response);
    debugPrint('🟢 [NotesboardService] createNote: nota creada');
    return NotesboardNote(
      id: (data['id'] ?? '').toString(),
      message: message,
      author: author,
      emoji: emoji,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// Actualizar una nota
  Future<NotesboardNote> updateNote(
    String id, {
    String? message,
    String? emoji,
  }) async {
    debugPrint('🔵 [NotesboardService] updateNote: PUT iniciado (id: $id)');
    final body = jsonEncode({
      if (message != null) 'message': message,
      if (emoji != null) 'emoji': emoji,
    });
    debugPrint('📤 [NotesboardService] updateNote: enviando body: $body');
    final response = await http.put(
      _uri('/$id'),
      headers: _headers,
      body: body,
    );
    debugPrint(
      '⚪️ [NotesboardService] updateNote: respuesta HTTP ${response.statusCode}',
    );
    _decode(response);
    debugPrint('🟢 [NotesboardService] updateNote: nota actualizada');
    return getNoteById(id);
  }

  /// Eliminar una nota
  Future<void> deleteNote(String id) async {
    debugPrint('🔵 [NotesboardService] deleteNote: DELETE iniciado (id: $id)');
    final response = await http.delete(_uri('/$id'), headers: _headers);
    debugPrint(
      '⚪️ [NotesboardService] deleteNote: respuesta HTTP ${response.statusCode}',
    );
    _decode(response);
    debugPrint('🟢 [NotesboardService] deleteNote: nota eliminada');
  }
}
