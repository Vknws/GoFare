# Fare Deduction Implementation

## Overview
This document describes the fare deduction system implemented in the Go Fare application. The system automatically deducts fare from passenger wallets when they tap in/out using RFID cards.

## Features Implemented

### 1. Fare Matrix Service
- **Location**: `lib/core/features/fare/domain/services/fare_matrix_service.dart`
- **Implementation**: `lib/core/features/fare/data/services/fare_matrix_service_dock.dart`
- **Purpose**: Manages fare matrix settings (base fare and rate per kilometer)
- **Default Values**:
  - Base Fare: ₱12.00
  - Rate per KM: ₱2.50
  - Maximum Trip Distance: 50 km (for longest trip calculation)

### 2. Fare Calculation Service
- **Location**: `lib/core/features/fare/domain/services/fare_calculation_service.dart`
- **Implementation**: `lib/core/features/fare/data/services/fare_calculation_service_dock.dart`
- **Purpose**: Calculates fare based on distance using Haversine formula
- **Formula**: `Fare = Base Fare + (Distance in KM × Rate per KM)`

### 3. Fare Deduction Service
- **Location**: `lib/core/features/fare/domain/services/fare_deduction_service.dart`
- **Implementation**: `lib/core/features/fare/data/services/fare_deduction_service_dock.dart`
- **Purpose**: Handles fare deduction logic based on tap events

### 4. Wallet Repository Enhancement
- **Location**: `lib/core/features/wallet/domain/repositories/wallet_repository.dart`
- **New Method**: `deduct({required String userId, required double amount})`
- **Purpose**: Deducts fare from passenger wallet balance

## Fare Deduction Logic

### Tap In (Passenger Boards)
1. Check if there's a previous incomplete trip (tap in without tap out)
   - If yes: Deduct longest trip fare for the incomplete trip
2. Store tap in event with GPS coordinates
3. Deduct base fare (minimum fare) from wallet
4. Wait for tap out to calculate full fare

### Tap Out (Passenger Exits)
1. Check if there's a corresponding tap in event
   - If no: Deduct longest trip fare (passenger forgot to tap in)
2. Calculate distance between tap in and tap out using GPS coordinates
3. Calculate full fare based on distance
4. Deduct additional fare if needed (full fare - base fare already deducted)
5. Complete the trip

### Edge Cases

#### 1. Passenger Forgets to Tap Out
- **Detection**: When passenger taps in again without tapping out
- **Action**: Deduct longest trip fare for the incomplete trip
- **Then**: Process the new tap in normally

#### 2. Passenger Forgets to Tap In
- **Detection**: When passenger taps out without a corresponding tap in
- **Action**: Deduct longest trip fare

#### 3. Single Tap (No Tap Out)
- **Detection**: Only one tap detected (no follow-up tap)
- **Action**: Deduct longest trip fare

#### 4. GPS Coordinates Not Available
- **Detection**: Tap in or tap out without GPS coordinates
- **Action**: Deduct longest trip fare

## Integration

### RFID Service Integration
The fare deduction is automatically triggered when a tap event is detected:
- **Location**: `lib/core/features/hardware/data/services/rfid_service.dart`
- **Method**: `_processFareDeduction(CardTapEvent tapEvent)`
- **Flow**:
  1. Get card information
  2. Extract user ID from card's passengerId
  3. Call fare deduction service
  4. Log results

### Admin Fare Matrix Update
- **Location**: `lib/core/features/auth/presentation/pages/admin_home_page.dart`
- **Feature**: Admin can update base fare and rate per kilometer
- **Validation**: Ensures values are positive numbers
- **Storage**: Saved to FareMatrixService

## Transaction Recording

All fare deductions are recorded as transactions:
- **Type**: `TransactionType.fare`
- **Description**: "Fare Payment"
- **Amount**: Deducted fare amount
- **Timestamp**: Time of deduction
- **User ID**: Associated with passenger

## Longest Trip Fare Calculation

The longest trip fare is calculated as:
```
Longest Trip Fare = Base Fare + (Maximum Trip Distance × Rate per KM)
```

Default maximum trip distance: 50 km

Example:
- Base Fare: ₱12.00
- Rate per KM: ₱2.50
- Maximum Distance: 50 km
- Longest Trip Fare: ₱12.00 + (50 × ₱2.50) = ₱137.00

## Usage Example

### For Passengers
1. Tap RFID card when boarding (tap in)
   - Base fare is deducted immediately
2. Tap RFID card when exiting (tap out)
   - Full fare is calculated and additional amount deducted if needed
3. If passenger forgets to tap out
   - Longest trip fare is deducted on next tap in

### For Admins
1. Navigate to Admin Home Page
2. Update Base Fare and Rate per KM
3. Click "Update Fare Matrix"
4. Fare matrix is saved and used for all future calculations

## Error Handling

- **Insufficient Balance**: Throws exception, tap event is still recorded
- **Missing User ID**: Fare deduction is skipped, tap event is still emitted
- **GPS Unavailable**: Longest trip fare is deducted
- **Calculation Errors**: Longest trip fare is used as fallback

## Future Enhancements

1. **Background Job**: Detect and process forgotten tap outs after timeout
2. **Database Persistence**: Store fare matrix and tap events in database
3. **Fare Refunds**: Handle cases where fare was incorrectly deducted
4. **Multiple Fare Types**: Support different fares for different card types (student, senior, etc.)
5. **Route-Based Fares**: Calculate fare based on specific routes instead of distance

## Testing

To test the fare deduction system:

1. **Register a card** with a passenger ID
2. **Ensure passenger has wallet balance**
3. **Tap in** - Base fare should be deducted
4. **Tap out** - Full fare should be calculated and adjusted
5. **Test edge cases**:
   - Tap in without tap out
   - Tap out without tap in
   - Single tap
   - GPS unavailable

## Notes

- Fare deduction happens asynchronously and doesn't block tap event emission
- Tap events are always emitted even if fare deduction fails
- The system uses in-memory storage for tap in events (resets on app restart)
- In production, this should be persisted to a database

