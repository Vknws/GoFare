class AppUser {
  final String id;
  final String email;
  final String? phoneNumber;
  final String? fullName;
  final String userRole; // Passenger, Admin, Transport Operator
  final String?
      passengerType; // Regular, Student, Senior Citizen, Person with Disability (only for passengers)
  final String?
      discountVerificationStatus; // Pending, Approved, Rejected (for students, seniors, PWD)
  final DateTime? dateOfBirth;
  final DateTime createdAt;

  const AppUser({
    required this.id,
    required this.email,
    this.phoneNumber,
    this.fullName,
    required this.userRole,
    this.passengerType,
    this.discountVerificationStatus,
    this.dateOfBirth,
    required this.createdAt,
  });

  AppUser copyWith({
    String? id,
    String? email,
    String? phoneNumber,
    String? fullName,
    String? userRole,
    String? passengerType,
    String? discountVerificationStatus,
    DateTime? dateOfBirth,
    DateTime? createdAt,
  }) {
    return AppUser(
      id: id ?? this.id,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      fullName: fullName ?? this.fullName,
      userRole: userRole ?? this.userRole,
      passengerType: passengerType ?? this.passengerType,
      discountVerificationStatus:
          discountVerificationStatus ?? this.discountVerificationStatus,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      id: map['id'] as String,
      email: map['email'] as String,
      phoneNumber: map['phone_number'] as String?,
      fullName: map['full_name'] as String?,
      userRole: map['user_role'] as String,
      passengerType: map['passenger_type'] as String?,
      discountVerificationStatus:
          map['discount_verification_status'] as String?,
      dateOfBirth: map['date_of_birth'] != null
          ? DateTime.parse(map['date_of_birth'] as String)
          : null,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'email': email,
      'phone_number': phoneNumber,
      'full_name': fullName,
      'user_role': userRole,
      'passenger_type': passengerType,
      'discount_verification_status': discountVerificationStatus,
      'date_of_birth': dateOfBirth?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  /// Returns true if user has a discount (student, senior, PWD)
  bool get hasDiscount => passengerType != null && passengerType != 'Regular';

  /// Returns true if discount is approved
  bool get isDiscountApproved => discountVerificationStatus == 'Approved';

  /// Returns true if discount verification is pending
  bool get isDiscountPending => discountVerificationStatus == 'Pending';

  /// Returns true if discount was rejected
  bool get isDiscountRejected => discountVerificationStatus == 'Rejected';
}
