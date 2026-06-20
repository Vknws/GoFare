import 'dart:math';
import 'package:go_fare/core/features/fare/domain/services/fare_calculation_service.dart';
import 'package:go_fare/core/features/fare/data/services/fare_matrix_service_dock.dart';

/// Dock implementation of FareCalculationService
class FareCalculationServiceDock implements FareCalculationService {
  final FareMatrixServiceDock _fareMatrixService = FareMatrixServiceDock();

  @override
  Future<double> calculateFare(double distanceKm) async {
    final baseFare = await _fareMatrixService.getBaseFare();
    final ratePerKm = await _fareMatrixService.getRatePerKm();

    // Calculate fare: Base Fare + (Distance × Rate per KM)
    final fare = baseFare + (distanceKm * ratePerKm);

    // Ensure fare is not negative
    return max(0.0, fare);
  }

  @override
  double calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    // Haversine formula to calculate distance between two GPS coordinates
    const double earthRadiusKm = 6371.0;

    final double dLat = _degreesToRadians(lat2 - lat1);
    final double dLon = _degreesToRadians(lon2 - lon1);

    final double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    final double distanceKm = earthRadiusKm * c;

    return distanceKm;
  }

  double _degreesToRadians(double degrees) {
    return degrees * (pi / 180.0);
  }
}
