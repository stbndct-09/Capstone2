import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Helper to format time in 12-hour format
String _formatTime12Hour(String time) {
  try {
    // Accepts 'HH:mm' or 'HH:mm:ss' or full ISO string
    DateTime dt;
    if (time.contains('T')) {
      dt = DateTime.parse(time);
    } else {
      dt = DateFormat('HH:mm').parse(time);
    }
    return DateFormat('hh:mm a').format(dt);
  } catch (e) {
    return time;
  }
}

class MyServicesPage extends StatefulWidget {
  const MyServicesPage({Key? key}) : super(key: key);

  @override
  State<MyServicesPage> createState() => _MyServicesPageState();
}

class _MyServicesPageState extends State<MyServicesPage> {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  List<Map<String, dynamic>> _cartServices = [];
  bool _isLoading = true;
  Set<String> _selectedServices = Set<String>();

  // Add state to track selected card
  int? _selectedCardIndex;
  Map<String, dynamic>? _selectedServiceForBooking;

  @override
  void initState() {
    super.initState();
    _loadCartServices();
  }

  Future<void> _loadCartServices() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      setState(() {
        _isLoading = true;
      });

      final snapshot = await _database
          .child('user_service_cart')
          .child(user.uid)
          .get();

      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        final cartServices = data.entries.map((entry) {
          return {'id': entry.key, ...Map<String, dynamic>.from(entry.value)};
        }).toList();

        // Sort by added date (newest first)
        cartServices.sort((a, b) {
          final dateA = DateTime.tryParse(a['addedAt'] ?? '') ?? DateTime(2000);
          final dateB = DateTime.tryParse(b['addedAt'] ?? '') ?? DateTime(2000);
          return dateB.compareTo(dateA);
        });

