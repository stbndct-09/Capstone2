# CORS Fix and Deployment Guide

## Problem Fixed
The CORS error was occurring because Firebase Functions weren't properly configured to handle cross-origin requests from Flutter web apps.

## What Was Fixed

### 1. Enhanced CORS Configuration
Updated the CORS configuration in `functions/index.js`:
```javascript
const cors = require('cors')({ 
  origin: true,
  methods: ['GET', 'POST', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization'],
  credentials: true
});
```

### 2. Added OPTIONS Request Handling
All Firebase Functions now properly handle preflight OPTIONS requests:
```javascript
// Handle preflight OPTIONS request
if (req.method === 'OPTIONS') {
  return res.status(200).end();
}
```

### 3. Updated Project ID
Fixed the Firebase project ID in `firebase_config.dart`:
```dart
static const String projectId = 'capstone2-329da';
```

## Deployment Steps

### Step 1: Deploy Firebase Functions
```bash
cd functions
firebase deploy --only functions
```

### Step 2: Deploy Database Rules
```bash
firebase deploy --only database
```

### Step 3: Configure Email Credentials (if not done already)
```bash
firebase functions:config:set email.user="your-email@gmail.com"
firebase functions:config:set email.password="your-app-password"
```

### Step 4: Test the Functions
After deployment, test the functions:
```bash
# Test sendVerificationCode
curl -X POST https://us-central1-capstone2-329da.cloudfunctions.net/sendVerificationCode \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com"}'

# Test verifyEmailCode
curl -X POST https://us-central1-capstone2-329da.cloudfunctions.net/verifyEmailCode \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com","code":"123456"}'
```

## CORS Configuration Details

### What CORS Does
- **Cross-Origin Resource Sharing (CORS)** allows web browsers to make requests to different domains
- **Preflight requests** are OPTIONS requests sent before the actual request to check permissions
- **Origin: true** allows requests from any origin (you can restrict this in production)

### Security Considerations
For production, consider restricting the origin:
```javascript
const cors = require('cors')({ 
  origin: ['https://yourdomain.com', 'https://www.yourdomain.com'],
  methods: ['GET', 'POST', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization'],
  credentials: true
});
```

## Function URLs
After deployment, your functions will be available at:
- **Send Verification Code**: `https://us-central1-capstone2-329da.cloudfunctions.net/sendVerificationCode`
- **Verify Email Code**: `https://us-central1-capstone2-329da.cloudfunctions.net/verifyEmailCode`
- **Send Password Reset**: `https://us-central1-capstone2-329da.cloudfunctions.net/sendPasswordResetEmail`
- **Verify Reset Token**: `https://us-central1-capstone2-329da.cloudfunctions.net/verifyResetToken`
- **Reset Password**: `https://us-central1-capstone2-329da.cloudfunctions.net/resetPassword`

## Troubleshooting

### If CORS errors persist:
1. **Clear browser cache** - CORS errors can be cached
2. **Check function deployment** - Ensure functions are deployed successfully
3. **Verify project ID** - Make sure the project ID matches in all files
4. **Check Firebase Functions logs**:
   ```bash
   firebase functions:log
   ```

### Common Issues:
1. **"Function not found"** - Functions not deployed or wrong URL
2. **"Permission denied"** - Database rules not updated
3. **"Email not sent"** - Email credentials not configured
4. **"Invalid code"** - Code expired or already used

## Testing the Complete Flow

1. **Start Flutter web app**:
   ```bash
   flutter run -d chrome
   ```

2. **Navigate to email verification page**

3. **Enter a valid email address**

4. **Check your email for the verification code**

5. **Enter the code to verify**

The CORS error should now be resolved and the email verification system should work properly!
