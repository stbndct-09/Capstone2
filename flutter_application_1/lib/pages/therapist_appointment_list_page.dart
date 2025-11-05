import 'package:flutter/material.dart';
import '../services/auth_guard.dart';

class TherapistAppointmentListPage extends StatelessWidget {
  final List<Map<String, dynamic>> appointments;
  final String title;
  final String filterType;

  const TherapistAppointmentListPage({
    super.key,
    required this.appointments,
    required this.title,
    required this.filterType,
  });

  @override
  Widget build(BuildContext context) {
    return AuthGuard(
      pageName: title,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text(
            'Therapist Appointment List Page\n(To be implemented)',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18),
          ),
        ),
      ),
    );
  }
}