        setState(() {
          _cartServices = cartServices;
          _isLoading = false;
        });
      } else {
        setState(() {
          _cartServices = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading cart services: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _removeFromCart(String serviceId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      await _database
          .child('user_service_cart')
          .child(user.uid)
          .child(serviceId)
          .remove();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Service removed from cart'),
          backgroundColor: Colors.orange,
        ),
      );

      // Reload cart services
      await _loadCartServices();
    } catch (e) {
      print('Error removing service from cart: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error removing service: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _clearCart() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      await _database.child('user_service_cart').child(user.uid).remove();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cart cleared successfully'),
          backgroundColor: Colors.green,
        ),
      );

      // Reload cart services
      await _loadCartServices();
    } catch (e) {
      print('Error clearing cart: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error clearing cart: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  double _calculateTotalPrice() {
    return _cartServices.fold(0.0, (sum, service) {
      return sum + (_convertToDouble(service['servicePrice']) ?? 0.0);
    });
  }

  double? _convertToDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      return double.tryParse(value);
    }
    return null;
  }

  void _toggleServiceSelection(String serviceId) {
    setState(() {
      if (_selectedServices.contains(serviceId)) {
        _selectedServices.remove(serviceId);
      } else {
        _selectedServices.add(serviceId);
      }
    });
  }

  void _selectAllServices() {
    setState(() {
      _selectedServices = _cartServices
          .map((service) => service['id'] as String)
          .toSet();
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedServices.clear();
    });
  }

  double _calculateSelectedTotalPrice() {
    return _selectedServices.fold(0.0, (sum, serviceId) {
      final service = _cartServices.firstWhere((s) => s['id'] == serviceId);
      return sum + (_convertToDouble(service['servicePrice']) ?? 0.0);
    });
  }

  List<Map<String, dynamic>> _getSelectedServices() {
    return _cartServices
        .where((service) => _selectedServices.contains(service['id']))
        .toList();
  }

  void _bookSelectedServices() {
    if (_selectedServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select at least one service to book'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final selectedServices = _getSelectedServices();

    // Transform service data to match appointment page expectations
    final transformedServices = selectedServices.map((service) {
      return {
        'id': service['id'],
        'name': service['serviceName'] ?? 'Unknown Service',
        'price': service['servicePrice'] ?? 0.0,
        'duration': service['serviceDuration'] ?? 60,
        'durationUnit': service['serviceDurationUnit'] ?? 'minutes',
        'category': service['serviceCategory'] ?? 'Uncategorized',
        'desc': service['serviceDescription'] ?? '',
        'image': service['serviceImage'] ?? '',
        // Keep original fields for compatibility
        'serviceName': service['serviceName'],
        'servicePrice': service['servicePrice'],
        'serviceDuration': service['serviceDuration'],
        'serviceDurationUnit': service['serviceDurationUnit'],
        'serviceCategory': service['serviceCategory'],
        'serviceDescription': service['serviceDescription'],
        'serviceImage': service['serviceImage'],
      };
    }).toList();

    // Navigate to appointment booking with selected services
    Navigator.pushNamed(
      context,
      '/appointment',
      arguments: {
        'selectedServices': selectedServices,
        'totalPrice': _calculateSelectedTotalPrice(),
      },
    );
  }

  Widget _buildServiceCard(Map<String, dynamic> service, int index) {
    final price = _convertToDouble(service['servicePrice']) ?? 0.0;
    final category = service['serviceCategory'] ?? 'Uncategorized';
    final imageUrl = service['serviceImage'] ?? '';
    final isSelected = _selectedCardIndex == index;
    // Example: If you display time, use _formatTime12Hour
    final serviceTime = service['serviceTime'] ?? '';

    return GestureDetector(
      onTap: () {
        setState(() {
          if (isSelected) {
            _selectedCardIndex = null;
            _selectedServiceForBooking = null;
          } else {
            _selectedCardIndex = index;
            _selectedServiceForBooking = service;
          }
        });
      },
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                  child: Container(
                    width: double.infinity,
                    height: 110,
                    color: Colors.pink[50],
                    child: imageUrl.isNotEmpty
                        ? Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: 110,
                          )
                        : Container(
                            color: Colors.pink[50],
                            child: Icon(
                              Icons.spa,
                              size: 48,
                              color: Colors.pink[300],
                            ),
                          ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service['serviceName'] ?? 'Unknown Service',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[800],
                          fontFamily: 'Poppins',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (serviceTime.isNotEmpty) ...[
                        SizedBox(height: 2),
                        Text(
                          'Time: ${_formatTime12Hour(serviceTime)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.pink[700],
                            fontFamily: 'Poppins',
                          ),
                        ),
                      ],
                      SizedBox(height: 4),
                      Text(
                        '₱${price.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[700],
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Category badge at top left
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.pink[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  category,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.pink[700],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            // Remove from cart icon at bottom right
            Positioned(
              bottom: 10,
              right: 10,
              child: IconButton(
                icon: Icon(
                  Icons.remove_shopping_cart,
                  color: Colors.pink[700],
                  size: 24,
                ),
                onPressed: () => _removeFromCart(service['id']),
                tooltip: 'Remove from Cart',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('My Services'),
        backgroundColor: Colors.pink[700],
      ),
      body: Column(
        children: [
          // Total Price Card
          Container(
            margin: EdgeInsets.all(16),
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Services: ${_cartServices.length}',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                            fontFamily: 'Poppins',
                          ),
                        ),
                        if (_selectedServices.isNotEmpty)
                          Text(
                            'Selected: ${_selectedServices.length}',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.pink[700],
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Poppins',
                            ),
                          ),
                      ],
                    ),
                    if (_selectedServices.isNotEmpty)
                      Text(
                        '₱${_calculateSelectedTotalPrice().toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[700],
                          fontFamily: 'Poppins',
                        ),
                      )
                    else
                      Text(
                        '₱${_calculateTotalPrice().toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[600],
                          fontFamily: 'Poppins',
                        ),
                      ),
                  ],
                ),
                if (_selectedServices.isNotEmpty) ...[
                  SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _bookSelectedServices,
                      icon: Icon(Icons.book_online, size: 16),
                      label: Text('Book Selected Services'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.pink[700],
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Services Grid
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Colors.pink[700]!,
                      ),
                    ),
                  )
                : _cartServices.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.shopping_cart_outlined,
                          size: 80,
                          color: Colors.grey[400],
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Your service cart is empty',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey[600],
                            fontFamily: 'Poppins',
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Add services to your cart to see them here',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                  )
                : Padding(
                    padding: EdgeInsets.all(8),
                    child: GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 0.75,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                      ),
                      itemCount: _cartServices.length,
                      itemBuilder: (context, index) {
                        final service = _cartServices[index];
                        return _buildServiceCard(service, index);
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: (_selectedServiceForBooking != null)
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  '/appointment',
                  arguments: {
                    'selectedServices': [_selectedServiceForBooking],
                    'totalPrice':
                        _convertToDouble(
                          _selectedServiceForBooking?['servicePrice'],
                        ) ??
                        0.0,
                  },
                );
              },
              backgroundColor: Colors.pink[700],
              icon: Icon(Icons.calendar_today),
              label: Text('Book Appointment'),
            )
          : null,
    );
  }
}
