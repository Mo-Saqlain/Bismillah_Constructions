class Project {
  final String id;
  final String name;
  final DateTime createdAt;

  /// Free-text client name. Replaces the previous customer-FK relation; the
  /// user explicitly does NOT want a separate Customer / Client entity.
  final String? clientName;

  final String? siteAddress;
  final double? budget;
  final String? projectManager;

  /// Client's WhatsApp number for the post-transaction send prompt on
  /// project receipts. Free-text; normalized to international format at
  /// send time. Optional — a receipt with no number just skips the prompt.
  final String? whatsapp;

  /// v14: owner-entered rough progress estimate (0..100). Intentionally not
  /// derived from BOQ / quantities — this is a gut-feel number used for
  /// the dashboard progress bar and forecasting context.
  final int completionPercent;

  /// 1 = archived (hidden from lists). There is no longer a way to archive
  /// from the UI — projects are never closed — but legacy archived rows
  /// can still be unarchived.
  final int isArchived;
  final DateTime? archivedAt;

  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    this.clientName,
    this.siteAddress,
    this.budget,
    this.projectManager,
    this.whatsapp,
    this.completionPercent = 0,
    this.isArchived = 0,
    this.archivedAt,
  });

  bool get archived => isArchived == 1;

  // `model` and `status` are NOT NULL columns (locally and on Supabase) left
  // over from the With-Material / Labour-Rate split and project closing.
  // Every project is now treated the same, so they're written as constants
  // and never read.
  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'model': 'withMaterial',
        'status': 'active',
        'created_at': createdAt.toUtc().toIso8601String(),
        'client_name': clientName,
        'site_address': siteAddress,
        'budget': budget,
        'project_manager': projectManager,
        'whatsapp': whatsapp,
        'completion_percent': completionPercent,
        'is_archived': isArchived,
        'archived_at': archivedAt?.toUtc().toIso8601String(),
      };

  factory Project.fromMap(Map<String, Object?> m) => Project(
        id: m['id'] as String,
        name: m['name'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
        clientName: m['client_name'] as String?,
        siteAddress: m['site_address'] as String?,
        budget: (m['budget'] as num?)?.toDouble(),
        projectManager: m['project_manager'] as String?,
        whatsapp: m['whatsapp'] as String?,
        completionPercent: (m['completion_percent'] as num?)?.toInt() ?? 0,
        isArchived: (m['is_archived'] as int?) ?? 0,
        archivedAt: m['archived_at'] == null
            ? null
            : DateTime.parse(m['archived_at'] as String),
      );

  Project copyWith({
    String? name,
    String? clientName,
    String? siteAddress,
    double? budget,
    String? projectManager,
    String? whatsapp,
    int? completionPercent,
    int? isArchived,
    DateTime? archivedAt,
  }) =>
      Project(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        clientName: clientName ?? this.clientName,
        siteAddress: siteAddress ?? this.siteAddress,
        budget: budget ?? this.budget,
        projectManager: projectManager ?? this.projectManager,
        whatsapp: whatsapp ?? this.whatsapp,
        completionPercent: completionPercent ?? this.completionPercent,
        isArchived: isArchived ?? this.isArchived,
        archivedAt: archivedAt ?? this.archivedAt,
      );
}
