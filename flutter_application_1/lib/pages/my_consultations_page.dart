import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class MyConsultationsPage extends StatefulWidget {
  final List<Map<String, dynamic>> consultations;
  const MyConsultationsPage({Key? key, this.consultations = const []})
    : super(key: key);

  @override
  _MyConsultationsPageState createState() => _MyConsultationsPageState();
}

class _MyConsultationsPageState extends State<MyConsultationsPage> {
  // Launch Google Meet link
  Future<void> _launchGoogleMeet(String url) async {
    try {
      final Uri uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _showError('Could not open Google Meet link');
      }
    } catch (e) {
      print('Error launching Google Meet: $e');
      _showError('Error opening Google Meet link');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _actionBtn(String text, VoidCallback onPressed) {
    Color textColor;
    if (text == "Cancel") {
      textColor = Colors.red[700]!;
    } else {
      textColor = Colors.pink[700]!;
    }

    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: textColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: textColor.withOpacity(0.4)),
        ),
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        textStyle: TextStyle(
          fontFamily: 'Poppins',
          fontWeight: FontWeight.bold,
        ),
      ),
      onPressed: onPressed,
      child: Text(text),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        title: Text(
          "My Consultations",
          style: TextStyle(color: Colors.pink[900], fontFamily: 'Poppins'),
        ),
        backgroundColor: Colors.pink[200],
        iconTheme: IconThemeData(color: Colors.black87),
        elevation: 0,
      ),
      body: widget.consultations.isEmpty
          ? Center(
              child: Text(
                "No consultations booked yet.",
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: widget.consultations.length,
              itemBuilder: (context, i) {
                final consultation = widget.consultations[i];
                return Card(
                  margin: EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  elevation: 3,
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                consultation['name'] ?? 'Unknown',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.pink[900],
                                ),
                              ),
                            ),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.pink[100],
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                consultation['status'] ?? 'Unknown',
                                style: TextStyle(
                                  color: Colors.pink[700],
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text(
                          consultation['email'] ?? 'No email',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          consultation['phone'] ?? 'No phone',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                        if (consultation['concern'] != null &&
                            consultation['concern'].isNotEmpty) ...[
                          SizedBox(height: 8),
                          Text(
                            'Concern: ${consultation['concern']}',
                            style: TextStyle(
                              color: Colors.grey[700],
                              fontSize: 14,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                        SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${consultation['date'] ?? 'No date'} at ${consultation['time'] ?? 'No time'}',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 12,
                              ),
                            ),
                            if (consultation['googleMeetLink'] != null &&
                                consultation['googleMeetLink'].isNotEmpty)
                              _actionBtn(
                                "Join Meeting",
                                () => _launchGoogleMeet(
                                  consultation['googleMeetLink'],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
