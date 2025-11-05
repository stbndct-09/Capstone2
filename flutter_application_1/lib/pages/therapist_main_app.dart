import 'package:flutter/material.dart';
import 'dart:async';
import 'therapist_settings_page.dart';
import 'therapist_appointment_page.dart';
import '../services/user_service.dart';
import '../services/auth_guard.dart';

class TherapistMainApp extends StatefulWidget {
  const TherapistMainApp({super.key});

  @override
  State<TherapistMainApp> createState() => _TherapistMainAppState();
}

class _TherapistMainAppState extends State<TherapistMainApp> {
  final UserService _userService = UserService();
  bool _showWelcomeDialog = false;
  late StreamSubscription _userDataSubscription;

  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      AuthGuard(
        pageName: 'Appointments',
        child: const TherapistAppointmentPage(),
      ),
    ];
    _checkUserProfile();
    _setupUserDataListener();
  }

  // Listen for user data changes and refresh UI
  void _setupUserDataListener() {
    _userDataSubscription = _userService.userDataStream.listen((userData) {
      if (mounted) {
        setState(() {
          // This will trigger a rebuild of the UI with updated data
        });
        print('TherapistMainApp: User data updated, refreshing UI');
      }
    });
  }

  @override
  void dispose() {
    _userDataSubscription.cancel();
    super.dispose();
  }

  void _checkUserProfile() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final userData = _userService.currentUserData;
      if (userData != null) {
        // Check if user profile is incomplete
        bool isIncomplete =
            userData['name'] == null ||
            userData['name'].toString().isEmpty ||
            userData['contact'] == null ||
            userData['contact'].toString().isEmpty ||
            userData['address'] == null ||
            userData['address'].toString().isEmpty ||
            userData['specialization'] == null ||
            userData['specialization'].toString().isEmpty;

        if (isIncomplete) {
          setState(() {
            _showWelcomeDialog = true;
          });
          _showProfileIncompleteDialog();
        }
      }
    });
  }

  void _logout(BuildContext context) async {
    // Sign out from Firebase and clear user data
    await _userService.signOut();

    // Go back to AppSelector
    if (mounted) {
      try {
        // Add a small delay to ensure state is properly set
        await Future.delayed(const Duration(milliseconds: 100));
        if (mounted) {
          Navigator.pushReplacementNamed(context, '/app-selector');
        }
      } catch (navError) {
        print('Navigation error: $navError');
        // Fallback navigation
        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            '/app-selector',
            (route) => false,
          );
        }
      }
    }
  }

  void _showProfileIncompleteDialog() {
    if (!_showWelcomeDialog) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.person_add, color: Colors.teal.shade600),
              const SizedBox(width: 8),
              const Text('Welcome to Therapist App!'),
            ],
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'To get started, please complete your profile with the following information:',
                style: TextStyle(fontSize: 16),
              ),
              SizedBox(height: 12),
              Text('• Full Name'),
              Text('• Contact Number'),
              Text('• Address'),
              Text('• Specialization'),
              SizedBox(height: 12),
              Text(
                'This will help your patients find and contact you easily.',
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                setState(() {
                  _showWelcomeDialog = false;
                });
              },
              child: const Text('Later'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                setState(() {
                  _showWelcomeDialog = false;
                });
                _openSettings(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Update Profile'),
            ),
          ],
        );
      },
    );
  }

  void _openSettings(BuildContext context) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const AuthGuard(
          pageName: 'Settings',
          child: TherapistSettingsPage(),
        ),
      ),
    );

    // Refresh user data when returning from settings
    if (result == true || result == null) {
      await _userService.loadUserData();
      if (mounted) {
        setState(() {
          // Force rebuild to show updated data
        });
      }
    }
  }

  Widget _buildProfileInfo(String label, String value, IconData icon) {
    bool isEmpty = value == 'Not set' || value.isEmpty;
    return ListTile(
      leading: Icon(icon, color: isEmpty ? Colors.grey : Colors.teal, size: 20),
      title: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isEmpty ? Colors.red.shade50 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
          border: isEmpty ? Border.all(color: Colors.red.shade200) : null,
        ),
        child: Row(
          children: [
            Text(
              '$label: ',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            Expanded(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  color: isEmpty ? Colors.red.shade700 : Colors.black87,
                  fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      pageName: 'Therapist Dashboard',
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Therapist Dashboard',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              // Removed the 'Appointments' Text widget here as requested.
              // If you need a small gap below the title, optionally keep:
              // const SizedBox(height: 4),
            ],
          ),
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
        ),
        drawer: Drawer(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              DrawerHeader(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.teal.shade400, Colors.teal.shade600],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.person, size: 35, color: Colors.teal),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _userService.userName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Therapist',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              // Dynamic Profile Information from Firebase
              _buildProfileInfo(
                'Name',
                _userService.currentUserData?['name'] ?? 'Not set',
                Icons.person,
              ),
              _buildProfileInfo('Email', _userService.userEmail, Icons.email),
              _buildProfileInfo(
                'Contact',
                _userService.currentUserData?['contact'] ?? 'Not set',
                Icons.phone,
              ),
              _buildProfileInfo(
                'Address',
                _userService.currentUserData?['address'] ?? 'Not set',
                Icons.location_on,
              ),
              _buildProfileInfo(
                'Specialization',
                _userService.currentUserData?['specialization'] ?? 'Not set',
                Icons.medical_services,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.settings),
                title: const Text("Settings"),
                onTap: () {
                  Navigator.pop(context); // close drawer
                  _openSettings(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text("Log Out"),
                onTap: () {
                  Navigator.pop(context); // close drawer
                  _logout(context);
                },
              ),
            ],
          ),
        ),
        body: _pages[0],
      ),
    );
  }
}
