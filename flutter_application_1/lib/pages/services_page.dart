import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ServicesPage extends StatefulWidget {
  const ServicesPage({Key? key}) : super(key: key);

  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _filteredServices = [];
  List<String> _categories = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _sortBy = 'name';
  String? _highlightService;
  bool _fromHome = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Handle navigation arguments
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map<String, dynamic>) {
      _highlightService = args['highlightService'];
      _fromHome = args['fromHome'] ?? false;

      if (_highlightService != null) {
        // Set search query to highlight the service
        setState(() {
          _searchQuery = _highlightService!;
        });

        // Scroll to highlighted service after a short delay
        if (_fromHome) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _scrollToHighlightedService();
          });
        }
      }
    }
  }

  void _scrollToHighlightedService() {
    if (_highlightService != null && _filteredServices.isNotEmpty) {
      final index = _filteredServices.indexWhere(
        (service) =>
            service['name']?.toString().toLowerCase() ==
            _highlightService!.toLowerCase(),
      );

      if (index != -1) {
        // Calculate scroll position (approximate)
        final itemHeight = 200.0; // Approximate height of each service card
        final scrollPosition = index * itemHeight;

        _scrollController.animateTo(
          scrollPosition,
          duration: Duration(milliseconds: 800),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadServices() async {
    try {
      print('Loading services from Firebase...');
      final snapshot = await _database.child('services').get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        print('Raw services data: $data');

        final services = data.entries
            .where((entry) => !(entry.value['archived'] ?? false))
            .map(
              (entry) => {
                'id': entry.key,
                ...Map<String, dynamic>.from(entry.value),
              },
            )
            .toList();

        print('Filtered services: ${services.length}');
        for (var service in services) {
          print(
            'Service: ${service['name']} - Category: ${service['category']} - Image: ${service['image']}',
          );
        }

        setState(() {
          _services = services;
          _filteredServices = services;
          _categories = [
            'All',
            ...services
                .map((s) => s['category'] ?? 'Uncategorized')
                .toSet()
                .toList(),
          ];
          _isLoading = false;
        });
        _applyFilters();
      } else {
        print('No services found in database');
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      // Log error for debugging but don't show to user
      debugPrint('Error loading services: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _services = [];
        });
      }
    }
  }

  void _applyFilters() {
    List<Map<String, dynamic>> filtered = List.from(_services);

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((service) {
        final name = (service['name'] ?? '').toString().toLowerCase();
        final desc = (service['desc'] ?? '').toString().toLowerCase();
        final category = (service['category'] ?? '').toString().toLowerCase();
        final query = _searchQuery.toLowerCase();
        return name.contains(query) ||
            desc.contains(query) ||
            category.contains(query);
      }).toList();
    }

    // Apply category filter
    if (_selectedCategory != 'All') {
      filtered = filtered.where((service) {
        return (service['category'] ?? 'Uncategorized') == _selectedCategory;
      }).toList();
    }

    // Apply sorting
    filtered.sort((a, b) {
      switch (_sortBy) {
        case 'name':
          return (a['name'] ?? '').toString().compareTo(
            (b['name'] ?? '').toString(),
          );
        case 'price':
          return (a['price'] ?? 0).compareTo(b['price'] ?? 0);
        case 'duration':
          return (a['duration'] ?? 0).compareTo(b['duration'] ?? 0);
        default:
          return 0;
      }
    });

    setState(() {
      _filteredServices = filtered;
    });
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: Colors.pink.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
          _applyFilters();
        },
        decoration: const InputDecoration(
          hintText: 'Search services...',
          hintStyle: TextStyle(color: Colors.grey),
          prefixIcon: Icon(Icons.search, color: Colors.pink),
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildFilterRow() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // Scrollable pill-shaped category filters
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((category) {
                  final isSelected = _selectedCategory == category;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Container(
                        constraints: BoxConstraints(maxWidth: 100),
                        child: Text(
                          category,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                            color: isSelected ? Colors.white : Colors.pink[700],
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            fontFamily: 'Poppins',
                          ),
                        ),
                      ),
                      selected: isSelected,
                      onSelected: (selected) {
                        setState(() {
                          _selectedCategory = category;
                        });
                        _applyFilters();
                      },
                      backgroundColor: Colors.pink[50],
                      selectedColor: Colors.pink[700],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected
                              ? Colors.pink[700]!
                              : Colors.pink[100]!,
                        ),
                      ),
                      labelPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          // Sort dropdown as compact outlined button
          SizedBox(width: 8),
          Container(
            constraints: BoxConstraints(maxWidth: 120),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _sortBy,
                icon: Icon(Icons.arrow_drop_down, color: Colors.pink[700]),
                style: TextStyle(
                  color: Colors.pink[700],
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Poppins',
                  fontSize: 13,
                ),
                dropdownColor: Colors.pink[50],
                items: const [
                  DropdownMenuItem(
                    value: 'name',
                    child: Text('Name', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: 'price',
                    child: Text('Price', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: 'duration',
                    child: Text('Duration', overflow: TextOverflow.ellipsis),
                  ),
                ],
                onChanged: (value) {
                  setState(() {
                    _sortBy = value!;
                  });
                  _applyFilters();
                },
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.pink[100]!),
              borderRadius: BorderRadius.circular(12),
              color: Colors.white,
            ),
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          ),
        ],
      ),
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

  Future<void> _addToCart(Map<String, dynamic> service) async {
    final user = _auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please log in to add services to cart'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      // Create service cart item
      final cartItem = {
        'serviceId': service['id'],
        'serviceName': service['name'] ?? 'Unknown Service',
        'servicePrice': _convertToDouble(service['price']) ?? 0.0,
        'serviceCategory': service['category'] ?? 'Uncategorized',
        'serviceDescription': service['desc'] ?? service['description'] ?? '',
        'serviceImage':
            service['img'] ?? service['image'] ?? service['imageUrl'] ?? '',
        'serviceDuration': service['duration'] ?? 0,
        'serviceDurationUnit': service['durationUnit'] ?? 'minutes',
        'addedAt': DateTime.now().toIso8601String(),
        'userId': user.uid,
      };

      // Save to user's service cart
      await _database
          .child('user_service_cart')
          .child(user.uid)
          .child(service['id'])
          .set(cartItem);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${service['name']} added to cart successfully!'),
          backgroundColor: Colors.green,
          action: SnackBarAction(
            label: 'View Cart',
            textColor: Colors.white,
            onPressed: () {
              Navigator.pushNamed(context, '/myservices');
            },
          ),
        ),
      );
    } catch (e) {
      print('Error adding service to cart: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error adding service to cart: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildServiceCard(Map<String, dynamic> service) {
    final price = _convertToDouble(service['price']) ?? 0.0;
    final duration = service['duration'] ?? 0;
    final durationUnit = service['durationUnit'] ?? 'minutes';
    final category = service['category'] ?? 'Uncategorized';
    final description =
        service['desc'] ?? service['description'] ?? 'No description available';

    // Try different possible image field names
    final imageUrl =
        service['img'] ?? service['image'] ?? service['imageUrl'] ?? '';

    // Check if this service should be highlighted
    final isHighlighted =
        _highlightService != null &&
        service['name']?.toString().toLowerCase() ==
            _highlightService!.toLowerCase();

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image with badge overlapping top left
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
                                    Icons.spa,
                                    size: 48,
                                    color: Colors.pink[300],
                                  ),
                                );
                              },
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
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.pink[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        category,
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
                  service['name'] ?? 'Unknown Service',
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
          Positioned(
            right: 8,
            bottom: 8,
            child: IconButton(
              icon: Icon(Icons.add_shopping_cart, color: Colors.pink[700]),
              onPressed: () => _addToCart(service),
              tooltip: 'Add to Cart',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServicesGrid() {
    if (_filteredServices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isNotEmpty || _selectedCategory != 'All'
                  ? 'No services found matching your criteria'
                  : 'No services available',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
                fontFamily: 'Poppins',
              ),
            ),
            if (_searchQuery.isNotEmpty || _selectedCategory != 'All') ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  setState(() {
                    _searchQuery = '';
                    _selectedCategory = 'All';
                  });
                  _applyFilters();
                },
                child: const Text('Clear filters'),
              ),
            ],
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
      itemCount: _filteredServices.length,
      itemBuilder: (context, index) {
        return _buildServiceCard(_filteredServices[index]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        backgroundColor: Colors.pink[700],
        title: Text(
          'Services',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontFamily: 'Poppins',
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.shopping_cart, color: Colors.white),
            onPressed: () => Navigator.pushNamed(context, '/myservices'),
            tooltip: 'My Services',
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadServices,
            tooltip: 'Refresh Services',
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
                Expanded(child: _buildServicesGrid()),
              ],
            ),
    );
  }
}
