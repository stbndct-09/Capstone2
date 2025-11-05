import 'package:flutter/material.dart';
import '../services/email_service.dart';

Future<void> showForgotPasswordDialog(
  BuildContext context, {
  String? initialEmail,
}) async {
  final TextEditingController emailController = TextEditingController(
    text: initialEmail ?? '',
  );

  return showDialog(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Colors.pink[50],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: EdgeInsets.fromLTRB(24, 12, 24, 8),
      actionsPadding: EdgeInsets.fromLTRB(16, 0, 16, 12),
      title: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Colors.pink[100],
            child: Icon(Icons.lock_reset, color: Colors.pink[700], size: 20),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Reset Password',
              style: TextStyle(
                color: Colors.pink[800],
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Enter your account email and we\'ll send a reset link.',
            style: TextStyle(color: Colors.pink[900], fontSize: 13),
          ),
          SizedBox(height: 12),
          TextField(
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              hintText: 'you@example.com',
              prefixIcon: Icon(Icons.email_outlined, color: Colors.pink[400]),
              filled: true,
              fillColor: Colors.white,
              contentPadding: EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.pink.shade100),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.pink.shade300, width: 2),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Colors.grey[700]),
          child: Text('Cancel'),
        ),
        ElevatedButton.icon(
          icon: Icon(Icons.send, size: 18, color: Colors.white),
          label: Text('Send Link', style: TextStyle(color: Colors.white)),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.pink[600],
            shape: StadiumBorder(),
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            elevation: 0,
          ),
          onPressed: () async {
            final email = emailController.text.trim();
            final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
            if (!emailRegex.hasMatch(email)) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Please enter a valid email address'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }

            // Show loading indicator
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (context) => Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.pink),
                ),
              ),
            );

            try {
              // Send password reset email
              final result = await EmailService.sendPasswordResetEmail(email);

              Navigator.pop(context); // Close loading dialog
              Navigator.pop(context); // Close forgot password dialog

              if (result['success']) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(result['message']),
                    backgroundColor: Colors.green,
                    duration: Duration(seconds: 5),
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(result['message']),
                    backgroundColor: Colors.red,
                    duration: Duration(seconds: 5),
                  ),
                );
              }
            } catch (e) {
              Navigator.pop(context); // Close loading dialog
              Navigator.pop(context); // Close forgot password dialog

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Error: ${e.toString()}'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        ),
      ],
    ),
  );
}

class ForgotPasswordPage extends StatelessWidget {
  const ForgotPasswordPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[100],
        title: Text(
          "Forgot Password",
          style: TextStyle(color: Colors.pink[900], fontFamily: 'Poppins'),
        ),
      ),
      body: Center(
        child: ElevatedButton(
          onPressed: () => showForgotPasswordDialog(context),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.pink[600],
            shape: StadiumBorder(),
            padding: EdgeInsets.symmetric(horizontal: 32, vertical: 14),
          ),
          child: Text(
            "Reset Password",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
