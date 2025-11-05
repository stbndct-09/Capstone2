import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async';
import 'package:url_launcher/url_launcher.dart';

class MyConsultationPage extends StatefulWidget {
  const MyConsultationPage({Key? key}) : super(key: key);

  @override
  State<MyConsultationPage> createState() => _MyConsultationPageState();
}

class _MyConsultationPageState extends State<MyConsultationPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = true;
  List<Map<String, dynamic>> _consultations = [];

  // Stream subscription for memory leak prevention
  StreamSubscription<DatabaseEvent>? _consultationsListener;

  @override
  void initState() {
    super.initState();
    _loadUserConsultations();
    _listenForGoogleMeetUpdates();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh consultations when page becomes active
    _loadUserConsultations();
  }

  Future<void> _loadUserConsultations() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      setState(() => _isLoading = true);

      final snapshot = await _database
          .child('user_consultations')
          .child(user.uid)
          .get();

      if (snapshot.exists) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        final consultations = <Map<String, dynamic>>[];

        data.forEach((key, value) {
          if (value is Map<dynamic, dynamic>) {
            consultations.add({
              'id': key,
              ...value.map((k, v) => MapEntry(k.toString(), v)),
            });
          }
        });

        // Sort by date and time (latest first)
        consultations.sort((a, b) {
          final dateA =
              DateTime.tryParse(a['createdAt'] ?? '') ?? DateTime(1970);
          final dateB =
              DateTime.tryParse(b['createdAt'] ?? '') ?? DateTime(1970);
          return dateB.compareTo(dateA);
        });

        setState(() {
          _consultations = consultations;
          _isLoading = false;
        });
      } else {
        setState(() {
          _consultations = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showError('Error loading consultations: $e');
    }
  }

  void _listenForGoogleMeetUpdates() {
    final user = _auth.currentUser;
    if (user == null) return;

    _consultationsListener = _database
        .child('user_consultations')
        .child(user.uid)
        .onValue
        .listen((event) {
          if (event.snapshot.exists) {
            final data = event.snapshot.value as Map<dynamic, dynamic>;
            final consultations = <Map<String, dynamic>>[];

            data.forEach((key, value) {
              if (value is Map<dynamic, dynamic>) {
                consultations.add({
                  'id': key,
                  ...value.map((k, v) => MapEntry(k.toString(), v)),
                });
              }
            });

            // Sort by date and time (latest first)
            consultations.sort((a, b) {
              final dateA =
                  DateTime.tryParse(a['createdAt'] ?? '') ?? DateTime(1970);
              final dateB =
                  DateTime.tryParse(b['createdAt'] ?? '') ?? DateTime(1970);
              return dateB.compareTo(dateA);
            });

            setState(() {
              _consultations = consultations;
            });
          }
        });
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

  // Check if current time is within consultation window
  bool _isWithinConsultationWindow(Map<String, dynamic> consultation) {
    try {
      final dateStr = consultation['date'] ?? '';
      final timeStr = consultation['time'] ?? '';
      final duration = consultation['duration'] ?? 60; // Default 60 minutes

      if (dateStr.isEmpty || timeStr.isEmpty) return false;

      // Parse date and time
      final consultationDate = DateTime.tryParse(dateStr);
      if (consultationDate == null) return false;

      // Parse time (assuming format like "2:00 PM" or "14:00")
      final timeParts = timeStr.split(' ');
      final timeOnly = timeParts[0];
      final period = timeParts.length > 1 ? timeParts[1] : '';

      int hour = 0;
      int minute = 0;

      if (period.isNotEmpty) {
        // 12-hour format (e.g., "2:00 PM")
        final timeComponents = timeOnly.split(':');
        hour = int.tryParse(timeComponents[0]) ?? 0;
        minute = int.tryParse(timeComponents[1]) ?? 0;

        if (period.toUpperCase() == 'PM' && hour != 12) {
          hour += 12;
        } else if (period.toUpperCase() == 'AM' && hour == 12) {
          hour = 0;
        }
      } else {
        // 24-hour format (e.g., "14:00")
        final timeComponents = timeOnly.split(':');
        hour = int.tryParse(timeComponents[0]) ?? 0;
        minute = int.tryParse(timeComponents[1]) ?? 0;
      }

      // Create consultation start time
      final consultationStart = DateTime(
        consultationDate.year,
        consultationDate.month,
        consultationDate.day,
        hour,
        minute,
      );

      // Calculate consultation end time
      final consultationEnd = consultationStart.add(
        Duration(minutes: duration),
      );

      // Get current time
      final now = DateTime.now();

      // Allow joining 10 minutes before and 5 minutes after the scheduled time
      final windowStart = consultationStart.subtract(
        const Duration(minutes: 10),
      );
      final windowEnd = consultationEnd.add(const Duration(minutes: 5));

      return now.isAfter(windowStart) && now.isBefore(windowEnd);
    } catch (e) {
      print('Error checking consultation window: $e');
      return false;
    }
  }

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

  String _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'Pending Review';
      case 'approved':
        return 'Approved';
      case 'scheduled':
        return 'Scheduled';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      default:
        return 'Unknown';
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.blue;
      case 'scheduled':
        return Colors.purple;
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Widget _buildConsultationCard(Map<String, dynamic> consultation) {
    final status = consultation['status'] ?? 'pending';
    final statusColor = _getStatusColor(status);
    final statusText = _getStatusText(status);

    final createdAt = consultation['createdAt'];
    final createdDate = createdAt != null ? DateTime.tryParse(createdAt) : null;

    final googleMeetLink =
        consultation['googleMeetLink'] ?? consultation['meetLink'];
    final hasGoogleMeet = googleMeetLink != null && googleMeetLink.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Consultation Request',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.pink[700],
                      fontFamily: 'Poppins',
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      fontFamily: 'Poppins',
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            // Consultation details
            _buildDetailRow('Name', consultation['name'] ?? 'N/A'),
            _buildDetailRow('Email', consultation['email'] ?? 'N/A'),
            _buildDetailRow('Phone', consultation['phone'] ?? 'N/A'),
            _buildDetailRow('Date', consultation['date'] ?? 'N/A'),
            _buildDetailRow('Time', consultation['time'] ?? 'N/A'),

            if (consultation['concern'] != null &&
                consultation['concern'].isNotEmpty)
              _buildDetailRow(
                'Concern',
                consultation['concern'],
                isMultiline: true,
              ),

            if (createdDate != null)
              _buildDetailRow(
                'Requested',
                DateFormat('MMM dd, yyyy').format(createdDate),
              ),

            const SizedBox(height: 15),

            // Google Meet button (if available)
            if (hasGoogleMeet) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isWithinConsultationWindow(consultation)
                      ? () => _launchGoogleMeet(googleMeetLink)
                      : null,
                  icon: Icon(
                    Icons.video_call,
                    color: _isWithinConsultationWindow(consultation)
                        ? Colors.white
                        : Colors.grey[400],
                  ),
                  label: Text(
                    _isWithinConsultationWindow(consultation)
                        ? 'Join Google Meet'
                        : 'Meeting Not Available',
                    style: TextStyle(
                      color: _isWithinConsultationWindow(consultation)
                          ? Colors.white
                          : Colors.grey[400],
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Poppins',
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isWithinConsultationWindow(consultation)
                        ? Colors.green[600]
                        : Colors.grey[300],
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (!_isWithinConsultationWindow(consultation)) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange[50],
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange[200]!),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule, color: Colors.orange[700], size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Google Meet will be available 10 minutes before your scheduled time',
                          style: TextStyle(
                            color: Colors.orange[700],
                            fontFamily: 'Poppins',
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ] else if (status.toLowerCase() == 'scheduled') ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Google Meet link will be provided soon',
                        style: TextStyle(
                          color: Colors.blue[700],
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value, {
    bool isMultiline = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: isMultiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
                fontFamily: 'Poppins',
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: Colors.grey[800], fontFamily: 'Poppins'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[700],
        title: Text(
          'My Consultations',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Poppins',
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadUserConsultations,
            tooltip: 'Refresh Consultations',
          ),
        ],
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.pink),
              ),
            )
          : _consultations.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.video_call_outlined,
                    size: 80,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'No consultations yet',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[600],
                      fontFamily: 'Poppins',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Book your first consultation to get started',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey[500],
                      fontFamily: 'Poppins',
                    ),
                  ),
                  const SizedBox(height: 30),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pushNamed(context, '/consult'),
                    icon: const Icon(Icons.add, color: Colors.white),
                    label: const Text(
                      'Book Consultation',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Poppins',
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.pink[700],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.1),
                        spreadRadius: 1,
                        blurRadius: 5,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.history,
                            color: Colors.pink[700],
                            size: 24,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'My Consultations',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.pink[700],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      ..._consultations.map(
                        (consultation) => _buildConsultationCard(consultation),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  @override
  void dispose() {
    _consultationsListener?.cancel();
    super.dispose();
  }
}
