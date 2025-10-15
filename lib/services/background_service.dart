import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:send_message/send_message.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'dart:io' show Platform;

final speechToText = stt.SpeechToText();
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();


Future<void> initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  /// IMPORTANT: Foreground service notification required for Android 12+
  /// This defines what users see while the service runs
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: 'emergency_alert_channel',
      initialNotificationTitle: 'Emergency Alert Service',
      initialNotificationContent: 'Monitoring for emergency phrases',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  if (service is AndroidServiceInstance) {
    (service).setAsForegroundService();
    
    // Show service started notification immediately
    print('Showing startup notification for Android service');
    try {
      await flutterLocalNotificationsPlugin.show(
        1000, // different ID for startup notification
        '🟢 Emergency Service Started',
        'Background monitoring is active',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'emergency_alert_channel',
            'Emergency Alert Service',
            channelDescription: 'Notification channel for emergency alert background service',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
      );
      print('Startup notification shown successfully');
    } catch (e) {
      print('Error showing startup notification: $e');
    }
  }

  // Initialize speech to text
  await speechToText.initialize();

  // Get emergency contact and settings
  final prefs = await SharedPreferences.getInstance();
  final emergencyPhone = prefs.getString('emergency_phone') ?? '';
  final emergencyName = prefs.getString('emergency_name') ?? '';
  final isServiceEnabled = prefs.getBool('service_enabled') ?? false;

  print('Background service started. Service enabled: $isServiceEnabled, Phone: ${emergencyPhone.isNotEmpty ? "set" : "empty"}, Name: $emergencyName');

  // Show initial status notification
  await _showAppStatusNotification(isServiceEnabled, emergencyName);

  service.on('stopService').listen((event) {
    _updateAppStatusNotification(false, emergencyName); // Show inactive status
    service.stopSelf();
  });

  if (!isServiceEnabled || emergencyPhone.isEmpty) {
    // Update notification to show inactive status
    await _updateAppStatusNotification(false, emergencyName);
    return;
  }

  // Start listening for voice commands
  _startVoiceMonitoring(emergencyPhone, emergencyName, service);
}

void _startVoiceMonitoring(
    String phone, String name, ServiceInstance service) async {
  // Check microphone permission status (don't request in background)
  final micStatus = await Permission.microphone.status;
  if (!micStatus.isGranted) {
    print('Microphone permission not granted. Cannot start voice monitoring.');
    return;
  }

  // Listen to microphone continuously
  while (true) {
    try {
      if (await speechToText.initialize()) {
        speechToText.listen(
          onResult: (result) async {
            String recognizedText = result.recognizedWords.toLowerCase();

            // Check for emergency keywords
            if (_isEmergencyPhrase(recognizedText)) {
              await _triggerEmergency(phone, name);
              speechToText.stop();
              // Restart listening after 2 seconds
              Future.delayed(const Duration(seconds: 2), () {
                _startVoiceMonitoring(phone, name, service);
              });
            }
          },
          listenMode: stt.ListenMode.dictation,
        );

        // Listen for 30 seconds then restart
        await Future.delayed(const Duration(seconds: 30));
        speechToText.stop();
      }
    } catch (e) {
      print('Voice monitoring error: $e');
    }

    // Small delay before restarting
    await Future.delayed(const Duration(seconds: 1));
  }
}

bool _isEmergencyPhrase(String text) {
  final keywords = ['help', 'emergency', 'sos', 'danger', 'alert'];
  return keywords.any((keyword) => text.contains(keyword));
}

Future<void> _triggerEmergency(String phone, String name) async {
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
    await FlutterPhoneDirectCaller.callNumber(phone);

    // Send SMS with location (works offline - goes to queue)
    String message = 'EMERGENCY ALERT from Emergency App! '
        'Location: https://maps.google.com/?q=${position.latitude},${position.longitude} '
        'Lat: ${position.latitude}, Long: ${position.longitude}';

    await sendSMS(
      message: message,
      recipients: [phone],
      sendDirect: true,  // Skip confirmation dialog (Android only)
    );

    print('Emergency triggered for $name at $phone');
  } catch (e) {
    print('Error triggering emergency: $e');
  }
}

Future<void> _showAppStatusNotification(bool isActive, String emergencyContactName) async {
  print('Showing app status notification: isActive=$isActive, contact=$emergencyContactName');
  
  const AndroidNotificationDetails androidPlatformChannelSpecifics =
      AndroidNotificationDetails(
    'app_status_channel', // channel id
    'App Status', // channel name
    channelDescription: 'Shows whether the emergency alert app is active',
    importance: Importance.high,
    priority: Priority.high,
    showWhen: false,
    ongoing: true,
    autoCancel: false,
    icon: '@mipmap/ic_launcher',
    playSound: false,
    enableVibration: false,
  );

  const NotificationDetails platformChannelSpecifics =
      NotificationDetails(android: androidPlatformChannelSpecifics);

  final String title = isActive ? '🟢 Emergency Alert Active' : '🔴 Emergency Alert Inactive';
  final String body = isActive 
      ? 'Listening for emergency keywords • Contact: $emergencyContactName'
      : 'Emergency monitoring is disabled';

  try {
    await flutterLocalNotificationsPlugin.show(
      999, // notification id
      title,
      body,
      platformChannelSpecifics,
    );
    print('App status notification shown successfully');
  } catch (e) {
    print('Error showing notification: $e');
  }
}

Future<void> _updateAppStatusNotification(bool isActive, String emergencyContactName) async {
  await _showAppStatusNotification(isActive, emergencyContactName);
}
