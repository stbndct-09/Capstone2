import 'package:flutter/material.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink[50],
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SizedBox(height: 50),
              Center(
                child: Image.asset('assets/bvella_logo.png', height: 250),
              ),
              const SizedBox(height: 30),
              Text(
                "Bvella Skin is a premier aesthetic clinic located in Poblacion 1, Bauan, Batangas. With a team of expert aestheticians and committed professionals, the clinic specializes in advanced skincare treatments tailored to individual needs. Whether it's facials, body contouring, slimming, laser therapies, or rejuvenating procedures, Bvella Skin ensures clients receive luxurious, effective, and personalized care. The clinic combines modern dermatological technology with a relaxing environment to deliver a holistic beauty experience. Bvella Skin continues to be a trusted destination for clients seeking radiant skin and confident transformations.",
                style: TextStyle(
                  fontSize: 16,
                  fontFamily: 'Poppins',
                  color: Colors.pink[900],
                ),
                textAlign: TextAlign.justify,
              ),
            ],
          ),
          Positioned(
            top: 30,
            left: 20,
            child: IconButton(
              icon: Icon(Icons.arrow_back_ios_new, color: Colors.pink[700]),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
