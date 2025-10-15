import 'package:flutter/material.dart';
import 'package:hershieldnew/screens/home_screen.dart';
import 'package:hershieldnew/services/background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize notification channels for background service
  await _initializeNotifications();
  
  await initializeBackgroundService();
  runApp(const MyApp());
}

Future<void> _initializeNotifications() async {
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
      
  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );
  
  await flutterLocalNotificationsPlugin.initialize(initializationSettings);
  
  // Create notification channel for background service
  const AndroidNotificationChannel serviceChannel = AndroidNotificationChannel(
    'emergency_alert_channel', // id
    'Emergency Alert Service', // title
    description: 'Notification channel for emergency alert background service',
    importance: Importance.low,
  );
  
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(serviceChannel);
  
  // Create notification channel for app status
  const AndroidNotificationChannel statusChannel = AndroidNotificationChannel(
    'app_status_channel', // id
    'App Status', // title
    description: 'Notification channel for app status notifications',
    importance: Importance.low,
  );
  
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(statusChannel);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Emergency Alert App',
      theme: ThemeData(
        primarySwatch: Colors.red,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
