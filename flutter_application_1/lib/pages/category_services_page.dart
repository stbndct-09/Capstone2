import 'package:flutter/material.dart';

class CategoryServicesPage extends StatelessWidget {
  final String category;
  final List<Map<String, dynamic>> services;

  const CategoryServicesPage({
    Key? key,
    this.category = "Category",
    this.services = const [],
  }) : super(key: key);

  // Helper: returns the right image for each category
  String getServiceImage(String category) {
    switch (category) {
      case "Facials":
        return "assets/cleansing.jpg";
      case "Body Treatments":
        return "assets/bodytreatment.jpg";
      case "Slimming Treatments":
        return "assets/slimming.png";
      case "Laser Treatments":
        return "assets/laser.jpg";
      case "Gluta Treatments":
        return "assets/gluta.png";
      default:
        return "assets/default.jpg"; // fallback
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      appBar: AppBar(
        title: Text(category, style: TextStyle(fontFamily: 'Poppins')),
        backgroundColor: Colors.pink[300],
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: services.isEmpty
          ? Center(
              child: Text(
                "No services available in this category yet.",
                style: TextStyle(
                  fontSize: 16,
                  fontFamily: 'Poppins',
                  color: Colors.grey[600],
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: GridView.builder(
                itemCount: services.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 3 / 2.3,
                ),
                itemBuilder: (context, index) {
                  final service = services[index];
                  return Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.pink.shade100, Colors.white],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.pink.shade100.withOpacity(0.3),
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Service name
                        Text(
                          service["name"] ?? "Unnamed Service",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Colors.pink[800],
                            fontFamily: 'Poppins',
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 6),
                        Text(
                          service["price"] != null
                              ? "₱${service["price"]}"
                              : "No price",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.pink[700],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}
