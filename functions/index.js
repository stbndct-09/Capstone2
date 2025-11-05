const functions = require('firebase-functions');
const admin = require('firebase-admin');
const nodemailer = require('nodemailer');
const cors = require('cors')({ 
  origin: true,
  methods: ['GET', 'POST', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization'],
  credentials: true
});

// Initialize Firebase Admin
admin.initializeApp();

// Email configuration
const transporter = nodemailer.createTransporter({
  service: 'gmail',
  auth: {
    user: functions.config().email?.user || 'your-email@gmail.com',
    pass: functions.config().email?.password || 'your-app-password'
  }
});

// Generate secure reset token
function generateResetToken() {
  const crypto = require('crypto');
  return crypto.randomBytes(32).toString('hex');
}

// Send password reset email
exports.sendPasswordResetEmail = functions.https.onRequest((req, res) => {
  return cors(req, res, async () => {
    // Handle preflight OPTIONS request
    if (req.method === 'OPTIONS') {
      return res.status(200).end();
    }
    
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const { email } = req.body;

      if (!email) {
        return res.status(400).json({ error: 'Email is required' });
      }

      // Check if user exists in Firebase Auth
      let userRecord;
      try {
        userRecord = await admin.auth().getUserByEmail(email);
      } catch (error) {
        // User doesn't exist, but we don't reveal this for security
        return res.status(200).json({ 
          message: 'If an account exists, a reset link was sent.' 
        });
      }

      // Generate reset token
      const resetToken = generateResetToken();
      const expiresAt = Date.now() + (60 * 60 * 1000); // 1 hour from now

      // Store reset token in database
      await admin.database().ref(`password_reset_tokens/${resetToken}`).set({
        email: email,
        uid: userRecord.uid,
        expiresAt: expiresAt,
        used: false,
        createdAt: Date.now()
      });

      // Create reset link
      const resetLink = `https://your-app-domain.com/reset-password?token=${resetToken}`;
      
      // Email content
      const mailOptions = {
        from: 'noreply@your-app.com',
        to: email,
        subject: 'Password Reset Request - Elomina',
        html: `
          <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto; padding: 20px;">
            <div style="background: linear-gradient(135deg, #ff6b9d, #ff8fab); padding: 30px; border-radius: 10px; text-align: center; margin-bottom: 20px;">
              <h1 style="color: white; margin: 0; font-size: 28px;">Elomina</h1>
              <p style="color: white; margin: 10px 0 0 0; font-size: 16px;">Beauty & Wellness</p>
            </div>
            
            <div style="background: #f8f9fa; padding: 30px; border-radius: 10px; margin-bottom: 20px;">
              <h2 style="color: #333; margin-top: 0;">Password Reset Request</h2>
              <p style="color: #666; line-height: 1.6;">
                Hello! We received a request to reset your password for your Elomina account.
              </p>
              <p style="color: #666; line-height: 1.6;">
                Click the button below to reset your password. This link will expire in 1 hour for security reasons.
              </p>
              
              <div style="text-align: center; margin: 30px 0;">
                <a href="${resetLink}" 
                   style="background: linear-gradient(135deg, #ff6b9d, #ff8fab); 
                          color: white; 
                          padding: 15px 30px; 
                          text-decoration: none; 
                          border-radius: 25px; 
                          font-weight: bold; 
                          display: inline-block;
                          box-shadow: 0 4px 15px rgba(255, 107, 157, 0.3);">
                  Reset My Password
                </a>
              </div>
              
              <p style="color: #999; font-size: 14px; line-height: 1.6;">
                If the button doesn't work, copy and paste this link into your browser:<br>
                <a href="${resetLink}" style="color: #ff6b9d; word-break: break-all;">${resetLink}</a>
              </p>
            </div>
            
            <div style="background: #fff; padding: 20px; border-radius: 10px; border-left: 4px solid #ff6b9d;">
              <h3 style="color: #333; margin-top: 0;">Security Notice</h3>
              <ul style="color: #666; line-height: 1.6; padding-left: 20px;">
                <li>This link will expire in 1 hour</li>
                <li>If you didn't request this reset, please ignore this email</li>
                <li>Your password won't change until you create a new one</li>
                <li>For security, this link can only be used once</li>
              </ul>
            </div>
            
            <div style="text-align: center; margin-top: 30px; color: #999; font-size: 14px;">
              <p>© 2024 Elomina. All rights reserved.</p>
              <p>This is an automated message, please do not reply to this email.</p>
            </div>
          </div>
        `
      };

      // Send email
      await transporter.sendMail(mailOptions);

      return res.status(200).json({ 
        message: 'If an account exists, a reset link was sent.' 
      });

    } catch (error) {
      console.error('Error sending password reset email:', error);
      return res.status(500).json({ error: 'Internal server error' });
    }
  });
});

