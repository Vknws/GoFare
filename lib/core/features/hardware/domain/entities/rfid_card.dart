class RFIDCard {
  final String id;
  final String cardType; // 'student', 'senior', 'regular', 'employee'
  final String? passengerId;
  final String? passengerName;
  final bool isActive;
  final DateTime registeredAt;
  final DateTime lastUsed;
  final Map<String, dynamic>? metadata;

  const RFIDCard({
    required this.id,
    required this.cardType,
    this.passengerId,
    this.passengerName,
    required this.isActive,
    required this.registeredAt,
    required this.lastUsed,
    this.metadata,
  });

  factory RFIDCard.fromJson(Map<String, dynamic> json) {
    return RFIDCard(
      id: json['id'] as String,
      cardType: json['card_type'] as String,
      passengerId: json['passenger_id'] as String?,
      passengerName: json['passenger_name'] as String?,
      isActive: json['is_active'] as bool,
      registeredAt: DateTime.parse(json['registered_at']),
      lastUsed: DateTime.parse(json['last_used']),
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'card_type': cardType,
      'passenger_id': passengerId,
      'passenger_name': passengerName,
      'is_active': isActive,
      'registered_at': registeredAt.toIso8601String(),
      'last_used': lastUsed.toIso8601String(),
      'metadata': metadata,
    };
  }

  /// Create a copy with updated fields
  RFIDCard copyWith({
    String? id,
    String? cardType,
    String? passengerId,
    String? passengerName,
    bool? isActive,
    DateTime? registeredAt,
    DateTime? lastUsed,
    Map<String, dynamic>? metadata,
  }) {
    return RFIDCard(
      id: id ?? this.id,
      cardType: cardType ?? this.cardType,
      passengerId: passengerId ?? this.passengerId,
      passengerName: passengerName ?? this.passengerName,
      isActive: isActive ?? this.isActive,
      registeredAt: registeredAt ?? this.registeredAt,
      lastUsed: lastUsed ?? this.lastUsed,
      metadata: metadata ?? this.metadata,
    );
  }

  /// Get card type display name
  String get cardTypeDisplay {
    switch (cardType.toLowerCase()) {
      case 'student':
        return 'Student Card';
      case 'senior':
        return 'Senior Citizen Card';
      case 'regular':
        return 'Regular Card';
      case 'employee':
        return 'Employee Card';
      default:
        return 'Unknown Card';
    }
  }

  /// Get card type color for UI
  String get cardTypeColor {
    switch (cardType.toLowerCase()) {
      case 'student':
        return 'blue';
      case 'senior':
        return 'green';
      case 'regular':
        return 'gray';
      case 'employee':
        return 'purple';
      default:
        return 'black';
    }
  }

  /// Get card type icon for UI
  String get cardTypeIcon {
    switch (cardType.toLowerCase()) {
      case 'student':
        return '🎓';
      case 'senior':
        return '👴';
      case 'regular':
        return '💳';
      case 'employee':
        return '👨‍💼';
      default:
        return '❓';
    }
  }

  /// Check if card is recently used (within last 24 hours)
  bool get isRecentlyUsed {
    final now = DateTime.now();
    final difference = now.difference(lastUsed);
    return difference.inHours < 24;
  }

  /// Get formatted last used time
  String get formattedLastUsed {
    final now = DateTime.now();
    final difference = now.difference(lastUsed);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  /// Get formatted registration date
  String get formattedRegisteredAt {
    return '${registeredAt.day}/${registeredAt.month}/${registeredAt.year}';
  }

  /// Get masked card ID for display
  String get maskedId {
    if (id.length <= 4) return id;
    return '****${id.substring(id.length - 4)}';
  }

  /// Get full card ID for internal use
  String get fullId => id;

  /// Check if card belongs to a passenger
  bool get hasPassenger => passengerId != null && passengerName != null;

  /// Get passenger display name
  String get passengerDisplayName {
    if (passengerName != null) return passengerName!;
    if (passengerId != null) return 'Passenger $passengerId';
    return 'Unassigned Card';
  }

  @override
  String toString() {
    return 'RFIDCard(id: $maskedId, type: $cardType, passenger: $passengerDisplayName, active: $isActive)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RFIDCard && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
