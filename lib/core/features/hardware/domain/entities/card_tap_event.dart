class CardTapEvent {
  final String cardId;
  final String cardType;
  final DateTime timestamp;
  final String? tapType; // 'tap_in', 'tap_out'
  final String? vehicleId;
  final String? location;
  final String? readerId;
  final double? latitude;
  final double? longitude;
  final DateTime? gpsTimestamp;
  final Map<String, dynamic>? metadata;

  const CardTapEvent({
    required this.cardId,
    required this.cardType,
    required this.timestamp,
    this.tapType,
    this.vehicleId,
    this.location,
    this.readerId,
    this.latitude,
    this.longitude,
    this.gpsTimestamp,
    this.metadata,
  });

  factory CardTapEvent.fromJson(Map<String, dynamic> json) {
    final gpsData = json['gps'] as Map<String, dynamic>?;
    final latitude = (gpsData?['latitude'] as num?)?.toDouble();
    final longitude = (gpsData?['longitude'] as num?)?.toDouble();
    DateTime? gpsTimestamp;
    final gpsTimestampValue = gpsData?['timestamp'] as String?;
    if (gpsTimestampValue != null && gpsTimestampValue.isNotEmpty) {
      gpsTimestamp = DateTime.tryParse(gpsTimestampValue);
    }

    return CardTapEvent(
      cardId: json['card_id'] as String,
      cardType: json['card_type'] as String,
      timestamp: DateTime.parse(json['timestamp']),
      tapType: json['tap_type'] as String?,
      vehicleId: json['vehicle_id'] as String?,
      location: json['location'] as String?,
      readerId: json['reader_id'] as String?,
      latitude: latitude,
      longitude: longitude,
      gpsTimestamp: gpsTimestamp,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    final map = {
      'card_id': cardId,
      'card_type': cardType,
      'timestamp': timestamp.toIso8601String(),
      'tap_type': tapType,
      'vehicle_id': vehicleId,
      'location': location,
      'reader_id': readerId,
      'metadata': metadata,
      if (latitude != null && longitude != null)
        'gps': {
          'latitude': latitude,
          'longitude': longitude,
          if (gpsTimestamp != null)
            'timestamp': gpsTimestamp!.toIso8601String(),
        },
    };

    map.removeWhere((key, value) => value == null);
    return map;
  }

  /// Get tap type display name
  String get tapTypeDisplay {
    switch (tapType?.toLowerCase()) {
      case 'tap_in':
        return 'Tap In';
      case 'tap_out':
        return 'Tap Out';
      default:
        return 'Card Read';
    }
  }

  /// Get tap type color for UI
  String get tapTypeColor {
    switch (tapType?.toLowerCase()) {
      case 'tap_in':
        return 'green';
      case 'tap_out':
        return 'red';
      default:
        return 'blue';
    }
  }

  /// Get tap type icon for UI
  String get tapTypeIcon {
    switch (tapType?.toLowerCase()) {
      case 'tap_in':
        return '📥';
      case 'tap_out':
        return '📤';
      default:
        return '💳';
    }
  }

  /// Get formatted timestamp
  String get formattedTimestamp {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year} ${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}';
    }
  }

  /// Get full timestamp string
  String get fullTimestamp {
    return '${timestamp.day}/${timestamp.month}/${timestamp.year} ${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}:${timestamp.second.toString().padLeft(2, '0')}';
  }

  /// Get location display name
  String get locationDisplay {
    if (location != null) return location!;
    if (vehicleId != null) return 'Vehicle $vehicleId';
    return 'Unknown Location';
  }

  /// Get reader display name
  String get readerDisplay {
    if (readerId != null) return 'Reader $readerId';
    return 'Unknown Reader';
  }

  /// Check if this is a tap in event
  bool get isTapIn => tapType?.toLowerCase() == 'tap_in';

  /// Check if this is a tap out event
  bool get isTapOut => tapType?.toLowerCase() == 'tap_out';

  /// Check if this is a recent event (within last 5 minutes)
  bool get isRecent {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    return difference.inMinutes < 5;
  }

  /// Get event summary for display
  String get eventSummary {
    final parts = <String>[];

    parts.add(tapTypeDisplay);
    if (location != null) parts.add('at $location');
    if (vehicleId != null) parts.add('(Vehicle $vehicleId)');
    parts.add(formattedTimestamp);

    return parts.join(' ');
  }

  @override
  String toString() {
    return 'CardTapEvent(card: $cardId, type: $tapTypeDisplay, location: $locationDisplay, time: $formattedTimestamp)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardTapEvent &&
        other.cardId == cardId &&
        other.timestamp == timestamp &&
        other.tapType == tapType;
  }

  @override
  int get hashCode {
    return cardId.hashCode ^ timestamp.hashCode ^ tapType.hashCode;
  }
}
