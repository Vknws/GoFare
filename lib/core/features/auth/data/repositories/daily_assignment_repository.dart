import 'package:go_fare/core/features/auth/domain/entities/daily_assignment_log.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

/// Repository for daily assignment log operations
class DailyAssignmentRepository {
  static const String _table = 'daily_assignment_log';

  /// Create a new daily assignment log entry
  Future<DailyAssignmentLog> createAssignment({
    required String driverName,
    required String paoName,
    required String vehicleNumber,
    String? operatorId,
  }) async {
    try {
      print('DailyAssignmentRepository: Creating daily assignment log...');
      print('DailyAssignmentRepository: Driver: $driverName');
      print('DailyAssignmentRepository: PAO: $paoName');
      print('DailyAssignmentRepository: Vehicle: $vehicleNumber');
      print('DailyAssignmentRepository: Operator ID: $operatorId');
      print('DailyAssignmentRepository: Table name: $_table');

      final assignmentData = {
        'driver_name': driverName.trim(),
        'pao_name': paoName.trim(),
        'vehicle_number': vehicleNumber.trim().toUpperCase(),
        if (operatorId != null) 'operator_id': operatorId,
        'assigned_at': DateTime.now().toIso8601String(),
      };

      print('DailyAssignmentRepository: Assignment data: $assignmentData');

      final response = await SupabaseClientService.client
          .from(_table)
          .insert(assignmentData)
          .select()
          .single();

      print('DailyAssignmentRepository: ✅ Daily assignment log created successfully');
      print('DailyAssignmentRepository: Response: $response');
      
      return DailyAssignmentLog.fromMap(response);
    } catch (e, stackTrace) {
      print('DailyAssignmentRepository: ❌ Error creating daily assignment log: $e');
      print('DailyAssignmentRepository: Stack trace: $stackTrace');
      
      // Check for specific error types
      if (e.toString().contains('relation') && e.toString().contains('does not exist')) {
        throw Exception('Database table "$_table" does not exist. Please run the migration SQL file.');
      } else if (e.toString().contains('permission denied') || e.toString().contains('RLS')) {
        throw Exception('Permission denied. Please check Row Level Security (RLS) policies for table "$_table".');
      } else if (e.toString().contains('violates foreign key constraint')) {
        throw Exception('Invalid operator_id. The operator user does not exist in the users table.');
      }
      
      rethrow;
    }
  }

  /// Get all daily assignment logs
  Future<List<DailyAssignmentLog>> getAllAssignments({
    int? limit,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = SupabaseClientService.client.from(_table).select('*');

      if (startDate != null) {
        query = query.gte('assigned_at', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('assigned_at', endDate.toIso8601String());
      }

      final response = await query
          .order('assigned_at', ascending: false)
          .limit(limit ?? 1000);

      return (response as List)
          .map((item) => DailyAssignmentLog.fromMap(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      print('DailyAssignmentRepository: ❌ Error getting assignments: $e');
      rethrow;
    }
  }

  /// Get assignments for a specific operator
  Future<List<DailyAssignmentLog>> getAssignmentsByOperator(String operatorId) async {
    try {
      final response = await SupabaseClientService.client
          .from(_table)
          .select('*')
          .eq('operator_id', operatorId)
          .order('assigned_at', ascending: false);

      return (response as List)
          .map((item) => DailyAssignmentLog.fromMap(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      print('DailyAssignmentRepository: ❌ Error getting assignments by operator: $e');
      rethrow;
    }
  }

  /// Get today's assignments
  Future<List<DailyAssignmentLog>> getTodayAssignments() async {
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final response = await SupabaseClientService.client
          .from(_table)
          .select('*')
          .gte('assigned_at', startOfDay.toIso8601String())
          .lt('assigned_at', endOfDay.toIso8601String())
          .order('assigned_at', ascending: false);

      return (response as List)
          .map((item) => DailyAssignmentLog.fromMap(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      print('DailyAssignmentRepository: ❌ Error getting today\'s assignments: $e');
      rethrow;
    }
  }

  /// Get assignments for a specific vehicle
  Future<List<DailyAssignmentLog>> getAssignmentsByVehicle(String vehicleNumber) async {
    try {
      final response = await SupabaseClientService.client
          .from(_table)
          .select('*')
          .eq('vehicle_number', vehicleNumber.toUpperCase())
          .order('assigned_at', ascending: false);

      return (response as List)
          .map((item) => DailyAssignmentLog.fromMap(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      print('DailyAssignmentRepository: ❌ Error getting assignments by vehicle: $e');
      rethrow;
    }
  }
}