// Verify reset token
exports.verifyResetToken = functions.https.onRequest((req, res) => {
  return cors(req, res, async () => {
    // Handle preflight OPTIONS request
    if (req.method === 'OPTIONS') {
      return res.status(200).end();
    }
    
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const { token } = req.body;

      if (!token) {
        return res.status(400).json({ error: 'Token is required' });
      }

      // Check token in database
      const tokenRef = admin.database().ref(`password_reset_tokens/${token}`);
      const snapshot = await tokenRef.once('value');
      const tokenData = snapshot.val();

      if (!tokenData) {
        return res.status(400).json({ error: 'Invalid or expired token' });
      }

      if (tokenData.used) {
        return res.status(400).json({ error: 'Token has already been used' });
      }

      if (Date.now() > tokenData.expiresAt) {
        return res.status(400).json({ error: 'Token has expired' });
      }

      return res.status(200).json({ 
        valid: true, 
        email: tokenData.email,
        uid: tokenData.uid 
      });

    } catch (error) {
      console.error('Error verifying reset token:', error);
      return res.status(500).json({ error: 'Internal server error' });
    }
  });
});

// Reset password with token
exports.resetPassword = functions.https.onRequest((req, res) => {
  return cors(req, res, async () => {
    // Handle preflight OPTIONS request
    if (req.method === 'OPTIONS') {
      return res.status(200).end();
    }
    
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const { token, newPassword } = req.body;

      if (!token || !newPassword) {
        return res.status(400).json({ error: 'Token and new password are required' });
      }

      // Verify token
      const tokenRef = admin.database().ref(`password_reset_tokens/${token}`);
      const snapshot = await tokenRef.once('value');
      const tokenData = snapshot.val();

      if (!tokenData) {
        return res.status(400).json({ error: 'Invalid or expired token' });
      }

      if (tokenData.used) {
        return res.status(400).json({ error: 'Token has already been used' });
      }

      if (Date.now() > tokenData.expiresAt) {
        return res.status(400).json({ error: 'Token has expired' });
      }

      // Update password in Firebase Auth
      await admin.auth().updateUser(tokenData.uid, {
        password: newPassword
      });

      // Mark token as used
      await tokenRef.update({ used: true, usedAt: Date.now() });

      return res.status(200).json({ 
        message: 'Password reset successfully' 
      });

    } catch (error) {
      console.error('Error resetting password:', error);
      return res.status(500).json({ error: 'Internal server error' });
    }
  });
});

// Generate verification code
function generateVerificationCode() {
  return Math.floor(100000 + Math.random() * 900000).toString(); // 6-digit code
}

// Send email verification link
exports.sendVerificationEmail = functions.https.onRequest((req, res) => {
  return cors(req, res, async () => {
    // Handle preflight OPTIONS request
    if (req.method === 'OPTIONS') {
      return res.status(200).end();
    }
    
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const { email } = req.body;

      if (!email) {
        return res.status(400).json({ error: 'Email is required' });
      }

      // Check if email is already registered
      try {
        await admin.auth().getUserByEmail(email);
        return res.status(400).json({ error: 'Email is already registered' });
      } catch (error) {
        // Email is not registered, which is what we want for signup
      }

      // Generate verification token
      const verificationToken = generateResetToken();
      const expiresAt = Date.now() + (24 * 60 * 60 * 1000); // 24 hours from now

      // Store verification token in database
      await admin.database().ref(`email_verification_tokens/${verificationToken}`).set({
        email: email,
        expiresAt: expiresAt,
        used: false,
        createdAt: Date.now(),
        type: 'email_verification'
      });

      // Create verification link
      const verificationLink = `https://capstone2-329da.web.app/verify-email?token=${verificationToken}`;
      
      // Email content
      const mailOptions = {
        from: 'noreply@elomina.com',
        to: email,
        subject: 'Verify Your Email - Elomina',
        html: `
          <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto; padding: 20px;">
            <div style="background: linear-gradient(135deg, #ff6b9d, #ff8fab); padding: 30px; border-radius: 10px; text-align: center; margin-bottom: 20px;">
              <h1 style="color: white; margin: 0; font-size: 28px;">Elomina</h1>
              <p style="color: white; margin: 10px 0 0 0; font-size: 16px;">Beauty & Wellness</p>
            </div>
            
            <div style="background: #f8f9fa; padding: 30px; border-radius: 10px; margin-bottom: 20px;">
              <h2 style="color: #333; margin-top: 0;">Verify Your Email Address</h2>
              <p style="color: #666; line-height: 1.6;">
                Hello! Thank you for signing up with Elomina. To complete your registration, please verify your email address by clicking the button below:
              </p>
              
              <div style="text-align: center; margin: 30px 0;">
                <a href="${verificationLink}" 
                   style="background: linear-gradient(135deg, #ff6b9d, #ff8fab); 
                          color: white; 
                          padding: 15px 30px; 
                          text-decoration: none; 
                          border-radius: 25px; 
                          font-weight: bold; 
                          display: inline-block;
                          box-shadow: 0 4px 15px rgba(255, 107, 157, 0.3);">
                  Verify My Email
                </a>
              </div>
              
              <p style="color: #666; line-height: 1.6; text-align: center;">
                If the button doesn't work, copy and paste this link into your browser:<br>
                <a href="${verificationLink}" style="color: #ff6b9d; word-break: break-all;">${verificationLink}</a>
              </p>
            </div>
            
            <div style="background: #fff; padding: 20px; border-radius: 10px; border-left: 4px solid #ff6b9d;">
              <h3 style="color: #333; margin-top: 0;">Important Information</h3>
              <ul style="color: #666; line-height: 1.6; padding-left: 20px;">
                <li>This link will expire in 24 hours</li>
                <li>If you didn't request this verification, please ignore this email</li>
                <li>For security, this link can only be used once</li>
                <li>After verification, you'll be redirected to complete your signup</li>
              </ul>
            </div>
            
            <div style="text-align: center; margin-top: 30px; color: #999; font-size: 14px;">
              <p>© 2024 Elomina. All rights reserved.</p>
              <p>This is an automated message, please do not reply to this email.</p>
            </div>
          </div>
        `
      };

      // Send email
      await transporter.sendMail(mailOptions);

      return res.status(200).json({ 
        message: 'Verification email sent successfully',
        expiresIn: 86400 // 24 hours in seconds
      });

    } catch (error) {
      console.error('Error sending verification email:', error);
      return res.status(500).json({ error: 'Internal server error' });
    }
  });
});

