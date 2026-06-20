# 📚 GoFare Codebase Flow Guide
## Complete Guide for Defense Preparation

---

## 🏗️ **1. OVERALL ARCHITECTURE**

### **Architecture Pattern: Clean Architecture (3 Layers)**

Think of it like a **3-layer cake**:

```
┌─────────────────────────────────────┐
│   PRESENTATION LAYER (UI)           │  ← What users see
│   - Pages (screens)                 │
│   - Widgets (buttons, cards, etc.)  │
└─────────────────────────────────────┘
              ↓ calls ↓
┌─────────────────────────────────────┐
│   DOMAIN LAYER (Business Logic)     │  ← Rules of the app
│   - Entities (data models)          │
│   - Repository Interfaces           │
│   - Service Interfaces              │
│   - Use Cases                       │
└─────────────────────────────────────┘
              ↓ implements ↓
┌─────────────────────────────────────┐
│   DATA LAYER (Data Access)          │  ← How we get/save data
│   - Repository Implementations      │
│   - Service Implementations         │
│   - Database connections            │
└─────────────────────────────────────┘
```

### **Key Principle: Dependency Inversion**
- **Domain layer** defines **interfaces** (contracts)
- **Data layer** provides **implementations** (actual code)
- **Presentation layer** uses **domain interfaces** (doesn't care about implementation)

**Why?** This makes the code:
- ✅ **Testable** - Can swap implementations easily
- ✅ **Maintainable** - Change database without changing UI
- ✅ **Scalable** - Add new features without breaking old ones

---

## 🔄 **2. HOW DATA FLOWS THROUGH THE APP**

### **Example: User Login Flow**

Let's trace what happens when a user logs in:

```
1. USER TAPS "SIGN IN" BUTTON
   ↓
2. LoginPage (Presentation Layer)
   - Gets email & password from text fields
   - Calls: _authService.signInWithEmail()
   ↓
3. SupabaseAuthService (Data Layer)
   - Implements AuthService interface
   - Calls Supabase: client.auth.signInWithPassword()
   ↓
4. Supabase Database
   - Validates credentials
   - Returns user data
   ↓
5. SupabaseAuthService
   - Gets user profile from UserRepository
   - Returns AppUser entity
   ↓
6. LoginPage
   - Receives AppUser
   - Checks user role (Admin/Operator/Passenger)
   - Navigates to appropriate dashboard
```

**Code Location:**
- **UI**: `lib/core/features/auth/presentation/pages/login_page.dart` (line 67-141)
- **Service**: `lib/core/features/auth/data/services/supabase_auth_service.dart` (line 13-45)
- **Repository**: `lib/core/features/auth/data/repositories/supabase_user_repository.dart`

---

## 🗄️ **3. DATABASE INTEGRATION (SUPABASE)**

### **How We Connect to Database**

**Single Entry Point:**
```dart
// lib/core/supabase/supabase_client_service.dart
class SupabaseClientService {
  static SupabaseClient get client => Supabase.instance.client;
}
```

**Initialization (in main.dart):**
```dart
await Supabase.initialize(
  url: supabaseUrl,
  anonKey: supabaseKey,
);
```

### **How Features Access Database**

**Pattern: Repository → Supabase**

Example: Getting user balance

```
1. HomePage needs balance
   ↓
2. Calls: WalletRepository.getBalance(userId)
   ↓
3. WalletRepositoryDock (implementation)
   ↓
4. Queries Supabase:
   SupabaseClientService.client
     .from('users')
     .select('balance')
     .eq('id', userId)
   ↓
5. Returns Balance entity to UI
```

**Code Example:**
```dart
// lib/core/features/wallet/domain/data/repositories/wallet_repository_dock.dart
Future<Balance> getBalance({required String userId}) async {
  final response = await SupabaseClientService.client
      .from('users')
      .select('balance')
      .eq('id', userId)
      .maybeSingle();
  
  double balance = (response['balance'] as num).toDouble();
  return Balance(amount: balance);
}
```

### **Database Tables Used:**

1. **`users`** - User profiles, balance, roles
2. **`user_rfid_cards`** - Links RFID cards to users
3. **`spending_history`** - Transaction records
4. **`fare_matrix`** - Fare pricing (base fare, rate/km)
5. **`geofences`** - Location boundaries
6. **`rfid_transactions`** - Card tap events

---

## 🔌 **4. HARDWARE INTEGRATION (ESP32 + RFID)**

### **How Hardware Communication Works**

**Architecture:**
```
ESP32 Device (Hardware)
    ↓ HTTP Request (every 500ms)
Flutter App (RFIDService)
    ↓ Processes tap event
Fare Deduction Service
    ↓ Deducts from wallet
Database (Supabase)
```

### **Step-by-Step Flow:**

#### **Step 1: ESP32 Detects Card**
- ESP32 has RC522 RFID reader
- When card is tapped, ESP32 reads card ID
- ESP32 runs HTTP server on port 8080

#### **Step 2: Flutter App Polls ESP32**
```dart
// lib/core/features/hardware/data/services/rfid_service.dart
// Polls every 500ms
_pollingTimer = Timer.periodic(
  Duration(milliseconds: 500),
  (timer) => _pollForCardReads(),
);
```

#### **Step 3: Get Card Data from ESP32**
```dart
// Sends HTTP GET request to ESP32
final response = await http.get(
  Uri.parse('http://192.168.1.12:8080/rfid'),
).timeout(Duration(seconds: 2));

// Response format:
{
  "card_detected": true,
  "card_data": {
    "card_id": "ABC123",
    "card_type": "MIFARE",
    "tap_type": "tap_in",
    "timestamp": "2025-01-15T10:30:00Z",
    "gps": {
      "latitude": 14.5995,
      "longitude": 120.9842
    }
  }
}
```

#### **Step 4: Find User Linked to Card**
```dart
// Check database for card owner
userId = await _rfidRepository.getUserIdByCardId(cardId);
```

#### **Step 5: Process Fare Deduction**
```dart
// Create tap event
final tapEvent = CardTapEvent(
  cardId: cardId,
  tapType: 'tap_in',
  timestamp: DateTime.now(),
  latitude: gpsData['latitude'],
  longitude: gpsData['longitude'],
);

// Process fare deduction
final result = await _fareDeductionService.processTapEvent(
  tapEvent: tapEvent,
  userId: userId,
);
```

#### **Step 6: Store Transaction**
```dart
// Save to database
await _transactionRepository.storeTapTransaction(
  tapEvent: tapEvent,
  userId: userId,
  fareAmount: result.fareAmount,
  fareStatus: 'deducted',
);
```

**Key Files:**
- **RFID Service**: `lib/core/features/hardware/data/services/rfid_service.dart`
- **Fare Deduction**: `lib/core/features/fare/data/services/fare_deduction_service_dock.dart`
- **ESP32 Code**: `hardware/esp32_go_fare.ino`

---

## 🔗 **5. HOW FEATURES COMMUNICATE**

### **Feature Structure**

Each feature follows this structure:
```
feature_name/
├── domain/          (Business rules)
│   ├── entities/    (Data models)
│   ├── repositories/ (Interfaces)
│   └── services/    (Interfaces)
├── data/            (Implementations)
│   ├── repositories/ (Database access)
│   └── services/    (Business logic)
└── presentation/    (UI)
    ├── pages/       (Screens)
    └── widgets/     (Reusable components)
```

### **Feature Communication Examples**

#### **Example 1: RFID Tap → Fare Deduction → Wallet Update**

```
RFID Service (hardware feature)
    ↓ detects card tap
    ↓ creates CardTapEvent
Fare Deduction Service (fare feature)
    ↓ calculates fare
    ↓ calls WalletRepository
Wallet Repository (wallet feature)
    ↓ deducts from balance
    ↓ updates Supabase database
    ↓ creates Transaction record
```

**Code Flow:**
```dart
// 1. RFID Service detects tap
RFIDService._pollForCardReads()
  ↓
// 2. Process fare deduction
FareDeductionService.processTapEvent()
  ↓
// 3. Deduct from wallet
WalletRepository.deduct()
  ↓
// 4. Update database
SupabaseClientService.client.from('users').update()
```

#### **Example 2: HomePage → Wallet → Balance Display**

```
HomePage (presentation)
    ↓ calls GetBalance use case
GetBalance (domain/usecases)
    ↓ calls WalletRepository
WalletRepository (data)
    ↓ queries Supabase
    ↓ returns Balance entity
HomePage
    ↓ displays balance in UI
```

**Code:**
```dart
// HomePage
final _getBalance = GetBalance(_walletRepo);
final balance = await _getBalance.call(userId);
setState(() => _balance = balance.amount);
```

---

## 📱 **6. COMPLETE USER JOURNEY EXAMPLE**

### **Scenario: Passenger Taps Card to Pay Fare**

#### **Step 1: User Logs In**
```
LoginPage → SupabaseAuthService → Supabase Database
Returns: AppUser (with role, balance, etc.)
```

#### **Step 2: HomePage Loads**
```
HomePage.initState()
  ↓
GetBalance → WalletRepository → Supabase
  ↓
Displays balance: ₱100.00
```

#### **Step 3: RFID Polling Starts**
```
LoginPage (after successful login)
  ↓
RFIDService.startRFIDPolling()
  ↓
Polls ESP32 every 500ms
```

#### **Step 4: Card is Tapped**
```
ESP32 detects card
  ↓
RFIDService receives card data
  ↓
Finds userId from database (user_rfid_cards table)
  ↓
Creates CardTapEvent
```

#### **Step 5: Fare Calculation**
```
FareDeductionService.processTapEvent()
  ↓
If tap_in:
  - Gets base fare from FareMatrixService
  - Deducts base fare (₱12.00)
  - Stores tap_in event
  ↓
If tap_out:
  - Gets tap_in GPS coordinates
  - Calculates distance (Haversine formula)
  - Calculates additional fare (distance × rate/km)
  - Deducts additional fare
```

#### **Step 6: Wallet Update**
```
WalletRepository.deduct()
  ↓
Updates users.balance in Supabase
  ↓
Creates transaction in spending_history
  ↓
Updates UI via ValueNotifier
```

#### **Step 7: UI Updates**
```
BalanceNotifier notifies listeners
  ↓
HomePage rebuilds
  ↓
Shows new balance: ₱88.00
```

---

## 🎯 **7. KEY CONCEPTS FOR DEFENSE**

### **1. Clean Architecture Benefits**
- **Separation of Concerns**: UI, business logic, and data are separate
- **Testability**: Can test business logic without UI or database
- **Flexibility**: Can change database without changing UI

### **2. Repository Pattern**
- **Abstraction**: Domain layer doesn't know about Supabase
- **Swappable**: Can switch to Firebase, REST API, etc.
- **Example**: `UserRepository` interface → `SupabaseUserRepository` implementation

### **3. Dependency Injection**
- Services are created and passed to where they're needed
- Example: `AuthService` is created in `LoginPage` and passed to methods

### **4. Feature-Based Organization**
- Each feature is self-contained
- Features communicate through interfaces
- Easy to add/remove features

### **5. Real-Time Updates**
- **ValueNotifier**: For balance updates
- **Streams**: For RFID tap events
- **Polling**: For ESP32 communication

---

## 📂 **8. FILE LOCATIONS QUICK REFERENCE**

### **Authentication**
- **Login UI**: `lib/core/features/auth/presentation/pages/login_page.dart`
- **Auth Service**: `lib/core/features/auth/data/services/supabase_auth_service.dart`
- **User Repository**: `lib/core/features/auth/data/repositories/supabase_user_repository.dart`

### **Wallet/Balance**
- **Home Page**: `lib/core/features/home/presentation/pages/home_page.dart`
- **Wallet Repository**: `lib/core/features/wallet/domain/data/repositories/wallet_repository_dock.dart`
- **Get Balance Use Case**: `lib/core/features/wallet/domain/usecases/get_balance.dart`

### **RFID/Hardware**
- **RFID Service**: `lib/core/features/hardware/data/services/rfid_service.dart`
- **RFID Repository**: `lib/core/features/hardware/data/repositories/supabase_rfid_repository.dart`
- **ESP32 Code**: `hardware/esp32_go_fare.ino`

### **Fare Calculation**
- **Fare Deduction**: `lib/core/features/fare/data/services/fare_deduction_service_dock.dart`
- **Fare Calculation**: `lib/core/features/fare/data/services/fare_calculation_service_dock.dart`
- **Fare Matrix**: `lib/core/features/fare/data/services/fare_matrix_service_dock.dart`

### **Database**
- **Supabase Client**: `lib/core/supabase/supabase_client_service.dart`
- **Main App**: `lib/main.dart` (initializes Supabase)

---

## 🔍 **9. COMMON QUESTIONS & ANSWERS**

### **Q: How does the app know which user owns a card?**
**A:** When a card is linked to a user account, it's stored in `user_rfid_cards` table:
```dart
// RFID Service looks up card owner
userId = await _rfidRepository.getUserIdByCardId(cardId);
```

### **Q: What happens if ESP32 is offline?**
**A:** RFID Service keeps polling silently. If no response after timeout, it logs occasionally but doesn't crash the app.

### **Q: How is fare calculated?**
**A:** 
- **Base Fare**: Set by admin in `fare_matrix` table (default ₱12.00)
- **Rate per KM**: Set by admin (default ₱2.50/km)
- **Formula**: `Base Fare + (Distance - 4km) × Rate/km`
- **First 4km**: Covered by base fare (free)

### **Q: How does discount work?**
**A:** Users with approved verification get 20% discount:
```dart
// Check user's discount status
final hasDiscount = await _hasApprovedDiscount(userId);
// Apply 20% discount
final discountedFare = fare * 0.80;
```

### **Q: What if user taps in but forgets to tap out?**
**A:** On next tap-in, system deducts "longest trip fare" (base + 3km additional) for the incomplete trip.

### **Q: How does the app update balance in real-time?**
**A:** Uses `ValueNotifier`:
```dart
// Repository updates notifier
_balanceNotifiers[userId].value = newBalance;
// UI listens and rebuilds automatically
ValueListenableBuilder<double>(
  valueListenable: _balanceNotifier,
  builder: (context, balance, child) => Text('₱$balance'),
)
```

---

## 🎓 **10. DEFENSE PREPARATION TIPS**

### **Be Ready to Explain:**

1. **Why Clean Architecture?**
   - Separation of concerns
   - Easy to test
   - Can change database without changing UI

2. **How RFID Integration Works?**
   - ESP32 polls for cards
   - Flutter app polls ESP32 via HTTP
   - Card tap triggers fare deduction

3. **How Fare Calculation Works?**
   - Tap-in: Deducts base fare
   - Tap-out: Calculates distance, deducts additional fare
   - Missing tap: Deducts longest trip fare

4. **How Database is Accessed?**
   - Single entry point: `SupabaseClientService`
   - All queries go through repositories
   - Domain layer doesn't know about Supabase

5. **How Features Communicate?**
   - Through interfaces (domain layer)
   - Services call other services
   - Repositories handle data access

### **Key Files to Know:**
- `login_page.dart` - Authentication flow
- `rfid_service.dart` - Hardware integration
- `fare_deduction_service_dock.dart` - Fare calculation logic
- `wallet_repository_dock.dart` - Balance management
- `supabase_client_service.dart` - Database connection

---

## ✅ **QUICK CHECKLIST**

Before your defense, make sure you can explain:

- [ ] How Clean Architecture is implemented
- [ ] How data flows from UI → Domain → Data → Database
- [ ] How ESP32 communicates with Flutter app
- [ ] How fare is calculated and deducted
- [ ] How balance is updated in real-time
- [ ] How features are organized and communicate
- [ ] How Supabase is integrated
- [ ] How RFID cards are linked to users
- [ ] How discount system works
- [ ] How tap-in/tap-out system works

---

**Good luck with your defense! 🚀**

