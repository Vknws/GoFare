# Supabase Setup Guide for Go Fare

## Quick Start

### 1. Get Your Supabase Credentials

1. Go to [https://supabase.com/dashboard](https://supabase.com/dashboard)
2. Sign in or create a new account
3. Select your existing project OR create a new one:
   - Click "New Project"
   - Enter project name: "go_fare"
   - Generate a strong database password
   - Select a region close to you
   - Click "Create new project" (this takes ~2 minutes)

4. Once your project is ready, click on the **Settings** icon (⚙️) in the left sidebar
5. Click on **API** under Project Settings
6. You'll see:
   - **Project URL** (looks like: `https://xxxxx.supabase.co`)
   - **anon public** key (a long string of characters)

### 2. Configure Your App

1. Open the `.env` file in the root of your project
2. Replace `YOUR_SUPABASE_ANON_KEY_HERE` with your actual anon public key
3. Verify the `SUPABASE_URL` matches your Project URL
4. Save the file

**Example `.env` file:**
```
SUPABASE_URL=https://your-project-ref.supabase.co
SUPABASE_ANON_KEY=your-anon-public-key
```

### 3. Run Database Migrations

You need to run the SQL migrations to create the necessary tables. In your Supabase Dashboard:

1. Click on **SQL Editor** in the left sidebar
2. Click **New Query**
3. Copy and paste the migration files in this order:

#### Migration 1: Add passenger_type column
Copy the contents of `supabase_migration_add_passenger_type.sql` and run it.

#### Migration 2: Card linking tables
Copy the contents of `supabase_migration_card_linking.sql` and run it.

#### Migration 3: Verification documents (NEW)
Copy and run the following SQL:

```sql
-- Create verification status enum
CREATE TYPE verification_status_enum AS ENUM ('pending', 'approved', 'rejected');

-- Create verification_documents table
CREATE TABLE IF NOT EXISTS verification_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_type TEXT NOT NULL, -- 'pwd_id', 'senior_id', 'student_id', 'matriculation_form'
    document_url TEXT NOT NULL,
    original_file_name TEXT NOT NULL,
    passenger_type passenger_type_enum NOT NULL,
    verification_status verification_status_enum NOT NULL DEFAULT 'pending',
    rejection_reason TEXT,
    uploaded_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    verified_at TIMESTAMP WITH TIME ZONE,
    verified_by UUID REFERENCES users(id)
);

-- Add indexes
CREATE INDEX idx_verification_documents_user_id ON verification_documents(user_id);
CREATE INDEX idx_verification_documents_status ON verification_documents(verification_status);

-- Add discount_verification_status column to users table
ALTER TABLE users ADD COLUMN IF NOT EXISTS discount_verification_status verification_status_enum;

-- Enable RLS
ALTER TABLE verification_documents ENABLE ROW LEVEL SECURITY;

-- RLS Policies
CREATE POLICY "Users can view their own documents"
    ON verification_documents FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own documents"
    ON verification_documents FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can delete their own documents"
    ON verification_documents FOR DELETE
    USING (auth.uid() = user_id);

CREATE POLICY "Admins can view all documents"
    ON verification_documents FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM users 
            WHERE id = auth.uid() AND user_type = 'admin'::user_type_enum
        )
    );

CREATE POLICY "Admins can update all documents"
    ON verification_documents FOR UPDATE
    USING (
        EXISTS (
            SELECT 1 FROM users 
            WHERE id = auth.uid() AND user_type = 'admin'::user_type_enum
        )
    );
```

### 4. Create Storage Bucket for Verification Documents

1. In Supabase Dashboard, click on **Storage** in the left sidebar
2. Click **New bucket**
3. Enter bucket name: `verification-documents`
4. Make it **Private** (not public)
5. Click **Create bucket**
6. Click on the `verification-documents` bucket
7. Click on **Policies** tab
8. Add the following policies:

**Policy for Users to Upload:**
- Policy name: `Users can upload their own documents`
- Allowed operation: INSERT
- Policy definition:
```sql
(bucket_id = 'verification-documents'::text) AND 
(auth.uid()::text = (storage.foldername(name))[1])
```

**Policy for Users to View:**
- Policy name: `Users can view their own documents`
- Allowed operation: SELECT
- Policy definition:
```sql
(bucket_id = 'verification-documents'::text) AND 
(auth.uid()::text = (storage.foldername(name))[1])
```

**Policy for Users to Delete:**
- Policy name: `Users can delete their own documents`
- Allowed operation: DELETE
- Policy definition:
```sql
(bucket_id = 'verification-documents'::text) AND 
(auth.uid()::text = (storage.foldername(name))[1])
```

**Policy for Admins:**
- Policy name: `Admins can manage all documents`
- Allowed operation: SELECT, INSERT, UPDATE, DELETE
- Policy definition:
```sql
(bucket_id = 'verification-documents'::text) AND 
EXISTS (
    SELECT 1 FROM users 
    WHERE id = auth.uid() AND user_type = 'admin'::user_type_enum
)
```

### 5. Configure Email Settings (Optional)

For email verification and password reset:

1. Go to **Authentication** > **Email Templates**
2. Customize your email templates
3. Go to **Authentication** > **Providers**
4. Enable **Email** provider
5. Configure SMTP settings if needed (or use Supabase's default)

### 6. Test Your Connection

Run your Flutter app:
```bash
flutter run
```

Try to register a new user. If everything is configured correctly, you should be able to:
- Create an account
- Upload verification documents (for students, seniors, PWD)
- Receive a success message

## Troubleshooting

### Error: "Invalid API key"
- Double-check your `SUPABASE_ANON_KEY` in the `.env` file
- Make sure there are no extra spaces or quotes
- Verify you copied the **anon public** key, not the service_role key

### Error: "relation users does not exist"
- You haven't run the migrations yet
- Go to SQL Editor and run the migration files in order

### Error: "storage bucket not found"
- Create the `verification-documents` bucket in Storage
- Make sure it's spelled exactly as shown

### Error: "row level security policy violation"
- Check that you've set up the RLS policies correctly
- Verify the user is authenticated when making requests

### Documents won't upload
- Check that the storage bucket exists
- Verify RLS policies are set up correctly
- Check file size limits (default is 50MB in Supabase)

## Security Notes

1. **Never commit your `.env` file** - It's already in `.gitignore`
2. **Use the anon key in your app** - Never use the service_role key in client apps
3. **RLS policies protect your data** - They ensure users can only access their own data
4. **Storage is private by default** - Verification documents are not publicly accessible

## Next Steps

After setup:
1. Create a test user account
2. Try registering as different passenger types
3. Upload test documents
4. Verify the data in Supabase Dashboard > Table Editor
5. Check uploaded files in Storage

## Need Help?

- [Supabase Documentation](https://supabase.com/docs)
- [Flutter Supabase Package](https://pub.dev/packages/supabase_flutter)
- Check the error logs in Supabase Dashboard > Logs