// Verify email verification token
exports.verifyEmailToken = functions.https.onRequest((req, res) => {
  return cors(req, res, async () => {
    // Handle preflight OPTIONS request
    if (req.method === 'OPTIONS') {
      return res.status(200).end();
    }
    
    if (req.method !== 'GET') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const { token } = req.query;

      if (!token) {
        return res.status(400).send(`
          <html>
            <head><title>Email Verification Failed</title></head>
            <body style="font-family: Arial, sans-serif; text-align: center; padding: 50px;">
              <h1 style="color: #ff6b9d;">Invalid Verification Link</h1>
              <p>No verification token provided.</p>
              <a href="https://capstone2-329da.web.app" style="color: #ff6b9d;">Return to App</a>
            </body>
          </html>
        `);
      }

      // Check verification token in database
      const tokenRef = admin.database().ref(`email_verification_tokens/${token}`);
      const snapshot = await tokenRef.once('value');
      const tokenData = snapshot.val();

      if (!tokenData) {
        return res.status(400).send(`
          <html>
            <head><title>Email Verification Failed</title></head>
            <body style="font-family: Arial, sans-serif; text-align: center; padding: 50px;">
              <h1 style="color: #ff6b9d;">Invalid Verification Link</h1>
              <p>This verification link is invalid or has expired.</p>
              <a href="https://capstone2-329da.web.app" style="color: #ff6b9d;">Return to App</a>
            </body>
          </html>
        `);
      }

      if (tokenData.used) {
        return res.status(400).send(`
          <html>
            <head><title>Email Already Verified</title></head>
            <body style="font-family: Arial, sans-serif; text-align: center; padding: 50px;">
              <h1 style="color: #ff6b9d;">Email Already Verified</h1>
              <p>This email has already been verified.</p>
              <a href="https://capstone2-329da.web.app/signup?email=${encodeURIComponent(tokenData.email)}" style="color: #ff6b9d;">Continue to Sign Up</a>
            </body>
          </html>
        `);
      }

      if (Date.now() > tokenData.expiresAt) {
        return res.status(400).send(`
          <html>
            <head><title>Verification Link Expired</title></head>
            <body style="font-family: Arial, sans-serif; text-align: center; padding: 50px;">
              <h1 style="color: #ff6b9d;">Verification Link Expired</h1>
              <p>This verification link has expired. Please request a new one.</p>
              <a href="https://capstone2-329da.web.app" style="color: #ff6b9d;">Return to App</a>
            </body>
          </html>
        `);
      }

      // Mark token as used
      await tokenRef.update({ used: true, usedAt: Date.now() });

      // Redirect to signup page with verified email
      return res.redirect(`https://capstone2-329da.web.app/signup?email=${encodeURIComponent(tokenData.email)}&verified=true`);

    } catch (error) {
      console.error('Error verifying email token:', error);
      return res.status(500).send(`
        <html>
          <head><title>Verification Error</title></head>
          <body style="font-family: Arial, sans-serif; text-align: center; padding: 50px;">
            <h1 style="color: #ff6b9d;">Verification Error</h1>
            <p>An error occurred during verification. Please try again.</p>
            <a href="https://capstone2-329da.web.app" style="color: #ff6b9d;">Return to App</a>
          </body>
        </html>
      `);
    }
  });
});