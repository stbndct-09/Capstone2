import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../services/user_service.dart';
import 'forgot_password_page.dart';

class TherapistLoginPage extends StatefulWidget {
  const TherapistLoginPage({super.key});

  @override
  State<TherapistLoginPage> createState() => _TherapistLoginPageState();
}

class _TherapistLoginPageState extends State<TherapistLoginPage> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final UserService _userService = UserService();

  bool _isLoading = false;
  String _errorMessage = '';
  // Removed unused debug fields

  // Login function with Firebase Authentication
  Future<void> login() async {
    if (emailController.text.trim().isEmpty ||
        passwordController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Please fill in all fields';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      // Authenticate with Firebase Auth
      UserCredential userCredential = await _auth.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      print(
        'DEBUG: Firebase Auth successful for UID: ${userCredential.user?.uid ?? 'Unknown'}',
      );

      // Check authorization with retry logic for better reliability
      bool isAuthorized = false;
      Map<dynamic, dynamic>? authData;
      int retryCount = 0;
      const maxRetries = 3;

      while (!isAuthorized && retryCount < maxRetries) {
        try {
          retryCount++;
          print('DEBUG: Authorization check attempt $retryCount');

          DatabaseEvent authEvent = await _database
              .child('authorized_therapists')
              .child(userCredential.user?.uid ?? '')
              .once();

          if (authEvent.snapshot.exists) {
            authData = authEvent.snapshot.value as Map<dynamic, dynamic>?;
            if (authData != null && authData['status'] == 'active') {
              isAuthorized = true;
              print('DEBUG: Authorization successful');
            } else {
              print(
                'DEBUG: Account not active, status: ${authData?['status']}',
              );
            }
          } else {
            print('DEBUG: UID not found in authorized_therapists');
          }
        } catch (dbError) {
          print('DEBUG: Database error on attempt $retryCount: $dbError');
          if (retryCount < maxRetries) {
            // Wait a bit before retrying
            await Future.delayed(Duration(milliseconds: 500 * retryCount));
          }
        }
      }

      if (!isAuthorized) {
        await _auth.signOut();
        if (mounted) {
          setState(() {
            if (authData == null) {
              _errorMessage =
                  'Access denied. Your UID is not authorized for mobile access. Only therapist accounts created by administrators can access this app.\n\nUID: ${userCredential.user!.uid}';
            } else {
              _errorMessage =
                  'Access denied. Your therapist account is not active. Status: ${authData['status'] ?? 'unknown'}. Please contact your administrator.';
            }
          });
        }
        return;
      }

      print(
        'DEBUG: UID ${userCredential.user!.uid} is authorized in whitelist',
      );

      // SECOND: Get therapist data from Realtime Database with retry logic
      DatabaseEvent? event;
      int dataRetryCount = 0;
      const int maxDataRetries = 3;

      while (dataRetryCount < maxDataRetries && event == null) {
        try {
          print(
            'DEBUG: Therapist data retrieval attempt ${dataRetryCount + 1}',
          );
          event = await _database
              .child('therapist')
              .child(userCredential.user!.uid)
              .once();
          print('DEBUG: Therapist data retrieved successfully');
        } catch (dbError) {
          print(
            'DEBUG: Database error on data retrieval attempt ${dataRetryCount + 1}: $dbError',
          );
          dataRetryCount++;
          if (dataRetryCount < maxDataRetries) {
            await Future.delayed(Duration(milliseconds: 500 * dataRetryCount));
          }
        }
      }

      if (event == null) {
        debugPrint(
          'Failed to get therapist data after $maxDataRetries attempts',
        );
        await _auth.signOut();
        if (mounted) {
          setState(() {
            _errorMessage =
                'Database connection error. Please try again later.';
          });
        }
        return;
      }

      if (event.snapshot.exists) {
        Map<dynamic, dynamic> userData =
            event.snapshot.value as Map<dynamic, dynamic>;

        // Strict role checking - ONLY therapists created by admin can access
        String userRole = (userData['role'] ?? '').toString().toLowerCase();
        String userPlatform = (userData['platform'] ?? '')
            .toString()
            .toLowerCase();
        bool isActive = userData['isActive'] ?? false;
        bool createdByAdmin = userData['createdBy'] != null;

        // Only allow access if:
        // 1. Role is EXACTLY 'therapist'
        // 2. Platform is EXACTLY 'mobile'
        // 3. Account is active
        // 4. Account was created by an admin
        bool isValidTherapist =
            userRole == 'therapist' &&
            userPlatform == 'mobile' &&
            isActive == true &&
            createdByAdmin;

        if (isValidTherapist) {
          try {
            // Update therapist data with proper defaults
            Map<String, dynamic> updateData = {
              'lastLogin': DateTime.now().toIso8601String(),
            };

            // Set defaults if missing (should already be set by admin)
            if (userData['role'] == null ||
                userData['role'].toString().isEmpty) {
              updateData['role'] = 'therapist';
              userData['role'] = 'therapist';
            }
            if (userData['platform'] == null ||
                userData['platform'].toString().isEmpty) {
              updateData['platform'] = 'mobile';
              userData['platform'] = 'mobile';
            }
            if (userData['name'] == null ||
                userData['name'].toString().isEmpty) {
              updateData['name'] =
                  userCredential.user!.displayName ??
                  userCredential.user!.email!.split('@')[0];
              userData['name'] = updateData['name'];
            }

            await _database
                .child('therapist')
                .child(userCredential.user!.uid)
                .update(updateData);

            // Store user data in UserService
            userData.addAll(updateData);
            _userService.setUserData(Map<String, dynamic>.from(userData));

            // Navigate to main app
            if (mounted) {
              // Add a small delay to ensure state is properly set
              await Future.delayed(const Duration(milliseconds: 100));
              if (mounted) {
                try {
                  Navigator.pushReplacementNamed(context, '/therapist-main');
                } catch (navError) {
                  debugPrint('Navigation error: $navError');
                  // Fallback navigation
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    '/therapist-main',
                    (route) => false,
                  );
                }
              }
            }
          } catch (updateError) {
            // Even if update fails, still allow login with existing data
            userData['lastLogin'] = DateTime.now().toIso8601String();
            _userService.setUserData(Map<String, dynamic>.from(userData));

            if (mounted) {
              // Add a longer delay to ensure authentication state is properly set
              await Future.delayed(const Duration(milliseconds: 1000));
              if (mounted) {
                try {
                  print('Navigating to therapist main app...');
                  Navigator.pushReplacementNamed(context, '/therapist-main');
                } catch (navError) {
                  debugPrint('Navigation error: $navError');
                  // Fallback navigation
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    '/therapist-main',
                    (route) => false,
                  );
                }
              }
            }
          }
        } else {
          // Access denied - not a valid therapist account
          await _auth.signOut();
          if (mounted) {
            setState(() {
              if (userRole != 'therapist') {
                _errorMessage =
                    'Access denied. Only therapist accounts can access this mobile app. Your role: "${userData['role'] ?? 'not set'}".';
              } else if (userPlatform != 'mobile') {
                _errorMessage =
                    'Access denied. This therapist account is not configured for mobile access. Platform: "${userData['platform'] ?? 'not set'}".';
              } else if (!isActive) {
                _errorMessage =
                    'Access denied. Your therapist account has been deactivated. Please contact your administrator.';
              } else if (!createdByAdmin) {
                _errorMessage =
                    'Access denied. Only therapist accounts created by administrators can access this app.';
              } else {
                _errorMessage =
                    'Access denied. Your account does not meet the requirements for mobile app access.';
              }
            });
          }
        }
      } else {
        // Therapist data not found in database - DENY ACCESS
        await _auth.signOut();
        if (mounted) {
          setState(() {
            _errorMessage =
                'Access denied. Your account was not found in the therapist database. Only therapist accounts created by administrators can access this mobile app. Please contact your administrator.';
          });
        }
      }
    } on FirebaseAuthException catch (e) {
      String errorMessage;
      switch (e.code) {
        case 'user-not-found':
          errorMessage = 'No account found with this email.';
          break;
        case 'wrong-password':
          errorMessage = 'Incorrect password.';
          break;
        case 'invalid-email':
          errorMessage = 'Invalid email address.';
          break;
        case 'user-disabled':
          errorMessage = 'This account has been disabled.';
          break;
        case 'too-many-requests':
          errorMessage = 'Too many failed attempts. Please try again later.';
          break;
        case 'network-request-failed':
          errorMessage =
              'Network error. Please check your internet connection.';
          break;
        case 'invalid-credential':
          errorMessage = 'Invalid email or password.';
          break;
        default:
          errorMessage = 'Authentication error: ${e.message ?? e.code}';
      }
      if (mounted) {
        setState(() {
          _errorMessage = errorMessage;
        });
      }
    } catch (e) {
      print('Login error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Login error: ${e.toString()}';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void forgotPassword() {
    showForgotPasswordDialog(context, initialEmail: emailController.text);
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE6F2EF),
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Top welcome section
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0xFF1B7F79),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(40),
                    bottomRight: Radius.circular(40),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 40,
                  horizontal: 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello!',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Welcome to Bvella Skin Therapist App',
                      style: TextStyle(fontSize: 18, color: Colors.white70),
                    ),
                    const SizedBox(height: 24),
                    // Plant/leaf icon (use a placeholder icon)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Icon(Icons.eco, color: Colors.white, size: 48),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              // Login card
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.symmetric(
                  vertical: 32,
                  horizontal: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 16,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Login',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B7F79),
                      ),
                      textAlign: TextAlign.left,
                    ),
                    const SizedBox(height: 24),
                    // Email field
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      enabled: !_isLoading,
                      decoration: InputDecoration(
                        hintText: 'Email',
                        filled: true,
                        fillColor: const Color(0xFFF3F7F6),
                        prefixIcon: Icon(Icons.email, color: Color(0xFF1B7F79)),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 18,
                          horizontal: 16,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Password field
                    TextField(
                      controller: passwordController,
                      obscureText: true,
                      enabled: !_isLoading,
                      decoration: InputDecoration(
                        hintText: 'Password',
                        filled: true,
                        fillColor: const Color(0xFFF3F7F6),
                        prefixIcon: Icon(Icons.lock, color: Color(0xFF1B7F79)),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 18,
                          horizontal: 16,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    // Forgot password link
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isLoading ? null : forgotPassword,
                        child: const Text(
                          'Forgot Password',
                          style: TextStyle(
                            color: Color(0xFF1B7F79),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    // Error message
                    if (_errorMessage.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(top: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          _errorMessage,
                          style: const TextStyle(color: Colors.red),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    const SizedBox(height: 24),
                    // Login button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B7F79),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isLoading
                            ? const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 12),
                                  Text("Logging in..."),
                                ],
                              )
                            : const Text(
                                "Login",
                                style: TextStyle(fontSize: 18),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              // Contact admin info
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F2EF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: const [
                      Icon(
                        Icons.info_outline,
                        color: Color(0xFF1B7F79),
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Need an account? Contact your administrator for therapist account creation.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF1B7F79),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Connection status
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 16, color: Colors.green),
                    SizedBox(width: 8),
                    Text(
                      "Connected to Admin System",
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.green,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
