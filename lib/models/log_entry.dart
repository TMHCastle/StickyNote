class LogEntry {
  final String id;
  final String title;
  final bool done;
  final String category;
  final int? color;
  final int? backgroundColor;
  final DateTime createdAt;

  LogEntry({
    required this.id,
    required this.title,
    this.done = false,
    this.category = '默认',
    this.color,
    this.backgroundColor,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// 注意：`color ?? this.color` 这种写法**无法把颜色清空**（传 null 等于不修改）。
  /// 想还原成默认配色时必须显式传 [clearColor] / [clearBackgroundColor]。
  LogEntry copyWith({
    String? title,
    bool? done,
    String? category,
    int? color,
    int? backgroundColor,
    DateTime? createdAt,
    bool clearColor = false,
    bool clearBackgroundColor = false,
  }) {
    return LogEntry(
      id: id,
      title: title ?? this.title,
      done: done ?? this.done,
      category: category ?? this.category,
      color: clearColor ? null : (color ?? this.color),
      backgroundColor:
          clearBackgroundColor ? null : (backgroundColor ?? this.backgroundColor),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
        'category': category,
        'color': color,
        'backgroundColor': backgroundColor,
        'createdAt': createdAt.toIso8601String(),
      };

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    final rawCreatedAt = json['createdAt'];
    DateTime? createdAt;
    if (rawCreatedAt is String) {
      createdAt = DateTime.tryParse(rawCreatedAt);
    }
    return LogEntry(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      done: json['done'] == true,
      category: (json['category'] ?? '默认').toString(),
      color: json['color'] is int ? json['color'] as int : null,
      backgroundColor:
          json['backgroundColor'] is int ? json['backgroundColor'] as int : null,
      createdAt: createdAt,
    );
  }
}
