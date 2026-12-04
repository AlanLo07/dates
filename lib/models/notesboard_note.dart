class NotesboardNote {
  final String id;
  final String message;
  final String author;
  final String emoji;
  final DateTime createdAt;
  final DateTime updatedAt;

  const NotesboardNote({
    required this.id,
    required this.message,
    required this.author,
    required this.emoji,
    required this.createdAt,
    required this.updatedAt,
  });

  factory NotesboardNote.fromJson(Map<String, dynamic> json) {
    return NotesboardNote(
      id: (json['id'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      emoji: (json['emoji'] ?? '💝').toString(),
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
    );
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return DateTime.now();
      }
    }
    return DateTime.now();
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'message': message,
      'author': author,
      'emoji': emoji,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  NotesboardNote copyWith({
    String? id,
    String? message,
    String? author,
    String? emoji,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return NotesboardNote(
      id: id ?? this.id,
      message: message ?? this.message,
      author: author ?? this.author,
      emoji: emoji ?? this.emoji,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() =>
      'NotesboardNote(id: $id, message: $message, author: $author, emoji: $emoji)';
}
