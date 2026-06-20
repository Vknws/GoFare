/// Philippine LTFRB fare rounding: nearest 25 centavos
/// (whole peso, ₱0.25, ₱0.50, ₱0.75).
///
/// Examples: 9.60 → 9.50, 8.30 → 8.25.
double roundToLtfrbFare(double amount) {
  if (amount <= 0) return 0.0;
  final centavos = (amount * 100).round();
  final roundedCentavos = (centavos / 25).round() * 25;
  return roundedCentavos / 100.0;
}
