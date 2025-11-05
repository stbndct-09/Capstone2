import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({Key? key}) : super(key: key);

  @override
  _SignUpPageState createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _contactNumber = TextEditingController();
  final _address = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();

  String? _verifiedEmail;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  bool _isLoading = false;
  bool _emailVerified = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Get the verified email from navigation arguments
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args != null && args is String && args.isNotEmpty) {
      _verifiedEmail = args;
      if (_email.text.isEmpty) {
        _email.text = _verifiedEmail!;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[100],
        title: Text(
          "Sign Up",
          style: TextStyle(color: Colors.pink[900], fontFamily: 'Poppins'),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: ListView(
            children: [
              // Name Field
              TextFormField(
                controller: _name,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return "Name required";
                  final nameParts = v.trim().split(RegExp(r'\s+'));
                  if (nameParts.length < 2) return "Enter first and last name";
                  if (!RegExp(r'^[A-Za-z ]+$').hasMatch(v.trim()))
                    return "Name must contain only letters and spaces";
                  return null;
                },
                decoration: InputDecoration(
                  labelText: "Full Name",
                  prefixIcon: Icon(Icons.person),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
              ),
              SizedBox(height: 15),

              // Email Field
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                enabled: !_emailVerified,
                validator: (v) {
                  if (v == null || v.isEmpty) return "Email required";
                  if (!RegExp(r"^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$").hasMatch(v))
                    return "Enter a valid email (e.g., example@gmail.com)";
                  return null;
                },
                decoration: InputDecoration(
                  labelText: _emailVerified ? 'Verified Email' : 'Email',
                  prefixIcon: Icon(
                    _emailVerified ? Icons.verified : Icons.email,
                  ),
                  suffixIcon: _emailVerified
                      ? Icon(Icons.check_circle, color: Colors.green)
                      : null,
                  filled: true,
                  fillColor: _emailVerified ? Colors.green[50] : Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
                style: _emailVerified
                    ? const TextStyle(color: Colors.grey)
                    : null,
              ),
              SizedBox(height: 15),

              // Contact Number Field
              TextFormField(
                controller: _contactNumber,
                keyboardType: TextInputType.phone,
                validator: (v) {
                  if (v == null || v.isEmpty) return "Contact number required";
                  final trimmed = v.trim();
                  if (!RegExp(r'^09\d{9}$').hasMatch(trimmed))
                    return "Must start with 09 and be 11 digits";
                  return null;
                },
                decoration: InputDecoration(
                  labelText: "Contact Number",
                  prefixIcon: Icon(Icons.phone),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
              ),
              SizedBox(height: 15),

              // Address Field
              TextFormField(
                controller: _address,
                maxLines: 2,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return "Address required";
                  if (v.trim().length < 5)
                    return "Address must be at least 5 characters";
                  return null;
                },
                decoration: InputDecoration(
                  labelText: "Address",
                  prefixIcon: Icon(Icons.location_on),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
              ),
              SizedBox(height: 15),

              // Password Field
              TextFormField(
                controller: _password,
                obscureText: true,
                validator: (v) {
                  if (v == null || v.isEmpty) return "Password required";

                  // Comprehensive password validation based on image rules
                  if (v.length < 8) {
                    return "Password must be at least 8 characters";
                  }
                  if (v.length > 4096) {
                    return "Password must be no more than 4096 characters";
                  }

                  // Require uppercase character
                  if (!RegExp(r'[A-Z]').hasMatch(v)) {
                    return "Password must contain at least one uppercase letter";
                  }

                  // Require lowercase character
                  if (!RegExp(r'[a-z]').hasMatch(v)) {
                    return "Password must contain at least one lowercase letter";
                  }

                  // Require numeric character
                  if (!RegExp(r'[0-9]').hasMatch(v)) {
                    return "Password must contain at least one number";
                  }

                  return null;
                },
                decoration: InputDecoration(
                  labelText: "Password",
                  hintText: "8+ chars, uppercase, lowercase, number",
                  prefixIcon: Icon(Icons.lock),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                  helperText:
                      "Password must contain: 8+ characters, uppercase letter, lowercase letter, and number",
                  helperMaxLines: 2,
                ),
              ),
              SizedBox(height: 15),

              // Confirm Password Field
              TextFormField(
                controller: _confirmPassword,
                obscureText: true,
                validator: (v) {
                  if (v == null || v.isEmpty)
                    return "Confirm password required";
                  if (v != _password.text) return "Passwords do not match";
                  return null;
                },
                decoration: InputDecoration(
                  labelText: "Confirm Password",
                  prefixIcon: Icon(Icons.lock_outline),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
              ),
              SizedBox(height: 30),

              // Create Account Button
              Center(
                child: ElevatedButton(
                  onPressed: _isLoading
                      ? null
                      : () async {
                          final email = _email.text.trim();
                          if (email.isEmpty ||
                              !RegExp(
                                r"^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$",
                              ).hasMatch(email)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter a valid email'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          if (!_form.currentState!.validate()) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please fill all fields correctly.',
                                ),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          setState(() {
                            _isLoading = true;
                          });
                          try {
                            // Create temp user and send verification link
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
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Verification link sent to $email. Please check your inbox.',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                            // Wait for verification
                            bool verified = false;
                            for (int i = 0; i < 60; i++) {
                              // Wait up to 60 seconds
                              await Future.delayed(Duration(seconds: 2));
                              await _auth.currentUser?.reload();
                              if (_auth.currentUser?.emailVerified ?? false) {
                                verified = true;
                                break;
                              }
                            }
                            if (!verified) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Email not verified yet. Please check your inbox and click the link.',
                                  ),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              setState(() {
                                _isLoading = false;
                              });
                              return;
                            }
                            // Now create real account with user data and password
                            await _auth.currentUser
                                ?.delete(); // Remove temp account
                            UserCredential userCredential = await _auth
                                .createUserWithEmailAndPassword(
                                  email: email,
                                  password: _password.text,
                                );
                            String uid = userCredential.user!.uid;
                            final userData = {
                              'email': email,
                              'name': _name.text.trim(),
                              'contactNumber': _contactNumber.text.trim(),
                              'address': _address.text.trim(),
                              'status': 'active',
                              'role': 'customer',
                              'createdAt': DateTime.now().toIso8601String(),
                            };
                            await _database
                                .child('customer_accounts')
                                .child(uid)
                                .set(userData);
                            await _database
                                .child('customer_authentication')
                                .child(uid)
                                .set(userData);
                            await _auth.signOut();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Account created successfully! Please log in to continue.',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                            Navigator.pushReplacementNamed(context, '/login');
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to create account: $e'),
                                backgroundColor: Colors.red,
                              ),
                            );
                          } finally {
                            setState(() {
                              _isLoading = false;
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.pink[700],
                    shape: StadiumBorder(),
                    padding: EdgeInsets.symmetric(horizontal: 50, vertical: 18),
                    elevation: 5,
                  ),
                  child: _isLoading
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                      : Text(
                          "Sign Up",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                ),
              ),
              SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
