import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

Drawer buildAppDrawer(BuildContext context, VoidCallback toggleTheme) {
  return Drawer(
    child: Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              DrawerHeader(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.pink[200]!, Colors.pink[100]!],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Center(child: Image.asset('assets/bvella_logo.png')),
              ),
              _drawerItem(
                context,
                icon: Icons.person,
                title: "My Profile",
                onTap: () => Navigator.pushNamed(context, '/profile'),
              ),
              _drawerItem(
                context,
                icon: Icons.calendar_today,
                title: "My Sessions",
                onTap: () => Navigator.pushNamed(context, '/my-appointments'),
              ),
              _drawerItem(
                context,
                icon: Icons.spa, // Skincare-related icon
                title: "My Products",
                onTap: () => Navigator.pushNamed(context, '/myproducts'),
              ),
              _drawerItem(
                context,
                icon: Icons.shopping_cart, // Cart icon for Bookmarks
                title: "My Cart",
                onTap: () => Navigator.pushNamed(context, '/bookmarks'),
              ),
              _drawerItem(
                context,
                icon: Icons.medical_services,
                title: "My Services",
                onTap: () {
                  Navigator.pushNamed(context, '/myservices');
                },
              ),
              _drawerItem(
                context,
                icon: Icons.info,
                title: "About Bvella Skin",
                onTap: () => Navigator.pushNamed(context, '/about'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: Icon(Icons.logout, color: Colors.white),
              label: Text(
                'Log Out',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              onPressed: () async {
                try {
                  // Close the drawer first
                  Navigator.of(context).pop();

                  // Sign out from Firebase
                  await FirebaseAuth.instance.signOut();

                  // Navigate to login page and clear the navigation stack
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    '/login',
                    (route) => false,
                  );
                } catch (e) {
                  // Show error message if logout fails
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error signing out: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.pink[600],
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                padding: EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _drawerItem(
  BuildContext context, {
  required IconData icon,
  required String title,
  required VoidCallback onTap,
}) {
  return InkWell(
    onTap: onTap,
    child: Container(
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: EdgeInsets.symmetric(vertical: 14, horizontal: 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.pink[100]!, Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.pink.withOpacity(0.15),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.pink[700]),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: Colors.pink[900],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class MyServicesPage extends StatelessWidget {
  final List appointments;
  const MyServicesPage({Key? key, this.appointments = const []})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('My Services'),
        backgroundColor: Colors.pink[600],
      ),
      body: ListView.builder(
        itemCount: appointments.length,
        itemBuilder: (context, index) {
          final appointment = appointments[index];
          return Card(
            margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              contentPadding: EdgeInsets.all(16),
              title: Text(
                appointment['title'],
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Colors.pink[900],
                ),
              ),
              subtitle: Text(
                appointment['date'],
                style: TextStyle(fontSize: 16, color: Colors.pink[700]),
              ),
              trailing: IconButton(
                icon: Icon(Icons.arrow_forward_ios, color: Colors.pink[600]),
                onPressed: () {
                  // Navigate to appointment details
                  Navigator.pushNamed(
                    context,
                    '/appointmentDetails',
                    arguments: appointment,
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
