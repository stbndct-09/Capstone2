import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../pages/app_selector_page.dart';
import '../pages/home_page.dart';
import '../pages/therapist_main_app.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        // Show loading while checking auth state
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // If user is not authenticated, show app selector
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const AppSelectorPage();
        }

        final user = authSnapshot.data!;

        // Check if user is authorized in customer_accounts or therapist accounts
        return FutureBuilder<List<DataSnapshot>>(
          future: Future.wait([
            FirebaseDatabase.instance
                .ref('customer_accounts')
                .child(user.uid)
                .get(),
            FirebaseDatabase.instance
                .ref('authorized_therapists')
                .child(user.uid)
                .get(),
          ]),
          builder: (context, snapshots) {
            // Show loading while checking account status
            if (snapshots.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final customerSnapshot = snapshots.data![0];
            final therapistSnapshot = snapshots.data![1];

            // Check if user is a customer
            if (customerSnapshot.exists) {
              return _buildCustomerHome(accountData: customerSnapshot.value as Map<dynamic, dynamic>?);
            }
            
            // Check if user is a therapist
            if (therapistSnapshot.exists) {
              return _buildTherapistHome();
            }

            // User is authenticated but not authorized - sign them out and show app selector
            FirebaseAuth.instance.signOut();
            return const AppSelectorPage();
          },
        );
      },
    );
  }

  Widget _buildCustomerHome({Map<dynamic, dynamic>? accountData}) {
    if (accountData == null) {
      FirebaseAuth.instance.signOut();
      return const AppSelectorPage();
    }

    // Check if account is active
    final status = accountData['status'] as String? ?? 'inactive';
    if (status != 'active') {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.block, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  'Account Inactive',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your account status is: $status',
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => FirebaseAuth.instance.signOut(),
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Customer is authorized and active - show home page
    return const HomePage();
  }

  Widget _buildTherapistHome() {
    // Therapist is authorized - show therapist main app
    return const TherapistMainApp();
  }
}