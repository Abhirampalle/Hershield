import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:send_message/send_message.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool isMonitoring = false;
  String? emergencyPhone;
  String? emergencyName;
  bool isServiceRunning = false;

  @override
  void initState() {
    super.initState();
    _loadEmergencyContact();
    _checkServiceStatus();
  }

  Future<void> _loadEmergencyContact() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      emergencyPhone = prefs.getString('emergency_phone');
      emergencyName = prefs.getString('emergency_name');
      isMonitoring = prefs.getBool('service_enabled') ?? false;
    });
  }

  Future<void> _checkServiceStatus() async {
    final service = FlutterBackgroundService();
    isServiceRunning = await FlutterBackgroundService().isRunning();
    setState(() {});
  }

  Future<void> _requestPermissions() async {
    final permissions = [
      Permission.microphone,
      Permission.location,
      Permission.phone,
      Permission.sms,
      Permission.notification,
      if (!isMonitoring) Permission.ignoreBatteryOptimizations,
    ];

    final statuses = await permissions.request();

    if (statuses[Permission.microphone]!.isGranted &&
        statuses[Permission.location]!.isGranted &&
        statuses[Permission.phone]!.isGranted &&
        statuses[Permission.sms]!.isGranted &&
        statuses[Permission.notification]!.isGranted) {
      return;
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Some permissions were denied. Please grant all permissions for the app to work properly.')),
      );
    }
  }

  Future<void> _startMonitoring() async {
    if (emergencyPhone == null || emergencyPhone!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add an emergency contact first')),
      );
      return;
    }

    await _requestPermissions();

    final service = FlutterBackgroundService();
    bool isRunning = await FlutterBackgroundService().isRunning();

    if (!isRunning) {
      service.startService();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('service_enabled', true);

    setState(() {
      isMonitoring = true;
      isServiceRunning = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content:
              Text('Emergency monitoring started. Listening for keywords...')),
    );
  }

  Future<void> _stopMonitoring() async {
    final service = FlutterBackgroundService();
    service.invoke('stopService');

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('service_enabled', false);

    setState(() {
      isMonitoring = false;
      isServiceRunning = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Emergency monitoring stopped')),
    );
  }

  Future<void> _triggerSOS() async {
    if (emergencyPhone == null || emergencyPhone!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add an emergency contact first'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🚨 EMERGENCY SOS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Emergency call and SMS will be sent to:'),
            const SizedBox(height: 8),
            Text(
              '$emergencyName ($emergencyPhone)',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'This will:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text('• Make an emergency call'),
            const Text('• Send your location via SMS'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text(
              'SEND SOS',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        // Get current location
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        ).timeout(
          const Duration(seconds: 10),
          onTimeout: () async =>
              await Geolocator.getLastKnownPosition() ??
              Position(
                latitude: 0,
                longitude: 0,
                timestamp: DateTime.now(),
                accuracy: 0,
                altitude: 0,
                heading: 0,
                speed: 0,
                speedAccuracy: 0,
                altitudeAccuracy: 0,
                headingAccuracy: 0,
              ),
        );

        // Make emergency call
        await FlutterPhoneDirectCaller.callNumber(emergencyPhone!);

        // Send SMS with location
        String message = '🚨 EMERGENCY SOS from Emergency App! '
            'Location: https://maps.google.com/?q=${position.latitude},${position.longitude} '
            'Lat: ${position.latitude}, Long: ${position.longitude}';

        await sendSMS(
          message: message,
          recipients: [emergencyPhone!],
          sendDirect: true,
        );

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Emergency call and SMS sent to $emergencyName'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error sending SOS: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _addEmergencyContact() {
    final phoneController = TextEditingController();
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Emergency Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Contact Name',
                hintText: 'e.g., Mom, Dad, Friend',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                hintText: 'e.g., +1234567890',
              ),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              if (phoneController.text.isNotEmpty &&
                  nameController.text.isNotEmpty) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('emergency_phone', phoneController.text);
                await prefs.setString('emergency_name', nameController.text);

                setState(() {
                  emergencyPhone = phoneController.text;
                  emergencyName = nameController.text;
                });

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Emergency contact added successfully')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Alert App'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status card
            Card(
              color: isMonitoring ? Colors.green[50] : Colors.grey[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Icon(
                      isMonitoring ? Icons.mic : Icons.mic_none,
                      size: 48,
                      color: isMonitoring ? Colors.green : Colors.grey,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isMonitoring
                          ? 'Monitoring Active'
                          : 'Monitoring Inactive',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isMonitoring ? Colors.green : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            // SOS Button
            SizedBox(
              width: double.infinity,
              height: 120,
              child: ElevatedButton(
                onPressed: _triggerSOS,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 8,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.emergency,
                      size: 48,
                      color: Colors.white,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'EMERGENCY SOS',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap to send emergency alert',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            // Emergency contact display
            if (emergencyName != null && emergencyPhone != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Emergency Contact',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        emergencyName!,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        emergencyPhone!,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            // Add/Edit contact button
            ElevatedButton(
              onPressed: _addEmergencyContact,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(
                emergencyName == null
                    ? 'Add Emergency Contact'
                    : 'Edit Contact',
                style: const TextStyle(fontSize: 16, color: Colors.white),
              ),
            ),
            const SizedBox(height: 24),
            // Start/Stop button
            ElevatedButton(
              onPressed: isMonitoring ? _stopMonitoring : _startMonitoring,
              style: ElevatedButton.styleFrom(
                backgroundColor: isMonitoring ? Colors.red : Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(
                isMonitoring ? 'Stop Monitoring' : 'Start Monitoring',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 32),
            // Information section
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How It Works',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      '1. Add an emergency contact\n'
                      '2. Tap "Start Monitoring" for voice activation\n'
                      '3. Use the red SOS button for immediate emergency\n'
                      '4. The app will listen for keywords: "help", "emergency", "sos", "danger", "alert"\n'
                      '5. When triggered (voice or SOS button), the app will:\n'
                      '   • Make an emergency call\n'
                      '   • Send SMS with your location\n'
                      '6. Works even when phone is locked or app is in background',
                      style: TextStyle(fontSize: 13, height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
