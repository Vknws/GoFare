# Go Fare User Manual
### NOTE: The GoFare backend is hosted on Supabase Cloud and is automatically connected to by the APK. No database installation is required on the user's device. The full schema used to provision the backend is included in database/supabase_full_import.sql for documentation and reproducibility purposes (Option C steps included in Appendix).

## 1. Overview

Go Fare is a smart transport fare system with three user roles:

- Passenger: manages balance, rides, cards, and profile
- Transport Operator: monitors daily operations and submits assignments
- Admin: manages fare settings and discount verification requests

Main features include:

- Account registration and login
- RFID card linking and contactless fare usage
- Balance reload and spending history
- Vehicle tracking (GeoLinker map)
- Discount verification workflow (Student, Senior Citizen, PWD)

---

## 2. System Requirements

- Supported device: Android/iOS (Flutter mobile app)
- Internet connection required for login, balance, and sync features
- A registered account in the system
- Linked RFID card for contactless fare usage

---

## 3. Getting Started

### 3.1 Launch and Login

1. Open the Go Fare app.
2. Enter your email and password.
3. Tap **Sign In**.
4. The app redirects you automatically based on your assigned role:
   - Passenger -> Passenger dashboard
   - Transport Operator -> Operator dashboard
   - Admin -> Admin dashboard

If credentials are incorrect, the app shows a login error dialog.

### 3.2 Create an Account (Passenger)

1. On the Login screen, tap **Sign Up**.
2. Fill in:
   - Full Name
   - Cellphone Number (`0xxxxxxxxxx` format)
   - Date of Birth
   - Email
   - Password
3. Select your Passenger Type:
   - Regular Passenger
   - Person with Disability (PWD)
   - Senior Citizen
   - Student
4. Upload required files for discounted types:
   - PWD: PWD ID
   - Senior Citizen: Senior Citizen ID
   - Student: Validated Student ID (required), Matriculation Form (optional)
5. Tap **Create Account**.

Notes:
- Discounted accounts are created immediately, but the discount is **pending admin approval**.
- Allowed upload formats: PDF, JPG, JPEG, PNG.

### 3.3 Forgot Password

1. On Login, tap **Forgot Password?**.
2. Enter your registered phone number (`+639xxxxxxxxx` format).
3. Tap **Proceed**.
4. Continue through the Reset Password screen.

---

## 4. Passenger Guide

## 4.1 Home Dashboard

After login, passengers see:

- **Account Balance** card
- **Reload Card** button
- **Refresh Balance** button
- **Fare Matrix** (base fare and rate/km)
- **Vehicle Tracking** map
- **Spending History** tile
- **RFID Cards** tile

### 4.2 Reload Balance

1. Tap **Reload Card**.
2. Choose a reload amount.
3. Complete the payment flow.
4. On success, your balance updates and a confirmation appears.

### 4.3 View Spending History

1. From Home, tap **Spending History**.
2. Review recent transactions (reloads, tap in/out, fare payments).
3. Pull down or tap refresh icon to reload transaction data.

Each item may include:
- Amount (+ for reload, - for fare)
- Relative time
- Vehicle ID
- Card ID
- Geofence/location tag

### 4.4 Manage RFID Cards

1. From Home, tap **RFID Cards**.
2. Tap **Link RFID Card** (or the + icon).
3. Follow the card linking prompt.
4. Linked cards appear in a list as Active.
5. To remove a card, open card actions and tap **Unlink**.

### 4.5 Profile and Account Settings

1. Tap the profile icon in the top bar.
2. In Profile, you can:
   - Edit full name and phone number
   - Change password
   - Update profile picture
   - Open card management
   - Open transaction history

Email is read-only and cannot be changed in-app.

### 4.6 Discount Verification Status

For Student/Senior/PWD passengers, Profile shows discount status:

- **Pending**: under admin review
- **Approved**: discount is active
- **Rejected**: discount not approved (reason may be shown)

---

## 5. Transport Operator Guide

