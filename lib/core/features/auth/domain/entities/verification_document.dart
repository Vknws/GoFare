/// Entity representing a verification document uploaded by a user
/// for discount eligibility (student, senior citizen, PWD)
class VerificationDocument {
  final String id;
  final String userId;
  final String
      documentType; // 'pwd_id', 'senior_id', 'student_id', 'matriculation_form'
  final String documentUrl; // URL to the file in Supabase Storage
  final String originalFileName;
  final String
      passengerType; // 'Student', 'Senior Citizen', 'Person with Disability'
  final String? verificationStatus; // 'Pending', 'Approved', 'Rejected'
  final String? rejectionReason;
  final DateTime uploadedAt;
  final DateTime? verifiedAt;
  final String? verifiedBy; // Admin user ID who verified the document

  const VerificationDocument({
    required this.id,
    required this.userId,
    required this.documentType,
    required this.documentUrl,
    required this.originalFileName,
    required this.passengerType,
    this.verificationStatus = 'Pending',
    this.rejectionReason,
    required this.uploadedAt,
    this.verifiedAt,
    this.verifiedBy,
  });

  VerificationDocument copyWith({
    String? id,
    String? userId,
    String? documentType,
    String? documentUrl,
    String? originalFileName,
    String? passengerType,
    String? verificationStatus,
    String? rejectionReason,
    DateTime? uploadedAt,
    DateTime? verifiedAt,
    String? verifiedBy,
  }) {
    return VerificationDocument(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      documentType: documentType ?? this.documentType,
      documentUrl: documentUrl ?? this.documentUrl,
      originalFileName: originalFileName ?? this.originalFileName,
      passengerType: passengerType ?? this.passengerType,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      verifiedBy: verifiedBy ?? this.verifiedBy,
    );
  }

  factory VerificationDocument.fromMap(Map<String, dynamic> map) {
    return VerificationDocument(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      documentType: map['document_type'] as String,
      documentUrl: map['document_url'] as String,
      originalFileName: map['original_file_name'] as String,
      passengerType: map['passenger_type'] as String,
      verificationStatus: map['verification_status'] as String?,
      rejectionReason: map['rejection_reason'] as String?,
      uploadedAt: DateTime.parse(map['uploaded_at'] as String),
      verifiedAt: map['verified_at'] != null
          ? DateTime.parse(map['verified_at'] as String)
          : null,
      verifiedBy: map['verified_by'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'document_type': documentType,
      'document_url': documentUrl,
      'original_file_name': originalFileName,
      'passenger_type': passengerType,
      'verification_status': verificationStatus,
      'rejection_reason': rejectionReason,
      'uploaded_at': uploadedAt.toIso8601String(),
      'verified_at': verifiedAt?.toIso8601String(),
      'verified_by': verifiedBy,
    };
  }

  /// Returns a user-friendly label for the document type
  String get documentTypeLabel {
    switch (documentType) {
      case 'pwd_id':
        return 'PWD ID';
      case 'senior_id':
        return 'Senior Citizen ID';
      case 'student_id':
        return 'Student ID';
      case 'matriculation_form':
        return 'Matriculation Form';
      default:
        return documentType;
    }
  }

  /// Returns true if the document has been approved
  bool get isApproved => verificationStatus == 'Approved';

  /// Returns true if the document is still pending verification
  bool get isPending => verificationStatus == 'Pending';

  /// Returns true if the document was rejected
  bool get isRejected => verificationStatus == 'Rejected';
}
