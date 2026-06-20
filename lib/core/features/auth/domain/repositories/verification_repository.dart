import 'dart:typed_data';
import 'package:go_fare/core/features/auth/domain/entities/verification_document.dart';

/// Repository interface for managing verification documents
abstract class VerificationRepository {
  /// Uploads a verification document to storage and saves metadata to database
  Future<VerificationDocument> uploadDocument({
    required String userId,
    required Uint8List fileBytes,
    required String fileName,
    required String documentType,
    required String passengerType,
  });

  /// Gets all verification documents for a user
  Future<List<VerificationDocument>> getUserDocuments(String userId);

  /// Gets documents by passenger type
  Future<List<VerificationDocument>> getDocumentsByType(
    String userId,
    String passengerType,
  );

  /// Deletes a document (removes from storage and database)
  Future<void> deleteDocument(String documentId);

  /// Updates document verification status (admin only)
  Future<VerificationDocument> updateVerificationStatus({
    required String documentId,
    required String status,
    String? rejectionReason,
    required String verifiedBy,
    bool clearVerificationData = false, // If true, clears verified_at and rejection_reason
  });
}
