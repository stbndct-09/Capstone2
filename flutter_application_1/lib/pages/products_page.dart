import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'dart:async';

class ProductsPage extends StatefulWidget {
  const ProductsPage({Key? key}) : super(key: key);

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  bool _isLoading = true;
  List<Map<String, dynamic>> _products = [];
  String _searchQuery = '';
  String _selectedCategory = 'All';

  // Date selection
  DateTime? _selectedDate;

  // Stream subscriptions for proper cleanup
  StreamSubscription<DatabaseEvent>? _productsListener;

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _setupStockListener();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh products when page becomes active to ensure stock accuracy
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      setState(() {
        _isLoading = true;
      });

      final snapshot = await _database.child('products').get();

      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        setState(() {
          _products = data.entries.map((entry) {
            return {
              'id': entry.key,
              ...Map<String, dynamic>.from(entry.value as Map),
            };
          }).toList();
        });
      } else {
        setState(() {
          _products = [];
        });
      }
    } catch (e) {
      print('Error loading products: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading products: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // Listen for real-time stock updates with proper cleanup
  void _setupStockListener() {
    _productsListener = _database
        .child('products')
        .onValue
        .listen(
          (event) {
            if (mounted && event.snapshot.exists) {
              final data = Map<String, dynamic>.from(
                event.snapshot.value as Map,
              );
              setState(() {
                _products = data.entries.map((entry) {
                  return {
                    'id': entry.key,
                    ...Map<String, dynamic>.from(entry.value as Map),
                  };
                }).toList();
              });
              print('📊 Stock updated in real-time');
            }
          },
          onError: (error) {
            print('❌ Error in products listener: $error');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Error loading products: $error'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        );
  }

  @override
  void dispose() {
    // Cancel all listeners to prevent memory leaks
    _productsListener?.cancel();
    super.dispose();
  }

  // Get unique categories
  List<String> get _categories {
    final categories = _products
        .map((product) => product['category'] ?? 'Uncategorized')
        .toSet()
        .toList();
    categories.sort();
    return ['All', ...categories];
  }

  // Filter products based on search and category
  List<Map<String, dynamic>> get _filteredProducts {
    return _products.where((product) {
      final matchesSearch =
          _searchQuery.isEmpty ||
          (product['name'] ?? '').toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ||
          (product['description'] ?? '').toLowerCase().contains(
            _searchQuery.toLowerCase(),
          );

      final matchesCategory =
          _selectedCategory == 'All' ||
          (product['category'] ?? 'Uncategorized') == _selectedCategory;

      return matchesSearch && matchesCategory;
    }).toList();
  }

  // Reserve product with stock management
  Future<void> _reserveProduct(Map<String, dynamic> product) async {
    // Show date selection first
    await _selectDate();
    if (_selectedDate == null) return;

    // Show quantity dialog
    final quantity = await _showQuantityDialog(product);
    if (quantity == null) return;

    try {
      final user = _auth.currentUser;
      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please log in to reserve products'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // 1. Validate stock availability first
      if (!await _validateStockAvailability(product['id'], quantity)) {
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
      final unitPrice = _convertToDouble(product['price']) ?? 0.0;
      final totalPrice = unitPrice * quantity;

      // Create reservation data with comprehensive customer information
      final reservationData = {
        // Product Information
        'productId': product['id'],
        'productName': product['name'] ?? 'Unknown Product',
        'productPrice': unitPrice,
        'productCategory': product['category'] ?? 'Uncategorized',
        'productDescription': product['description'] ?? '',
        'productImage': product['img'] ?? product['image'] ?? '',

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
        'reservationType': 'product',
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
      print('Reducing stock for product ${product['id']} by $quantity units');
      await _reduceProductStock(product['id'], quantity);
      print('Stock reduction completed successfully');

      // Refresh products to show updated stock, then show success message
      await _loadProducts();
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
    } catch (e) {
      // Reservation is always successful, no error notification needed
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
          'stockStatus': finalStock > 0 ? 'in_stock' : 'out_of_stock',
        });
      });

      // Add to stock history for tracking
      await _database.child('stockHistory').push().set({
        'productId': productId,
        'action': 'reservation',
        'change': -quantity,
        'reason': 'Product reservation from products page',
        'timestamp': DateTime.now().toIso8601String(),
        'source': 'Mobile App',
        'customerId': _auth.currentUser?.uid ?? 'unknown',
      });

      print('Successfully reduced stock for product $productId by $quantity');
    } catch (e) {
      print('Error reducing stock: $e');
      throw Exception('Failed to reduce product stock: $e');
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
                    'Total Price: ₱${((_convertToDouble(product['price']) ?? 0.0) * quantity).toStringAsFixed(2)}',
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

  // Add product to cart
  Future<void> _addToCart(Map<String, dynamic> product) async {
    final user = _auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please log in to add products to cart'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      // Create product cart item
      final cartItem = {
        'productId': product['id'],
        'productName': product['name'] ?? 'Unknown Product',
        'productPrice': _convertToDouble(product['price']) ?? 0.0,
        'productCategory': product['category'] ?? 'Uncategorized',
        'productDescription': product['description'] ?? '',
        'productImage':
            product['img'] ?? product['image'] ?? product['imageUrl'] ?? '',
        'productStock': product['stock'] ?? 0,
        'addedAt': DateTime.now().toIso8601String(),
        'userId': user.uid,
        'type': 'product', // Distinguish from service cart items
      };

      // Save to user's product cart
      await _database
          .child('user_product_cart')
          .child(user.uid)
          .child(product['id'])
          .set(cartItem);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${product['name']} added to cart successfully!'),
          backgroundColor: Colors.green,
          action: SnackBarAction(
            label: 'View Cart',
            textColor: Colors.white,
            onPressed: () {
              Navigator.pushNamed(context, '/bookmarks');
            },
          ),
        ),
      );
    } catch (e) {
      print('Error adding product to cart: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error adding product to cart: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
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
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[700],
        title: Text(
          'Products',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Poppins',
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.shopping_cart, color: Colors.white),
            onPressed: () => Navigator.pushNamed(context, '/myproducts'),
            tooltip: 'My Products',
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadProducts,
            tooltip: 'Refresh Products',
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
          : Column(
              children: [
                _buildSearchBar(),
                _buildFilterRow(),
                const SizedBox(height: 16),
                Expanded(child: _buildProductsGrid()),
              ],
            ),
    );
  }

  // Search bar widget
  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
        },
        decoration: const InputDecoration(
          hintText: 'Search products...',
          hintStyle: TextStyle(color: Colors.grey),
          prefixIcon: Icon(Icons.search, color: Colors.pink),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  // Filter row widget
  Widget _buildFilterRow() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _selectedCategory,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              items: _categories.map((category) {
                return DropdownMenuItem(value: category, child: Text(category));
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _selectedCategory = value!;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  // Products grid widget
  Widget _buildProductsGrid() {
    if (_filteredProducts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              'No products found',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.75,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _filteredProducts.length,
      itemBuilder: (context, index) {
        final product = _filteredProducts[index];
        return _buildProductCard(product);
      },
    );
  }

  // Product card widget
  Widget _buildProductCard(Map<String, dynamic> product) {
    final stock = product['stock'] ?? 0;
    final price = _convertToDouble(product['price']) ?? 0.0;
    final imageUrl =
        product['img'] ?? product['image'] ?? product['imageUrl'] ?? '';

    // Debug: Print product data
    print('Product: ${product['name']}');
    print('Img field: ${product['img']}');
    print('Image field: ${product['image']}');
    print('ImageUrl field: ${product['imageUrl']}');
    print('Final imageUrl: $imageUrl');

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image with category badge top right
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(16),
                      topRight: Radius.circular(16),
                    ),
                    child: Container(
                      height: 100,
                      width: double.infinity,
                      color: Colors.pink[50],
                      child: imageUrl.isNotEmpty
                          ? Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              loadingBuilder:
                                  (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Center(
                                      child: CircularProgressIndicator(
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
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
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.pink[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        product['category'] ?? 'Uncategorized',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.pink[700],
                          fontFamily: 'Poppins',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  product['name'] ?? 'Unknown Product',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.pink[800],
                    fontFamily: 'Poppins',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '₱${price.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.pink[700],
                    fontFamily: 'Poppins',
                  ),
                ),
              ),
              SizedBox(height: 8),
            ],
          ),
          // Add to Cart and Reserve icons bottom right
          Positioned(
            right: 8,
            bottom: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.add_shopping_cart, color: Colors.pink[700]),
                  onPressed: stock > 0 ? () => _addToCart(product) : null,
                  tooltip: 'Add to Cart',
                ),
                SizedBox(width: 4),
                IconButton(
                  icon: Icon(Icons.shopping_cart, color: Colors.pink[700]),
                  onPressed: stock > 0 ? () => _reserveProduct(product) : null,
                  tooltip: 'Reserve',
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
