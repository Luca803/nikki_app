import 'package:uuid/uuid.dart';

/// A single diary note. [entryDate] is the local calendar day (date-only);
/// [createdAt] and [updatedAt] are UTC instants.
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.body,
    required this.entryDate,
    required this.createdAt,
    required this.updatedAt,
    required this.deleted,
  });

  factory Note.create({DateTime? now}) {
    final t = now ?? DateTime.now();
    final local = t.toLocal();
    return Note(
      id: const Uuid().v4(),
      title: '',
      body: '',
      entryDate: DateTime(local.year, local.month, local.day),
      createdAt: t.toUtc(),
      updatedAt: t.toUtc(),
      deleted: false,
    );
  }

  factory Note.fromJson(Map<dynamic, dynamic> json) {
    final parts = (json['entryDate'] as String).split('-');
    return Note(
      id: json['id'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      entryDate: DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      ),
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool,
    );
  }

  final String id;
  final String title;
  final String body;
  final DateTime entryDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;

  Note copyWith({
    String? title,
    String? body,
    DateTime? entryDate,
    DateTime? updatedAt,
    bool? deleted,
  }) => Note(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    entryDate: entryDate ?? this.entryDate,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
  );

  bool get isEmpty => title.trim().isEmpty && body.trim().isEmpty;

  Map<String, dynamic> toJson() {
    String two(int v) => v.toString().padLeft(2, '0');
    final y = entryDate.year.toString().padLeft(4, '0');
    return {
      'id': id,
      'title': title,
      'body': body,
      'entryDate': '$y-${two(entryDate.month)}-${two(entryDate.day)}',
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'deleted': deleted,
    };
  }
}
