import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({Key? key}) : super(key: key);

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController contactController = TextEditingController();
  final TextEditingController addressController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = false;
  bool _isSaving = false;
  Map<String, dynamic>? _userData;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    contactController.dispose();
    addressController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final user = _auth.currentUser;
      if (user != null) {
        print('Loading profile for user: ${user.uid}');

        // Try customer_authentication first
        try {
          DataSnapshot snapshot = await _database
              .child('customer_authentication')
              .child(user.uid)
              .get();

          if (snapshot.exists) {
            _userData = Map<String, dynamic>.from(snapshot.value as Map);
            print(
              'Profile data loaded from customer_authentication: ${_userData?['name']}',
            );
          } else {
            print(
              'No data in customer_authentication, trying customer_accounts...',
            );

            // Try customer_accounts as fallback
            DataSnapshot accountsSnapshot = await _database
                .child('customer_accounts')
                .child(user.uid)
                .get();

            if (accountsSnapshot.exists) {
              _userData = Map<String, dynamic>.from(
                accountsSnapshot.value as Map,
              );
              print(
                'Profile data loaded from customer_accounts: ${_userData?['name']}',
              );
            } else {
              print('No profile data found in either collection');
              // Initialize with Firebase Auth data
              _userData = {
                'name': user.displayName ?? '',
                'email': user.email ?? '',
                'contactNumber': '',
                'address': '',
              };
              print('Using Firebase Auth fallback data');
            }
          }
        } catch (e) {
          print('Error loading from customer_authentication: $e');
          // Try customer_accounts as fallback
          try {
            DataSnapshot accountsSnapshot = await _database
                .child('customer_accounts')
                .child(user.uid)
                .get();

            if (accountsSnapshot.exists) {
              _userData = Map<String, dynamic>.from(
                accountsSnapshot.value as Map,
              );
              print(
                'Profile data loaded from customer_accounts (fallback): ${_userData?['name']}',
              );
            } else {
              // Initialize with Firebase Auth data
              _userData = {
                'name': user.displayName ?? '',
                'email': user.email ?? '',
                'contactNumber': '',
                'address': '',
              };
              print('Using Firebase Auth fallback data');
            }
          } catch (e2) {
            print('Error loading from customer_accounts: $e2');
            // Initialize with Firebase Auth data
            _userData = {
              'name': user.displayName ?? '',
              'email': user.email ?? '',
              'contactNumber': '',
              'address': '',
            };
            print('Using Firebase Auth fallback data');
          }
        }

        // Populate the form fields with user data
        setState(() {
          nameController.text = _userData!['name'] ?? '';
          emailController.text = _userData!['email'] ?? '';
          contactController.text = _userData!['contactNumber'] ?? '';
          addressController.text = _userData!['address'] ?? '';
        });

        print(
          'Form populated with: Name=${nameController.text}, Email=${emailController.text}',
        );

        // If no profile data exists, create a basic profile
        if ((_userData!['name'] ?? '').isEmpty &&
            (user.displayName ?? '').isNotEmpty) {
          print('Creating initial profile for user');
          await _createInitialProfile(user);
        }
      } else {
        print('No authenticated user found');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Please log in to view your profile"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error loading user data: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to load profile data: ${e.toString()}"),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _createInitialProfile(User user) async {
    try {
      final profileData = {
        'uid': user.uid,
        'name': user.displayName ?? '',
        'email': user.email ?? '',
        'contactNumber': '',
        'address': '',
        'createdAt': DateTime.now().toIso8601String(),
        'isActive': true,
      };

      // Create profile in customer_authentication
      await _database
          .child('customer_authentication')
          .child(user.uid)
          .set(profileData);

      // Also create in customer_accounts for consistency
      await _database
          .child('customer_accounts')
          .child(user.uid)
          .set(profileData);

      print('Initial profile created for user: ${user.uid}');

      // Reload the data
      await _loadUserData();
    } catch (e) {
      print('Error creating initial profile: $e');
    }
  }

  Future<void> _saveProfile() async {
    if (nameController.text.trim().isEmpty ||
        emailController.text.trim().isEmpty ||
        contactController.text.trim().isEmpty ||
        addressController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Please fill in all fields"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final user = _auth.currentUser;
      if (user != null) {
        // Update user data in customer_accounts collection
        await _database.child('customer_accounts').child(user.uid).update({
          'name': nameController.text.trim(),
          'email': emailController.text.trim(),
          'contactNumber': contactController.text.trim(),
          'address': addressController.text.trim(),
          'updatedAt': DateTime.now().toIso8601String(),
        });

        // Also update customer_authentication for appointment system
        print(
          'Saving profile to customer_authentication: ${nameController.text.trim()}',
        );
        await _database
            .child('customer_authentication')
            .child(user.uid)
            .update({
              'name': nameController.text.trim(),
              'email': emailController.text.trim(),
              'contactNumber': contactController.text.trim(),
              'address': addressController.text.trim(),
              'updatedAt': DateTime.now().toIso8601String(),
            });
        print('Profile saved successfully to customer_authentication');

        // Update Firebase Auth email if it changed
        if (emailController.text.trim() != user.email) {
          await user.updateEmail(emailController.text.trim());
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Profile updated successfully!"),
            backgroundColor: Colors.green,
          ),
        );

        // Reload user data to reflect changes
        await _loadUserData();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to update profile: ${e.toString()}"),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        title: const Text("My Profile"),
        backgroundColor: Colors.pink[300],
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadUserData,
            icon: Icon(Icons.refresh),
            tooltip: "Refresh Profile",
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Colors.pink[400]!,
                    ),
                  ),
                  SizedBox(height: 16),
                  Text(
                    "Loading profile...",
                    style: TextStyle(color: Colors.pink[700], fontSize: 16),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const SizedBox(height: 20),

                  // Profile Header
                  Container(
                    padding: EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.pink.withOpacity(0.1),
                          blurRadius: 10,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 40,
                          backgroundColor: Colors.pink[200],
                          child: Icon(
                            Icons.person,
                            size: 40,
                            color: Colors.pink[700],
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          _userData?['name'] ?? 'Loading...',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.pink[800],
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          _userData?['email'] ?? '',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Profile Form
                  Container(
                    padding: EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.pink.withOpacity(0.1),
                          blurRadius: 10,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Profile Information",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.pink[800],
                          ),
                        ),
                        SizedBox(height: 20),
                        _buildTextField(
                          controller: nameController,
                          label: 'Full Name',
                          icon: Icons.person,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: emailController,
                          label: 'Email Address',
                          icon: Icons.email,
                          keyboardType: TextInputType.emailAddress,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: contactController,
                          label: 'Contact Number',
                          icon: Icons.phone,
                          keyboardType: TextInputType.phone,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: addressController,
                          label: 'Address',
                          icon: Icons.home,
                          maxLines: 2,
                        ),
                        const SizedBox(height: 30),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _isSaving ? null : _saveProfile,
                            icon: _isSaving
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : Icon(Icons.save),
                            label: Text(
                              _isSaving ? "Saving..." : "Save Changes",
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.pink[400],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 16,
                                horizontal: 32,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              elevation: 5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.pink[700]),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: Colors.pink[200]!),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: Colors.pink[200]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: Colors.pink[400]!, width: 2),
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
