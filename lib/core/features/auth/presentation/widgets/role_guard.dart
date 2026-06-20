import 'package:flutter/material.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/domain/services/auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// Widget that conditionally renders content based on user permissions
class RoleGuard extends StatefulWidget {
  final Widget child;
  final List<String> requiredPermissions;
  final Widget? fallback;
  final bool
      requireAll; // If true, user must have ALL permissions; if false, ANY permission

  const RoleGuard({
    super.key,
    required this.child,
    required this.requiredPermissions,
    this.fallback,
    this.requireAll = true,
  });

  @override
  State<RoleGuard> createState() => _RoleGuardState();
}

class _RoleGuardState extends State<RoleGuard> {
  late final AuthService _authService;
  bool _hasPermission = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _authService = SupabaseAuthService(
      SupabaseUserRepository(),
      SupabaseClientService.client,
    );
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    try {
      if (widget.requireAll) {
        // User must have ALL required permissions
        for (final permission in widget.requiredPermissions) {
          final hasPermission = await _authService.hasPermission(permission);
          if (!hasPermission) {
            setState(() {
              _hasPermission = false;
              _isLoading = false;
            });
            return;
          }
        }
        setState(() {
          _hasPermission = true;
          _isLoading = false;
        });
      } else {
        // User must have ANY of the required permissions
        for (final permission in widget.requiredPermissions) {
          final hasPermission = await _authService.hasPermission(permission);
          if (hasPermission) {
            setState(() {
              _hasPermission = true;
              _isLoading = false;
            });
            return;
          }
        }
        setState(() {
          _hasPermission = false;
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _hasPermission = false;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_hasPermission) {
      return widget.child;
    }

    return widget.fallback ?? _buildDefaultFallback();
  }

  Widget _buildDefaultFallback() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline,
              size: 64,
              color: AppColors.coolGray,
            ),
            const SizedBox(height: 16),
            const Text(
              'Access Denied',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.darkGray,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'You do not have permission to access this feature.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.coolGray,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepBlue,
                foregroundColor: Colors.white,
              ),
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Convenience widgets for common role checks
class AdminOnly extends StatelessWidget {
  final Widget child;
  final Widget? fallback;

  const AdminOnly({
    super.key,
    required this.child,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return RoleGuard(
      requiredPermissions: ['admin.dashboard'],
      fallback: fallback,
      child: child,
    );
  }
}

class OperatorOnly extends StatelessWidget {
  final Widget child;
  final Widget? fallback;

  const OperatorOnly({
    super.key,
    required this.child,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return RoleGuard(
      requiredPermissions: ['operator.dashboard'],
      fallback: fallback,
      child: child,
    );
  }
}

class PassengerOnly extends StatelessWidget {
  final Widget child;
  final Widget? fallback;

  const PassengerOnly({
    super.key,
    required this.child,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    return RoleGuard(
      requiredPermissions: ['passenger.dashboard'],
      fallback: fallback,
      child: child,
    );
  }
}

/// Widget that shows different content based on user role
class RoleBasedWidget extends StatefulWidget {
  final Widget adminChild;
  final Widget operatorChild;
  final Widget passengerChild;
  final Widget? loadingChild;

  const RoleBasedWidget({
    super.key,
    required this.adminChild,
    required this.operatorChild,
    required this.passengerChild,
    this.loadingChild,
  });

  @override
  State<RoleBasedWidget> createState() => _RoleBasedWidgetState();
}

class _RoleBasedWidgetState extends State<RoleBasedWidget> {
  late final AuthService _authService;
  String? _userRole;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _authService = SupabaseAuthService(
      SupabaseUserRepository(),
      SupabaseClientService.client,
    );
    _loadUserRole();
  }

  Future<void> _loadUserRole() async {
    try {
      final user = await _authService.getCurrentUser();
      setState(() {
        _userRole = user?.userRole;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _userRole = null;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return widget.loadingChild ??
          const Center(
            child: CircularProgressIndicator(),
          );
    }

    switch (_userRole) {
      case 'Admin':
        return widget.adminChild;
      case 'Transport Operator':
        return widget.operatorChild;
      case 'Passenger':
        return widget.passengerChild;
      default:
        return const Center(
          child: Text('Unknown user role'),
        );
    }
  }
}
