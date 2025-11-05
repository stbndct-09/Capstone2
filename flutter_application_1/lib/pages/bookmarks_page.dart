import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import 'package:intl/intl.dart';
import 'dart:convert';

class BookmarksPage extends StatefulWidget {
  const BookmarksPage({Key? key}) : super(key: key);

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  Future<void> _deleteCartItem(String cartId) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await _database
          .child('user_product_cart')
          .child(user.uid)
          .child(cartId)
          .remove();
      setState(() {
        _cartItems.removeWhere((item) => item['cartId'] == cartId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Product removed from cart.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to remove product: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = true;
  List<Map<String, dynamic>> _cartItems = [];
  String _searchQuery = '';

  // Date selection
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _loadCartItems();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh cart when page becomes active to ensure stock accuracy
    _loadCartItems();
  }

  Future<void> _loadCartItems() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      setState(() {
        _isLoading = true;
      });

      // Load only product cart items
      final productCartSnapshot = await _database
          .child('user_product_cart')
          .child(user.uid)
          .get();

      List<Map<String, dynamic>> cartItems = [];

      // Process product cart items only
      if (productCartSnapshot.exists) {
        final productData = Map<String, dynamic>.from(
          productCartSnapshot.value as Map,
        );
        // Fetch latest stock for each product
        for (final entry in productData.entries) {
          final key = entry.key;
          final value = Map<String, dynamic>.from(entry.value as Map);
          String? productId = value['productId'] ?? value['id'];
          int latestStock = value['productStock'] ?? 0;
          if (productId != null) {
            try {
              final productSnap = await _database
                  .child('products')
                  .child(productId)
                  .get();
              if (productSnap.exists) {
                final prodData = Map<String, dynamic>.from(
                  productSnap.value as Map,
                );
                latestStock = prodData['stock'] ?? latestStock;
              }
            } catch (e) {
              // Ignore, fallback to cart value
            }
          }
          cartItems.add({
            'cartId': key,
            'type': 'product',
            ...value,
            'productStock': latestStock,
          });
        }
      }

      setState(() {
        _cartItems = cartItems;
      });
    } catch (e) {
      print('Error loading cart items: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading cart items: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // Filter cart items based on search (products only)
  List<Map<String, dynamic>> get _filteredCartItems {
    return _cartItems.where((item) {
      final name = item['productName'] ?? '';
      final description = item['productDescription'] ?? '';

      return _searchQuery.isEmpty ||
          name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          description.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }
  // Add delete button to each cart item in your cart list widget
  // Example for ListView.builder:
  // ListView.builder(
  //   itemCount: _filteredCartItems.length,
  //   itemBuilder: (context, index) {
  //     final item = _filteredCartItems[index];
  //     return ListTile(
  //       title: Text(item['productName'] ?? ''),
  //       subtitle: Text(item['productDescription'] ?? ''),
  //       trailing: IconButton(
  //         icon: Icon(Icons.delete, color: Colors.red),
  //         onPressed: () => _deleteCartItem(item['cartId']),
  //       ),
  //     );
  //   },
  // )

  // Reserve product from cart with same method as products_page.dart
  Future<void> _reserveProduct(Map<String, dynamic> product) async {
    // Show date selection first
    await _selectDate();
    if (_selectedDate == null) return;

    // Show quantity dialog
    final quantity = await _showQuantityDialog(product);
    if (quantity == null) return;

    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // 1. Validate stock availability first
      if (!await _validateStockAvailability(product['productId'], quantity)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Insufficient stock available. Please reduce quantity or try another product.',
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      // Get customer data - try multiple sources
      Map<String, dynamic> customerData = {};

      // Try customer_authentication first
      var customerSnapshot = await _database
          .child('customer_authentication')
          .child(user.uid)
          .get();

      if (customerSnapshot.exists) {
        customerData = Map<String, dynamic>.from(customerSnapshot.value as Map);
        print(
          'Customer data loaded from customer_authentication: ${customerData['name']}',
        );
      } else {
        // Fallback to customer_accounts
        customerSnapshot = await _database
            .child('customer_accounts')
            .child(user.uid)
            .get();

        if (customerSnapshot.exists) {
          customerData = Map<String, dynamic>.from(
            customerSnapshot.value as Map,
          );
          print(
            'Customer data loaded from customer_accounts: ${customerData['name']}',
          );
        } else {
          print('No customer data found, using Firebase Auth info');
          customerData = {
            'name': user.displayName ?? 'User',
            'email': user.email ?? '',
            'contactNumber': '',
            'address': '',
          };
        }
      }

      // Calculate total price (quantity × unit price)
      final unitPrice = _convertToDouble(product['productPrice']) ?? 0.0;
      final totalPrice = unitPrice * quantity;

      // Create reservation data with comprehensive customer information
      final reservationData = {
        // Product Information
        'productId': product['productId'],
        'productName': product['productName'],
        'productPrice': unitPrice,
        'productCategory': product['productCategory'] ?? 'Uncategorized',
        'productDescription': product['productDescription'] ?? '',
        'productImage': product['productImage'] ?? '',

        // Customer Information (from database)
        'customer': customerData['name'] ?? 'Unknown',
        'customerName': customerData['name'] ?? 'Unknown',
        'customerEmail': customerData['email'] ?? '',
        'customerId': user.uid,
        'customerPhone': customerData['contactNumber'] ?? '',
        'customerAddress': customerData['address'] ?? '',

        // Reservation Details
        'quantity': quantity,
        'totalPrice': totalPrice,
        'status': 'reserved',
        'reservedAt': DateTime.now().toIso8601String(),
        'reservationDate': DateFormat('yyyy-MM-dd').format(_selectedDate!),
        'notes': '',

        // Additional Information
        'customerAccountCreated': customerData['createdAt'] ?? '',
        'lastLogin': DateTime.now().toIso8601String(),
        'reservationType': 'cart',
        'source': 'Mobile App',
        'createdAt': DateTime.now().toIso8601String(),
        'createdBy': 'Customer App',
      };

      // 2. Save to user's reserved products only (unified approach)
      final reservationRef = _database
          .child('user_reservations')
          .child(user.uid)
          .push();

      await reservationRef.set(reservationData);

      // 3. Reduce product stock in real-time
      print(
        'Reducing stock for product ${product['productId']} by $quantity units',
      );
      await _reduceProductStock(product['productId'], quantity);
      print('Stock reduction completed successfully');

      // Show success message with payment note
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Product reserved successfully!'),
              SizedBox(height: 4),
              Text(
                '💰 Please prepare ₱${totalPrice.toStringAsFixed(2)} for payment',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 4),
        ),
      );

      // Refresh cart to show updated stock
      _loadCartItems();
    } catch (e) {
      print('Error reserving product: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error reserving product: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Stock validation function
  Future<bool> _validateStockAvailability(
    String productId,
    int requestedQuantity,
  ) async {
    try {
      final productSnapshot = await _database
          .child('products')
          .child(productId)
          .get();

      if (productSnapshot.exists) {
        final productData = Map<String, dynamic>.from(
          productSnapshot.value as Map,
        );
        final currentStock = productData['stock'] ?? 0;
        return currentStock >= requestedQuantity;
      }
      return false;
    } catch (e) {
      print('Error validating stock: $e');
      return false;
    }
  }

  // Reduce product stock when reservation is created
  Future<void> _reduceProductStock(String productId, int quantity) async {
    try {
      print(
        'Starting stock reduction for product $productId, quantity: $quantity',
      );
      final productRef = _database.child('products').child(productId);

      await productRef.runTransaction((currentData) {
        if (currentData == null) {
          print('Transaction aborted: currentData is null');
          return Transaction.abort();
        }
        Map<String, dynamic> dataMap;
        try {
          if (currentData is Map) {
            dataMap = Map<String, dynamic>.from(currentData);
          } else {
            // Try to convert JS object to Dart map using JSON
            try {
              final jsonString = const JsonEncoder().convert(currentData);
              dataMap = Map<String, dynamic>.from(
                const JsonDecoder().convert(jsonString),
              );
              print('Converted JS object to Dart map using JSON.');
            } catch (e2) {
              print(
                'Transaction aborted: failed to convert JS object to Map<String, dynamic>: $e2',
              );
              return Transaction.abort();
            }
          }
        } catch (e) {
          print(
            'Transaction aborted: failed to convert currentData to Map<String, dynamic>: $e',
          );
          return Transaction.abort();
        }
        final currentStock = (dataMap['stock'] is int)
            ? dataMap['stock'] as int
            : int.tryParse(dataMap['stock']?.toString() ?? '0') ?? 0;
        final newStock = currentStock - quantity;
        final finalStock = newStock < 0 ? 0 : newStock;

        print(
          'Stock transaction for product $productId: $currentStock - $quantity = $finalStock',
        );

        return Transaction.success({
          ...dataMap,
          'stock': finalStock,
          'lastUpdated': DateTime.now().toIso8601String(),
        });
      });

      // Add to stock history for tracking
      await _database.child('stockHistory').push().set({
        'productId': productId,
        'action': 'reservation',
        'change': -quantity,
        'reason': 'Product reservation from bookmarks',
        'timestamp': DateTime.now().toIso8601String(),
        'source': 'Mobile App',
      });

      print('Successfully reduced stock for product $productId by $quantity');
    } catch (e) {
      print('Error reducing stock: $e');
      throw Exception('Failed to reduce product stock: $e');
    }
  }

  // Remove product from cart
  Future<void> _removeFromCart(String cartId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      // Remove from product cart
      await _database
          .child('user_product_cart')
          .child(user.uid)
          .child(cartId)
          .remove();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Item removed from cart'),
          backgroundColor: Colors.orange,
        ),
      );

      _loadCartItems();
    } catch (e) {
      print('Error removing item from cart: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error removing item from cart: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Date selection
  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(Duration(days: 30)),
    );

    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  // Show quantity dialog
  Future<int?> _showQuantityDialog(Map<String, dynamic> product) async {
    int quantity = 1;
    final maxStock = product['stock'] ?? 0;

    return showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Select Quantity'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Available Stock: $maxStock'),
                  SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        onPressed: quantity > 1
                            ? () => setState(() => quantity--)
                            : null,
                        icon: Icon(Icons.remove),
                      ),
                      Text(
                        '$quantity',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        onPressed: quantity < maxStock
                            ? () => setState(() => quantity++)
                            : null,
                        icon: Icon(Icons.add),
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Total Price: ₱${((_convertToDouble(product['productPrice']) ?? 0.0) * quantity).toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, quantity),
                  child: Text('Reserve'),
                ),
              ],
            );
          },
        );
      },
    );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Cart'),
        backgroundColor: Colors.pink[100],
        foregroundColor: Colors.pink[800],
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () {
              _loadCartItems();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search section
            Container(
              padding: EdgeInsets.all(16),
              color: Colors.grey[50],
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search cart items...',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                  });
                },
              ),
            ),
            // Cart content
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: 0,
                          maxHeight: MediaQuery.of(context).size.height * 0.7,
                        ),
                        child: _buildCartList(),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartList() {
    if (_filteredCartItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'No cart items found',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.75,
      ),
      itemCount: _filteredCartItems.length,
      itemBuilder: (context, index) {
        final item = _filteredCartItems[index];
        return _buildProductCard(item);
      },
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final price = _convertToDouble(product['productPrice']) ?? 0.0;
    final category = product['productCategory'] ?? 'Uncategorized';
    final imageUrl = product['productImage'] ?? '';

    return Card(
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
                            Icons.shopping_bag,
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
                      product['productName'] ?? 'Unknown Product',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.pink[800],
                        fontFamily: 'Poppins',
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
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
          // Trash can icon at bottom right
          Positioned(
            bottom: 10,
            right: 10,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.shopping_cart,
                    color: Colors.pink[700],
                    size: 24,
                  ),
                  onPressed: () {
                    // Add to cart or reserve logic here
                  },
                  tooltip: 'Reserve',
                ),
                SizedBox(width: 8),
                IconButton(
                  icon: Icon(Icons.delete, color: Colors.red, size: 24),
                  onPressed: () {
                    _deleteCartItem(product['cartId']);
                  },
                  tooltip: 'Delete',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Simple image container using services page approach
  Widget _buildEnhancedImageContainer(String imageUrl) {
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      child: Container(
        width: double.infinity,
        color: Colors.pink[50],
        child: imageUrl.isNotEmpty
            ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Colors.pink[700]!,
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: Colors.pink[50],
                    child: Icon(
                      Icons.shopping_bag,
                      size: 48,
                      color: Colors.pink[300],
                    ),
                  );
                },
              )
            : Container(
                color: Colors.pink[50],
                child: Icon(
                  Icons.shopping_bag,
                  size: 48,
                  color: Colors.pink[300],
                ),
              ),
      ),
    );
  }
}
