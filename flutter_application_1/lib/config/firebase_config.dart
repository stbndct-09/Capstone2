class FirebaseConfig {
  // Firebase project ID
  static const String projectId = 'capstone2-329da';

  // Firebase Functions base URL
  static String get functionsBaseUrl =>
      'https://us-central1-$projectId.cloudfunctions.net';

  // Function endpoints
  static String get sendVerificationEmailUrl =>
      '$functionsBaseUrl/sendVerificationEmail';
  static String get verifyEmailTokenUrl => '$functionsBaseUrl/verifyEmailToken';
  static String get sendPasswordResetEmailUrl =>
      '$functionsBaseUrl/sendPasswordResetEmail';
  static String get verifyResetTokenUrl => '$functionsBaseUrl/verifyResetToken';
  static String get resetPasswordUrl => '$functionsBaseUrl/resetPassword';
}
