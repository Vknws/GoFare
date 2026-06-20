import 'dart:typed_data';
import 'package:go_fare/core/features/auth/domain/entities/verification_document.dart';
import 'package:go_fare/core/features/auth/domain/repositories/verification_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:uuid/uuid.dart';
import 'package:path/path.dart' as path;

class SupabaseVerificationRepository implements VerificationRepository {
  static const String _table = 'verification_documents';
  static const String _bucket = 'verification-documents';
  final _uuid = const Uuid();

  @override
  Future<VerificationDocument> uploadDocument({
    required String userId,
    required Uint8List fileBytes,
    required String fileName,
    required String documentType,
    required String passengerType,
  }) async {
    try {
      // Generate unique file name
      final fileExtension = path.extension(fileName);
      final uniqueFileName =
          '${userId}_${documentType}_${DateTime.now().millisecondsSinceEpoch}$fileExtension';
      final filePath = '$userId/$uniqueFileName';

      // Upload file to Supabase Storage using bytes
      await SupabaseClientService.client.storage
          .from(_bucket)
          .uploadBinary(filePath, fileBytes);

      // Get public URL for the uploaded file
      final fileUrl = SupabaseClientService.client.storage
          .from(_bucket)
          .getPublicUrl(filePath);

      // Create document record
      final document = VerificationDocument(
        id: _uuid.v4(),
        userId: userId,
        documentType: documentType,
        documentUrl: fileUrl,
        originalFileName: fileName,
        passengerType: passengerType,
        verificationStatus: 'Pending',
        uploadedAt: DateTime.now(),
      );

      // Save metadata to database
      final response = await SupabaseClientService.client
          .from(_table)
          .insert(document.toMap())
          .select()
          .single();

      return VerificationDocument.fromMap(response);
    } catch (e) {
      throw Exception('Failed to upload document: $e');
    }
  }

  @override
  Future<List<VerificationDocument>> getUserDocuments(String userId) async {
    try {
      print(
          'SupabaseVerificationRepository: Fetching documents for user: $userId');

      final response = await SupabaseClientService.client
          .from(_table)
          .select()
          .eq('user_id', userId)
          .order('uploaded_at', ascending: false);

      print(
          'SupabaseVerificationRepository: Raw response type: ${response.runtimeType}');
      print(
          'SupabaseVerificationRepository: Response length: ${(response as List).length}');

      final responseList = response as List;
      print(
          'SupabaseVerificationRepository: Found ${responseList.length} documents');
      if (responseList.isNotEmpty) {
        print(
            'SupabaseVerificationRepository: First document: ${responseList.first}');
      }

      final documents = responseList.map((data) {
        try {
          return VerificationDocument.fromMap(data);
        } catch (e) {
          print('SupabaseVerificationRepository: Error parsing document: $e');
          print('SupabaseVerificationRepository: Document data: $data');
          rethrow;
        }
      }).toList();

      return documents;
    } catch (e, stackTrace) {
      print(
          'SupabaseVerificationRepository: Error fetching user documents: $e');
      print('SupabaseVerificationRepository: Stack trace: $stackTrace');
      throw Exception('Failed to get user documents: $e');
    }
  }

  @override
  Future<List<VerificationDocument>> getDocumentsByType(
    String userId,
    String passengerType,
  ) async {
    try {
      final response = await SupabaseClientService.client
          .from(_table)
          .select()
          .eq('user_id', userId)
          .eq('passenger_type', passengerType)
          .order('uploaded_at', ascending: false);

      return (response as List)
          .map((data) => VerificationDocument.fromMap(data))
          .toList();
    } catch (e) {
      throw Exception('Failed to get documents by type: $e');
    }
  }

  @override
  Future<void> deleteDocument(String documentId) async {
    try {
      // Get document to find the file URL
      final doc = await SupabaseClientService.client
          .from(_table)
          .select()
          .eq('id', documentId)
          .single();

      final document = VerificationDocument.fromMap(doc);

      // Extract file path from URL
      final uri = Uri.parse(document.documentUrl);
      final filePath = uri.pathSegments.skip(3).join('/');

      // Delete from storage
      await SupabaseClientService.client.storage
          .from(_bucket)
          .remove([filePath]);

      // Delete from database
      await SupabaseClientService.client
          .from(_table)
          .delete()
          .eq('id', documentId);
    } catch (e) {
      throw Exception('Failed to delete document: $e');
    }
  }

  @override
  Future<VerificationDocument> updateVerificationStatus({
    required String documentId,
    required String status,
    String? rejectionReason,
    required String verifiedBy,
    bool clearVerificationData =
        false, // If true, clears verified_at and rejection_reason
  }) async {
    try {
      final updateData = <String, dynamic>{
        'verification_status': status,
        'verified_by': verifiedBy,
      };

      // If clearing verification (e.g., revoking), set verified_at to null and clear rejection_reason
      if (clearVerificationData) {
        updateData['verified_at'] = null;
        updateData['rejection_reason'] = null;
      } else {
        // Otherwise, set verified_at to now and optionally set rejection_reason
        updateData['verified_at'] = DateTime.now().toIso8601String();
        if (rejectionReason != null) {
          updateData['rejection_reason'] = rejectionReason;
        }
      }

      final response = await SupabaseClientService.client
          .from(_table)
          .update(updateData)
          .eq('id', documentId)
          .select()
          .single();

      return VerificationDocument.fromMap(response);
    } catch (e) {
      throw Exception('Failed to update verification status: $e');
    }
  }
}
