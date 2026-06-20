/// Application-wide enum constants that match Supabase database enums
///
/// These values MUST match EXACTLY with Supabase enum values
/// including capitalization

class UserRole {
  static const String passenger = 'Passenger';
  static const String admin = 'Admin';
  static const String transportOperator = 'Transport Operator';

  static List<String> get all => [passenger, admin, transportOperator];
}

class PassengerType {
  static const String regular = 'Regular';
  static const String student = 'Student';
  static const String seniorCitizen = 'Senior Citizen';
  static const String pwd = 'Person with Disability';

  static List<String> get all => [regular, student, seniorCitizen, pwd];

  /// Returns true if this passenger type qualifies for discount
  static bool hasDiscount(String? type) {
    return type != null && type != regular;
  }
}

class VerificationStatus {
  static const String pending = 'Pending';
  static const String approved = 'Approved';
  static const String rejected = 'Rejected';

  static List<String> get all => [pending, approved, rejected];
}

class AdminRole {
  static const String superAdmin = 'Super Admin';
  static const String verifier = 'Verifier';
  static const String financeAdmin = 'Finance Admin';

  static List<String> get all => [superAdmin, verifier, financeAdmin];
}

class DocumentType {
  static const String pwdId = 'pwd_id';
  static const String seniorId = 'senior_id';
  static const String studentId = 'student_id';
  static const String matriculationForm = 'matriculation_form';

  static List<String> get all =>
      [pwdId, seniorId, studentId, matriculationForm];
}
