import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/user_service.dart';
import '../pages/therapist_login_page.dart';

/// Authentication Guard widget that wraps pages requiring authentication
/// Automatically redirects to login if user is not authenticated
class AuthGuard extends StatelessWidget {
  final Widget child;
  final String pageName;

  const AuthGuard({super.key, required this.child, required this.pageName});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _validateAuthentication(),
      builder: (context, snapshot) {
        // Loading state
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(
              title: Text(pageName),
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
            ),
            body: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.teal),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Verifying authentication...',
                    style: TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
          );
        }

        // Check authentication result
        if (snapshot.hasData && snapshot.data == true) {
          // User is authenticated, show the protected page
          return child;
        } else {
          // User is not authenticated, redirect to login
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (context) => const TherapistLoginPage(),
              ),
              (route) => false,
            );
          });

          return Scaffold(
            appBar: AppBar(
              title: const Text('Access Denied'),
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            body: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline, size: 64, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'Authentication Required',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Please log in to access this page',
                    style: TextStyle(fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 16),
                  CircularProgressIndicator(),
                  SizedBox(height: 8),
                  Text('Redirecting to login...'),
                ],
              ),
            ),
          );
        }
      },
    );
  }

  /// Validates user authentication and authorization
  Future<bool> _validateAuthentication() async {
    try {
      final userService = UserService();

      // Check if user is signed in with Firebase Auth
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        print('AuthGuard: No Firebase Auth user found for $pageName');
        return false;
      }

      print('AuthGuard: Firebase Auth user found: ${currentUser.uid}');

      // Give a small delay to ensure authentication state is properly set
      await Future.delayed(const Duration(milliseconds: 500));

      // Check if UserService has authenticated therapist data
      if (!userService.isTherapistAuthenticated) {
        print(
          'AuthGuard: User is not authenticated as therapist for $pageName, attempting to load data...',
        );

        // Try to reload user data with retry mechanism
        bool dataLoaded = false;
        for (int attempt = 0; attempt < 3; attempt++) {
          try {
            await userService.loadUserData();
            if (userService.isTherapistAuthenticated) {
              dataLoaded = true;
              break;
            }
            if (attempt < 2) {
              print('AuthGuard: Attempt ${attempt + 1} failed, retrying...');
              await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
            }
          } catch (e) {
            print(
              'AuthGuard: Error loading user data (attempt ${attempt + 1}): $e',
            );
            if (attempt < 2) {
              await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
            }
          }
        }

        if (!dataLoaded) {
          print(
            'AuthGuard: Failed to load user data after 3 attempts for $pageName',
          );
          return false;
        }
      }

      // Additional UID authorization check with retry
      bool isUIDAuthorized = false;
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          isUIDAuthorized = await userService.checkUIDAuthorization();
          if (isUIDAuthorized) break;

          if (attempt < 2) {
            print(
              'AuthGuard: UID authorization attempt ${attempt + 1} failed, retrying...',
            );
            await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
          }
        } catch (e) {
          print(
            'AuthGuard: Error checking UID authorization (attempt ${attempt + 1}): $e',
          );
          if (attempt < 2) {
            await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
          }
        }
      }

      if (!isUIDAuthorized) {
        print(
          'AuthGuard: UID authorization failed after 3 attempts for $pageName',
        );
        // Don't sign out immediately - let the user try again
        return false;
      }

      print('AuthGuard: Authentication validated for $pageName');
      return true;
    } catch (e) {
      print('AuthGuard: Authentication validation error for $pageName: $e');
      return false;
    }
  }
}

/// Mixin for pages that need authentication
/// Provides common authentication utilities
mixin AuthenticationMixin<T extends StatefulWidget> on State<T> {
  final UserService _userService = UserService();

  /// Get current user profile data
  Map<String, dynamic> get userProfile => _userService.currentUserData ?? {};

  /// Get current user name for display
  String get currentUserName => _userService.userName;

  /// Get current user email
  String get currentUserEmail => _userService.userEmail;

  /// Get current user ID
  String get currentUserId => FirebaseAuth.instance.currentUser?.uid ?? '';

  /// Check if user is authenticated
  bool get isAuthenticated => _userService.isTherapistAuthenticated;

  /// Get source string for appointment actions (includes user name)
  String get actionSource => 'Therapist ($currentUserName)';

  /// Logout and redirect to login page
  Future<void> logout() async {
    try {
      await _userService.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const TherapistLoginPage()),
          (route) => false,
        );
      }
    } catch (e) {
      print('AuthenticationMixin: Logout error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Logout error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Show authentication error dialog
  void showAuthError(String message) {
    if (mounted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Authentication Error'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                logout();
              },
              child: const Text('Login Again'),
            ),
          ],
        ),
      );
    }
  }

  /// Validate authentication before performing sensitive actions
  Future<bool> validateAuthBeforeAction() async {
    if (!isAuthenticated) {
      showAuthError('You are not authenticated. Please log in again.');
      return false;
    }

    try {
      final isUIDAuthorized = await _userService.checkUIDAuthorization();
      if (!isUIDAuthorized) {
        showAuthError('Your authorization has expired. Please log in again.');
        return false;
      }
      return true;
    } catch (e) {
      showAuthError('Authentication verification failed: $e');
      return false;
    }
  }
}
