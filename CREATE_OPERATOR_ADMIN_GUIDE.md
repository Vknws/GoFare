# How to Create Transport Operator and Admin Accounts

This guide explains how to create Transport Operator and Admin accounts in the Go Fare application.

## ⚠️ Important Notes

- **All new user registrations default to "Passenger" role** - This is by design for security
- **You cannot change roles through the app UI** - Roles must be changed manually in Supabase
- **When changing to Transport Operator or Admin, you MUST set `passenger_type = NULL`** - This is required by the database constraint

---

## Method 1: Create New Account via Supabase Dashboard (Recommended)

This is the easiest and most secure method.

### Step 1: Create User in Supabase Auth

1. Open your **Supabase Dashboard**
2. Go to **Authentication** → **Users**
3. Click **"Add User"** or **"Invite User"**
4. Fill in the form:
   - **Email**: `operator@example.com` (or your desired email)
   - **Password**: (choose a strong password)
   - **Auto Confirm User**: ✅ Check this box (so they can login immediately)
5. Click **"Create User"**

### Step 2: Update User Role in Database

After the user is created, you need to update their role in the `users` table:

1. Go to **Supabase Dashboard** → **SQL Editor**
2. Copy and paste this SQL (replace the email with the actual email):

```sql
-- For Transport Operator
UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL
WHERE email = 'operator@example.com';

-- For Admin
UPDATE users
SET 
    user_role = 'Admin',
    passenger_type = NULL
WHERE email = 'admin@example.com';
```

3. Click **"Run"** to execute

### Step 3: Verify the Role

Run this query to verify:

```sql
SELECT email, user_role, full_name, created_at
FROM users
WHERE email = 'operator@example.com';
```

You should see:
- `user_role`: `Transport Operator` or `Admin`
- `passenger_type`: `null`

---

## Method 2: Update Existing Passenger Account

If you already have a passenger account and want to change it to Operator or Admin:

### Step 1: Find the User's Email

1. Go to **Supabase Dashboard** → **Table Editor** → **users**
2. Find the user you want to update
3. Note their email address

### Step 2: Update the Role

1. Go to **SQL Editor**
2. Run this SQL (replace with actual email):

```sql
-- Change to Transport Operator
UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL
WHERE email = 'existing-user@example.com';

-- OR change to Admin
UPDATE users
SET 
    user_role = 'Admin',
    passenger_type = NULL
WHERE email = 'existing-user@example.com';
```

### Step 3: Verify

```sql
SELECT email, user_role, passenger_type
FROM users
WHERE email = 'existing-user@example.com';
```

---

## Method 3: Use the Provided SQL Scripts

I've created SQL scripts you can use:

### For Transport Operator:
- File: `UPDATE_USER_ROLE_SIMPLE.sql`
- File: `CREATE_OPERATOR_ADMIN_ACCOUNTS.sql`

1. Open **Supabase Dashboard** → **SQL Editor**
2. Open one of the SQL files
3. Replace `'your-email@example.com'` with the actual email
4. Run the query

---

## Complete Example: Creating a Test Operator Account

### Step 1: Create User
1. **Supabase Dashboard** → **Authentication** → **Users** → **Add User**
   - Email: `operator@test.com`
   - Password: `Test123!@#`
   - Auto Confirm: ✅

### Step 2: Update Role
```sql
UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL
WHERE email = 'operator@test.com';
```

### Step 3: Verify
```sql
SELECT email, user_role, passenger_type
FROM users
WHERE email = 'operator@test.com';
```

### Step 4: Test Login
1. Open your Flutter app
2. Login with:
   - Email: `operator@test.com`
   - Password: `Test123!@#`
3. You should be redirected to the **Operator Dashboard**

---

## Complete Example: Creating a Test Admin Account

### Step 1: Create User
1. **Supabase Dashboard** → **Authentication** → **Users** → **Add User**
   - Email: `admin@test.com`
   - Password: `Admin123!@#`
   - Auto Confirm: ✅

### Step 2: Update Role
```sql
UPDATE users
SET 
    user_role = 'Admin',
    passenger_type = NULL
WHERE email = 'admin@test.com';
```

### Step 3: Verify
```sql
SELECT email, user_role, passenger_type
FROM users
WHERE email = 'admin@test.com';
```

### Step 4: Test Login
1. Open your Flutter app
2. Login with:
   - Email: `admin@test.com`
   - Password: `Admin123!@#`
3. You should be redirected to the **Admin Dashboard**

---

## Troubleshooting

### Error: "check constraint violation"
**Problem**: You forgot to set `passenger_type = NULL`

**Solution**: Always include `passenger_type = NULL` when updating to Transport Operator or Admin:
```sql
UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL  -- ← This is required!
WHERE email = 'user@example.com';
```

### Error: "User not found"
**Problem**: The email doesn't exist in the `users` table

**Solution**: 
1. Check if the user exists: `SELECT * FROM users WHERE email = 'user@example.com';`
2. If not found, create the user first via Supabase Dashboard → Authentication

### Error: "Cannot login after role change"
**Problem**: User might need to logout and login again

**Solution**: 
1. Have the user logout from the app
2. Login again with the same credentials
3. The app should now recognize the new role

### Error: "Still seeing Passenger dashboard"
**Problem**: App might be caching the old role

**Solution**:
1. Close the app completely
2. Clear app data (if on mobile)
3. Restart the app and login again

---

## Quick Reference: All Available Roles

```sql
-- View all roles
SELECT DISTINCT user_role FROM users;

-- Count users by role
SELECT user_role, COUNT(*) as count
FROM users
GROUP BY user_role
ORDER BY count DESC;
```

Available roles:
- `Passenger` (default)
- `Transport Operator`
- `Admin`

---

## Security Best Practices

1. **Use strong passwords** for operator and admin accounts
2. **Limit the number of admin accounts** - Only create admins when necessary
3. **Use email verification** - Enable email confirmation in Supabase settings
4. **Monitor admin activity** - Regularly check who has admin access
5. **Change default passwords** - Never use default passwords in production

---

## Need Help?

If you encounter any issues:
1. Check the console logs in your Flutter app
2. Check Supabase logs: **Dashboard** → **Logs** → **Postgres Logs**
3. Verify RLS policies are correctly set up
4. Ensure the user exists in both `auth.users` and `public.users` tables

