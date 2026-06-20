# How to Create Transport Operator and Admin Accounts

## Overview
The registration page in the app only creates **Passenger** accounts. To create **Transport Operator** or **Admin** accounts, you need to:

1. Create the user in Supabase Authentication
2. Update their role in the database

## Method 1: Using Supabase Dashboard (Recommended)

### Step 1: Create User in Authentication
1. Go to your **Supabase Dashboard**
2. Navigate to **Authentication** > **Users**
3. Click **"Add User"** or **"Invite User"**
4. Enter:
   - **Email**: e.g., `operator@example.com`
   - **Password**: (choose a secure password)
   - **Auto Confirm User**: ✅ (check this to skip email verification)
5. Click **"Create User"**

### Step 2: Update User Role in Database
1. Go to **SQL Editor** in Supabase Dashboard
2. Run one of these queries:

**For Transport Operator:**
```sql
UPDATE users
SET user_role = 'Transport Operator'::user_role_enum
WHERE email = 'operator@example.com';
```

**For Admin:**
```sql
UPDATE users
SET user_role = 'Admin'::user_role_enum
WHERE email = 'admin@example.com';
```

### Step 3: Verify
```sql
SELECT email, user_role, full_name
FROM users
WHERE email IN ('operator@example.com', 'admin@example.com');
```

## Method 2: Update Existing User

If you already have a user account (created through the app registration), you can update their role:

```sql
-- Update to Transport Operator
UPDATE users
SET user_role = 'Transport Operator'::user_role_enum
WHERE email = 'existing-user@example.com';

-- Update to Admin
UPDATE users
SET user_role = 'Admin'::user_role_enum
WHERE email = 'existing-user@example.com';
```

## Method 3: Using SQL Script

See `CREATE_OPERATOR_ADMIN_ACCOUNTS.sql` for a complete SQL script with examples.

## Important Notes

1. **Role Values Must Match Exactly:**
   - `'Transport Operator'` (with space)
   - `'Admin'` (capital A)
   - `'Passenger'` (capital P)

2. **After Updating Role:**
   - User must **log out and log back in** for the role change to take effect
   - The app will redirect to the appropriate dashboard based on role

3. **RLS Policies:**
   - Make sure you've run `ADD_OPERATOR_RLS_USER_RFID_CARDS.sql` so operators can view all cards
   - Operators and Admins have different permissions than Passengers

## Testing

After creating an operator account:
1. Log out of the current account
2. Log in with the operator email/password
3. You should be redirected to the **Transport Operator Dashboard**
4. The "Total Card Holder" should now show all cards (if RLS policy is applied)

## Troubleshooting

**Issue: User still sees Passenger dashboard after role update**
- Solution: User must log out and log back in

**Issue: Operator can't see all cards**
- Solution: Run `ADD_OPERATOR_RLS_USER_RFID_CARDS.sql` to add the RLS policy

**Issue: Role update fails**
- Check that the email exists in the `users` table
- Verify the enum value matches exactly: `'Transport Operator'` or `'Admin'`

