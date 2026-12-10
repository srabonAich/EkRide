import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ekride_frontend/core/theme.dart';
import 'package:ekride_frontend/services/api_service.dart';
import 'package:ekride_frontend/services/app_settings_provider.dart';
import 'package:ekride_frontend/services/auth_provider.dart';
import 'package:ekride_frontend/services/ride_provider.dart';
import 'package:ekride_frontend/services/chat_socket_service.dart';
import 'package:ekride_frontend/services/chat_provider.dart';
import 'package:ekride_frontend/screens/auth_screen.dart';
import 'package:ekride_frontend/screens/main_screen.dart';

void main() {
  runApp(const EkRideApp());
}

class EkRideApp extends StatelessWidget {
  const EkRideApp({super.key});

  static final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final apiService = ApiService();
    final socketService = ChatSocketService();

    return MultiProvider(
      providers: [
        Provider<ApiService>.value(value: apiService),
        Provider<ChatSocketService>.value(value: socketService),
        ChangeNotifierProvider(create: (_) => AppSettingsProvider()),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(apiService)..restoreSession(),
        ),
        ChangeNotifierProvider(create: (_) => RideProvider(apiService)),
        ChangeNotifierProxyProvider<AuthProvider, ChatProvider>(
          create: (ctx) => ChatProvider(
            apiService: apiService,
            socketService: socketService,
          ),
          update: (ctx, auth, chat) {
            chat ??= ChatProvider(
              apiService: apiService,
              socketService: socketService,
            );
            chat.updateAuth(auth.token, auth.currentUser?.id);
            return chat;
          },
        ),
      ],
      child: Consumer<AppSettingsProvider>(
        builder: (context, appSettings, _) {
          return MaterialApp(
            navigatorKey: _navigatorKey,
            title: appSettings.isBangla ? 'একরাইড - স্মার্ট স্টুডেন্ট রাইড-শেয়ারিং' : 'EkRide - Smart Student Ride-Sharing',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: appSettings.themeMode,
            home: AppRoot(navigatorKey: _navigatorKey),
          );
        },
      ),
    );
  }
}

class AppRoot extends StatelessWidget {
  final GlobalKey<NavigatorState>? navigatorKey;

  const AppRoot({super.key, this.navigatorKey});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isInitializing) {
      final isDark = context.watch<AppSettingsProvider>().isDarkMode;
      return Scaffold(
        backgroundColor: AppTheme.getBackground(isDark),
        body: const Center(
          child: CircularProgressIndicator(color: AppTheme.primary),
        ),
      );
    }
    if (!auth.isAuthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = navigatorKey?.currentState;
        if (nav != null && nav.canPop()) {
          nav.popUntil((route) => route.isFirst);
        }
      });
      return const AuthScreen();
    }
    return const MainScreen();
  }
}
