import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async';

class UserService {
  static final UserService _instance = UserService._internal();
  factory UserService() => _instance;
  UserService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Stream controller for user data updates
  final StreamController<Map<String, dynamic>> _userDataController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get userDataStream => _userDataController.stream;

  Map<String, dynamic>? _currentUserData;
  User? get currentUser => _auth.currentUser;
  Map<String, dynamic>? get currentUserData => _currentUserData;

  // Set user data after login
  void setUserData(Map<String, dynamic> userData) {
    _currentUserData = userData;
    _userDataController.add(userData);
  }

  // Get current user's name
  String get userName =>
      _currentUserData?['name'] ??
      _currentUserData?['email']?.split('@')[0] ??
      'User';

  // Get current user's email
  String get userEmail => _currentUserData?['email'] ?? '';

  // Check if user is authenticated and is a valid therapist
  bool get isTherapistAuthenticated {
    if (currentUser == null || _currentUserData == null) return false;

    String userRole = (_currentUserData!['role'] ?? '')
        .toString()
        .toLowerCase();
    String userPlatform = (_currentUserData!['platform'] ?? '')
        .toString()
        .toLowerCase();
    bool isActive = _currentUserData!['isActive'] ?? false;
    bool createdByAdmin =
        _currentUserData!['createdBy'] != null ||
        _currentUserData!['createdByAdmin'] == true;

    // Strict validation - ONLY admin-created therapists with mobile platform access
    // Note: UID authorization is checked during login, so if user got this far they're authorized
    return userRole == 'therapist' &&
        userPlatform == 'mobile' &&
        isActive == true &&
        createdByAdmin == true;
  }

  // Check if current user's UID is in authorized therapists list
  Future<bool> checkUIDAuthorization() async {
    if (currentUser == null) {
      print('UserService: No current user for UID authorization check');
      return false;
    }

    try {
      print('UserService: Checking UID authorization for: ${currentUser!.uid}');
      DatabaseEvent event = await _database
          .child('authorized_therapists')
          .child(currentUser!.uid)
          .once();

      if (!event.snapshot.exists) {
        print(
          'UserService: UID ${currentUser!.uid} not found in authorized_therapists',
        );
        return false;
      }

      Map<dynamic, dynamic>? authData =
          event.snapshot.value as Map<dynamic, dynamic>?;
      bool isAuthorized =
          authData != null &&
          authData['status'] == 'active' &&
          authData['email'] != null &&
          authData['createdBy'] != null;

      if (!isAuthorized) {
        print('UserService: UID ${currentUser!.uid} authorization failed');
        print('  Status: ${authData?['status']}');
        print('  Email: ${authData?['email']}');
        print('  CreatedBy: ${authData?['createdBy']}');
      }

      return isAuthorized;
    } catch (e) {
      print('Error checking UID authorization: $e');
      return false;
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
    _currentUserData = null;
  }

  // Update therapist profile data with Firebase save and notification
  Future<void> updateUserProfile(Map<String, dynamic> updates) async {
    if (currentUser == null) {
      throw Exception('No authenticated user found');
    }

    try {
      // Add timestamp for tracking
      updates['profileUpdatedAt'] = DateTime.now().toIso8601String();

      print('UserService: Updating profile for user ${currentUser!.uid}');
      print('UserService: Updates: $updates');

      // Save to Firebase Realtime Database
      await _database
          .child('therapist')
          .child(currentUser!.uid)
          .update(updates);

      // If email is being updated, also update the authorized_therapists entry
      if (updates.containsKey('email')) {
        await _database
            .child('authorized_therapists')
            .child(currentUser!.uid)
            .update({
              'email': updates['email'],
              'emailUpdatedAt':
                  updates['emailUpdatedAt'] ?? DateTime.now().toIso8601String(),
            });
        print('UserService: Updated email in authorized_therapists as well');
      }

      // Update local data
      if (_currentUserData != null) {
        _currentUserData!.addAll(updates);
      } else {
        _currentUserData = updates;
      }

      // Notify listeners about the update
      _userDataController.add(_currentUserData!);

      print('UserService: Profile updated successfully in Firebase');
      print('UserService: Updated local data: $_currentUserData');
    } catch (e) {
      print('UserService: Error updating profile: $e');
      throw Exception('Failed to update profile: $e');
    }
  }

  // Load therapist data from database
  Future<Map<String, dynamic>?> loadUserData() async {
    if (currentUser != null) {
      try {
        print('UserService: Loading user data for UID: ${currentUser!.uid}');
        DatabaseEvent event = await _database
            .child('therapist')
            .child(currentUser!.uid)
            .once();
        if (event.snapshot.exists) {
          _currentUserData = Map<String, dynamic>.from(
            event.snapshot.value as Map,
          );
          _userDataController.add(_currentUserData!);
          print(
            'UserService: User data loaded successfully: ${_currentUserData?['name']}',
          );
          return _currentUserData;
        } else {
          print(
            'UserService: No therapist data found for UID: ${currentUser!.uid}',
          );
        }
      } catch (e) {
        print('UserService: Error loading user data: $e');
      }
    } else {
      print('UserService: No current user found');
    }
    return null;
  }

  // Clean up stream controller
  void dispose() {
    _userDataController.close();
  }
}
