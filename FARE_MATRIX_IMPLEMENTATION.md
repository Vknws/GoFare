# Fare Matrix Database Implementation

## Overview
The fare matrix system has been upgraded from in-memory storage to a persistent database solution using Supabase. This allows tracking fare matrix changes over time with implementation dates.

## Database Schema

### Table: `fare_matrix`

The `fare_matrix` table stores all fare matrix configurations with the following structure:

- **id** (UUID): Primary key
- **base_fare** (DECIMAL): Base fare amount (must be > 0)
- **rate_per_km** (DECIMAL): Rate per kilometer (must be >= 0)
- **implementation_date** (TIMESTAMP WITH TIME ZONE): Date when this fare matrix was implemented
- **is_active** (BOOLEAN): Indicates if this is the currently active fare matrix
- **created_by** (UUID): Reference to the admin user who created this fare matrix
- **description** (TEXT): Optional description/notes for the fare matrix
- **created_at** (TIMESTAMP WITH TIME ZONE): Record creation timestamp
- **updated_at** (TIMESTAMP WITH TIME ZONE): Last update timestamp

### Key Features

1. **Single Active Fare Matrix**: Only one fare matrix can be active at a time (enforced by unique index)
2. **Implementation Date Tracking**: Each fare matrix update creates a new record with `implementation_date = NOW()`
3. **Historical Tracking**: All previous fare matrices are preserved (marked as inactive)
4. **Row Level Security (RLS)**: 
   - All authenticated users can view the active fare matrix
   - Only Admins can create, update, or delete fare matrices
   - Admins and Transport Operators can view all fare matrices (including inactive)

## Implementation Details

### SQL Migration
Run `CREATE_FARE_MATRIX_TABLE.sql` in your Supabase SQL Editor to create the table and set up RLS policies.

### Service Updates

**File**: `lib/core/features/fare/data/services/fare_matrix_service_dock.dart`

#### Changes:
1. **Database Integration**: Replaced in-memory storage with Supabase database operations
2. **Lazy Initialization**: Fare matrix is loaded from database on first access
3. **Update Logic**: 
   - When updating, all existing active fare matrices are marked as inactive
   - A new fare matrix record is created with `implementation_date = NOW()`
   - The new record is set as active
4. **Caching**: Current fare matrix values are cached for performance
5. **ValueNotifier**: Still maintains real-time updates for UI components

#### Key Methods:

```dart
// Initialize and load active fare matrix from database
Future<void> _initialize()

// Get base fare (loads from database if not initialized)
Future<double> getBaseFare()

// Get rate per km (loads from database if not initialized)
Future<double> getRatePerKm()

// Update fare matrix (creates new record with implementation date)
Future<void> updateFareMatrix({
  required double baseFare,
  required double ratePerKm,
  String? description,
})
```

### Admin Dashboard Updates

**File**: `lib/core/features/auth/presentation/pages/admin_home_page.dart`

#### Changes:
1. **Auto-Load**: Added `_loadFareMatrix()` method that loads current fare matrix on page initialization
2. **Success Message**: Updated to show implementation date when fare matrix is updated

## Usage

### For Admins

1. **View Current Fare Matrix**: 
   - Navigate to Admin Dashboard
   - Current fare matrix values are automatically loaded and displayed

2. **Update Fare Matrix**:
   - Enter new base fare and rate per km
   - Click "Update Fare Matrix"
   - A new fare matrix record is created with:
     - Current date/time as implementation date
     - Your user ID as created_by
     - Set as active
   - Previous active fare matrix is marked as inactive

3. **View Fare Matrix History** (Future Enhancement):
   - Query `fare_matrix` table to see all historical fare matrices
   - Filter by `is_active = false` to see past configurations

### For Passengers

- Fare matrix is automatically loaded from database
- Real-time updates via ValueNotifier when admin changes fare matrix
- No changes required in passenger dashboard

## Database Queries

### Get Current Active Fare Matrix
```sql
SELECT * FROM fare_matrix 
WHERE is_active = true 
ORDER BY implementation_date DESC 
LIMIT 1;
```

### Get All Fare Matrix History
```sql
SELECT 
    id,
    base_fare,
    rate_per_km,
    implementation_date,
    is_active,
    created_by,
    description,
    created_at
FROM fare_matrix
ORDER BY implementation_date DESC;
```

### Get Fare Matrix by Date Range
```sql
SELECT * FROM fare_matrix
WHERE implementation_date BETWEEN '2025-01-01' AND '2025-12-31'
ORDER BY implementation_date DESC;
```

## Benefits

1. **Audit Trail**: Complete history of all fare matrix changes
2. **Implementation Tracking**: Know exactly when each fare matrix was implemented
3. **Accountability**: Track which admin created each fare matrix
4. **Data Persistence**: Fare matrix survives app restarts
5. **Historical Analysis**: Can analyze fare changes over time
6. **Rollback Capability**: Can reactivate previous fare matrices if needed

## Migration Notes

- The default fare matrix (Base: ₱12.00, Rate/km: ₱2.50) is automatically inserted when the table is created
- Existing in-memory fare matrix values will be replaced with database values on first access
- All existing functionality remains the same from the user's perspective

## Future Enhancements

1. **Fare Matrix History View**: Admin dashboard to view and compare historical fare matrices
2. **Scheduled Fare Changes**: Support for scheduling fare matrix changes in advance
3. **Fare Matrix Templates**: Save and reuse common fare matrix configurations
4. **Rollback Feature**: Ability to reactivate a previous fare matrix
5. **Analytics**: Track fare revenue changes correlated with fare matrix changes

## Testing

To test the implementation:

1. **Run SQL Migration**: Execute `CREATE_FARE_MATRIX_TABLE.sql` in Supabase
2. **Verify Default Data**: Check that default fare matrix is created
3. **Update Fare Matrix**: 
   - Login as Admin
   - Update fare matrix in Admin Dashboard
   - Verify new record is created in database
   - Verify old record is marked as inactive
4. **Check Implementation Date**: Verify `implementation_date` is set to current timestamp
5. **Test Passenger Dashboard**: Verify fare matrix updates automatically reflect in passenger dashboard

## Files Modified

1. `CREATE_FARE_MATRIX_TABLE.sql` - New SQL migration file
2. `lib/core/features/fare/data/services/fare_matrix_service_dock.dart` - Updated to use Supabase
3. `lib/core/features/auth/presentation/pages/admin_home_page.dart` - Added fare matrix loading

## Notes

- The `description` parameter in `updateFareMatrix()` is optional and not exposed in the UI yet
- The unique index on `is_active` ensures only one active fare matrix at a time
- All timestamps use `TIMESTAMP WITH TIME ZONE` for proper timezone handling
- RLS policies ensure proper access control based on user roles

