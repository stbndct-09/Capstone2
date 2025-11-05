import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../pages/login_page.dart';

class AuthGuard extends StatelessWidget {
  final Widget child;
  final String? redirectRoute;

  const AuthGuard({Key? key, required this.child, this.redirectRoute})
    : super(key: key);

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

        // If user is not authenticated, redirect to login
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const LoginPage();
        }

        final user = authSnapshot.data!;

        // Check if user is authorized in customer_accounts
        return FutureBuilder<DataSnapshot>(
          future: FirebaseDatabase.instance
              .ref('customer_accounts')
              .child(user.uid)
              .get(),
          builder: (context, accountSnapshot) {
            // Show loading while checking account status
            if (accountSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            // Check if user account exists and is active
            if (!accountSnapshot.hasData || !accountSnapshot.data!.exists) {
              // User is authenticated but not authorized - sign them out
              FirebaseAuth.instance.signOut();
              return const LoginPage();
            }

            final accountData =
                accountSnapshot.data!.value as Map<dynamic, dynamic>?;

            if (accountData == null) {
              FirebaseAuth.instance.signOut();
              return const LoginPage();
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
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: () {
                            FirebaseAuth.instance.signOut();
                            Navigator.of(
                              context,
                            ).pushReplacementNamed('/login');
                          },
                          child: const Text('Back to Login'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            // User is authenticated and authorized - show the protected content
            return child;
          },
        );
      },
    );
  }
}
