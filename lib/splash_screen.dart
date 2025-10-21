import 'dart:async';
import 'package:LBDC/admin_dashboard_page.dart';
import 'package:LBDC/complaint_dashboard_page.dart';
import 'package:LBDC/home_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();

    // Animation setup
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();

    Future.delayed(const Duration(seconds: 5), _checkLoginStatus);

    // Navigate to LoginSelectionPage after 3 sec
    Timer(const Duration(seconds: 10), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
      );
    });
  }

  Future<void> _checkLoginStatus() async {
    User? user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      // User is already logged in, now check if they are the admin
      final prefs = await SharedPreferences.getInstance();
      bool isAdmin = prefs.getBool('isAdmin') ?? false;

      if (isAdmin) {
        // Navigate to Admin Screen
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const CSAdminDashboardPage()),
        );
      } else {
        // Navigate to Normal User Home Screen
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => ComplaintDashboardPage(toggleTheme: () {}),
          ),
        );
      }
    } else {
      // No user is logged in, navigate to Login Screen
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const HomePage()),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: FadeTransition(
          opacity: _animation,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                "assets/images/logo.png", // Make sure file exists
                height: 120,
              ),
              const SizedBox(height: 20),
              const Text(
                "Location Based\nDepartmental Complaints", // Use \n to create two lines
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                ),
              ),

              const SizedBox(height: 30),
              CircularProgressIndicator(color: Colors.blue.shade700),
            ],
          ),
        ),
      ),
    );
  }
}
