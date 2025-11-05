import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const VerificationPage(),
    );
  }
}

class VerificationPage extends StatefulWidget {
  const VerificationPage({super.key});

  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  bool _isSending = false;
  bool _isVerifying = false;
  bool _linkSent = false;
  String? _sentToEmail;
  final TextEditingController _emailController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Email Verification')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _emailController,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      border: OutlineInputBorder(),
                    ),
                    enabled: !_linkSent,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isSending || _linkSent
                          ? null
                          : () async {
                              final email = _emailController.text.trim();
                              if (email.isEmpty || !email.contains('@')) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter a valid email'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }
                              setState(() => _isSending = true);
                              try {
                                // Create a temp user to send verification
                                await _auth.createUserWithEmailAndPassword(
                                  email: email,
                                  password: 'TempPassword123!',
                                );
                              } catch (e) {
                                // Ignore if user already exists
                              }
                              try {
                                User? user = _auth.currentUser;
                                if (user == null || user.email != email) {
                                  final signInMethods = await _auth
                                      .fetchSignInMethodsForEmail(email);
                                  if (signInMethods.isNotEmpty) {
                                    await _auth.signInWithEmailAndPassword(
                                      email: email,
                                      password: 'TempPassword123!',
                                    );
                                  }
                                  user = _auth.currentUser;
                                }
                                await user?.sendEmailVerification();
                                setState(() {
                                  _linkSent = true;
                                  _sentToEmail = email;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Verification link sent to $email. Please check your inbox.',
                                    ),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              } catch (e) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Failed to send verification: $e',
                                    ),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                              setState(() => _isSending = false);
                            },
                      child: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Send Verification Link'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (_linkSent)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    const Text(
                      'After clicking the verification link in your email, click the button below to continue.',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isVerifying
                            ? null
                            : () async {
                                setState(() => _isVerifying = true);
                                await _auth.currentUser?.reload();
                                final user = _auth.currentUser;
                                if (user != null && user.emailVerified) {
                                  Navigator.pushReplacementNamed(
                                    context,
                                    '/signup',
                                    arguments: _sentToEmail,
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Email not verified yet. Please check your inbox.',
                                      ),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                                setState(() => _isVerifying = false);
                              },
                        child: _isVerifying
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Continue to Sign Up'),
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
}
