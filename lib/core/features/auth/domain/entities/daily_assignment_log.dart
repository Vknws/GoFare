/// Daily Assignment Log Entity
///
/// Represents a daily assignment record in the database
class DailyAssignmentLog {
  final String? id; // Auto-generated UUID from database
  final String driverName;
  final String paoName;
  final String vehicleNumber;
  final String? operatorId; // ID of the transport operator who created the assignment
  final DateTime assignedAt; // Timestamp when assignment was created
  final DateTime? createdAt; // Database timestamp
  final DateTime? updatedAt; // Database timestamp

  const DailyAssignmentLog({
    this.id,
    required this.driverName,
    required this.paoName,
    required this.vehicleNumber,
    this.operatorId,
    required this.assignedAt,
    this.createdAt,
    this.updatedAt,
  });

  /// Create from database map
  factory DailyAssignmentLog.fromMap(Map<String, dynamic> map) {
    return DailyAssignmentLog(
      id: map['id'] as String?,
      driverName: map['driver_name'] as String,
      paoName: map['pao_name'] as String,
      vehicleNumber: map['vehicle_number'] as String,
      operatorId: map['operator_id'] as String?,
      assignedAt: DateTime.parse(map['assigned_at'] as String),
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  /// Convert to database map
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'driver_name': driverName,
      'pao_name': paoName,
      'vehicle_number': vehicleNumber,
      if (operatorId != null) 'operator_id': operatorId,
      'assigned_at': assignedAt.toIso8601String(),
    };
  }

  /// Create a copy with updated values
  DailyAssignmentLog copyWith({
    String? id,
    String? driverName,
    String? paoName,
    String? vehicleNumber,
    String? operatorId,
    DateTime? assignedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DailyAssignmentLog(
      id: id ?? this.id,
      driverName: driverName ?? this.driverName,
      paoName: paoName ?? this.paoName,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      operatorId: operatorId ?? this.operatorId,
      assignedAt: assignedAt ?? this.assignedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