The Operator dashboard has two main sections in the side drawer:

- Dashboard
- Daily Assignment

### 5.1 Dashboard

The Dashboard shows:

- Today's Overview:
  - Total Passengers
  - Total Collected Today
  - Total Card Holder
- Vehicle Tracking access
- Recent fare transactions table

Use refresh buttons to reload current metrics and transactions.

### 5.2 Daily Assignment

1. Open **Daily Assignment** from the drawer.
2. Enter:
   - Driver Name
   - PAO Name
   - Vehicle Number
3. Tap **Submit Assignment**.

Result:
- Assignment is saved to the database.
- GPS tracking initializes for the assigned vehicle.
- A success/failure message appears.

### 5.3 Vehicle Tracking

From the operator dashboard, open **Track Vehicle** to view the GeoLinker map.
If user/account details are still loading, wait briefly and try again.

---

## 6. Admin Guide

Admin dashboard includes:

- Overview metrics
- Discount verification management
- Vehicle tracking access
- Fare matrix management + history

### 6.1 Overview

Admin can monitor:

- Total Active Go Cards
- Total Card Holder

Tap cards to refresh values.

### 6.2 Approve Discounted Passengers

1. On Admin dashboard, open **Manage Discount Verifications**.
2. Expand a passenger to review:
   - Passenger details
   - Uploaded verification documents
   - Current verification status
3. Open a document to inspect it.
4. Choose one action:
   - **Approve**: activates discount
   - **Reject**: requires rejection reason
   - **Revoke Verification** (for approved users): resets to pending

Use the page refresh action to reload latest submissions.

### 6.3 Set Fare Matrix

Admin can configure:

- Base Fare (PHP)
- Rate per KM (PHP)
- Maximum Trip Distance (km)

To update:

1. Enter valid values.
2. Tap **Update Fare Matrix**.
3. Confirm success message.

Validation rules:
- No negative values
- Maximum trip distance must be greater than 0

### 6.4 Fare Matrix History

The dashboard also shows recent fare matrix history:

- Implementation timestamp
- Base fare, rate/km, max trip values
- Active status badge

Use refresh to reload history.

---

## 7. Common Messages and What They Mean

- **"Please fill in all fields"**  
  One or more required fields are empty.

- **"Please enter valid numbers"**  
  A numeric field has invalid format.

- **"Permission Error ... run migration"** (Admin discount page)  
  Backend access policy is not configured correctly; ask your technical team.

- **"Network error. Please check your connection"**  
  Temporary internet/server issue; retry after reconnection.

- **"Please wait while we load your account information"**  
  User/session data is still loading.

---

## 8. Troubleshooting

### Cannot login

- Check email/password spelling.
- Make sure account exists.
- Verify internet connection.

### Cannot link RFID card

- Ensure phone/app has stable internet.
- Retry linking flow.
- Confirm card is not already linked to another account (if applicable).

### Balance not updated after reload

- Tap **Refresh Balance**.
- Pull to refresh Home page.
- Reopen app if needed.

### Discount still pending

- Admin approval is required for Student/Senior/PWD discounts.
- Contact system admin if review takes too long.

### GPS/Vehicle tracking not updating

- Check tracker device connectivity.
- Confirm operator assignment was submitted successfully.

---

## 9. Data and Security Notes

- Role-based access is enforced in-app:
  - Passengers cannot access Admin/Operator pages
  - Operators and Admins are redirected to their own dashboards
- Logout clears session and stops RFID polling for safety.
- Sensitive actions (unlink card, logout, revoke verification) prompt confirmation.

---

## 10. Quick Reference

- **Passenger**
  - Reload balance
  - View history
  - Manage RFID cards
  - Track vehicle
  - Manage profile and password

- **Transport Operator**
  - View daily operational metrics
  - Review recent fare transactions
  - Submit daily assignment
  - Start vehicle tracking workflow

- **Admin**
  - Monitor system card metrics
  - Approve/reject/revoke discount verifications
  - Configure fare matrix
  - Review fare matrix history

