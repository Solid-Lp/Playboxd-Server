import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/app_shell.dart';
import 'screens/choose_username_screen.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';
import 'services/app_settings.dart';
import 'services/current_user.dart';
import 'services/session_store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings().load();
  await CurrentUser().load();
  runApp(MyApp());
}

// Para onde o app vai ao abrir
enum _StartScreen { login, app, chooseUsername }

// Largura máxima do app no navegador do computador
const double _maxAppWidth = 520;

class MyApp extends StatelessWidget {
  MyApp({super.key});

  final _settings = AppSettings();

  // Uma vez só: mudar fonte/contraste reconstrói o app e não deve revalidar
  late final Future<_StartScreen> _loginCheck = checkLogin();

  // Valida o login ao abrir o app e troca o token por um novo de 7 dias
  Future<_StartScreen> checkLogin() async {
    await SessionStore.migrateFromPrefs();

    final token = await SessionStore.getToken();
    if (token == null) return _StartScreen.login;

    try {
      final response = await http
          .get(
            Uri.parse('${ApiService.baseUrl}/me'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 401) {
        // Login vencido ou senha redefinida em outro aparelho
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('username');
        await prefs.remove('email');
        await SessionStore.clear();
        return _StartScreen.login;
      }

      final data = jsonDecode(response.body);
      if (data['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await SessionStore.setToken(data['token']);
        await prefs.setString('email', data['user']['email']);
        await CurrentUser().setFromServer(data['user']);
        // Conta do Google que fechou o app antes de escolher o nome e aceitar os termos
        if (data['needsUsername'] == true) return _StartScreen.chooseUsername;
      }
    } catch (e) {
      // Sem internet ou servidor acordando: segue com o token atual
      debugPrint('Erro ao validar login: $e');
    }

    return _StartScreen.app;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final isHighContrast = _settings.highContrast;
        final colorScheme = ColorScheme.fromSeed(
          seedColor: _settings.accentColor,
          brightness: isHighContrast ? Brightness.light : Brightness.dark,
          background: _settings.bgColor,
          surface: _settings.cardColor,
          onBackground: _settings.textColor,
          onSurface: _settings.textColor,
          onPrimary: _settings.accentTextColor,
        );

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Playboxd',
          // Num monitor, o app fica numa coluna com largura de celular
          builder: (context, child) {
            final media = MediaQuery.of(context);
            // Só no navegador: tablets Android continuam em tela cheia
            if (!kIsWeb || media.size.width <= _maxAppWidth) return child!;
            return ColoredBox(
              color: const Color(0xFF020510),
              child: Center(
                child: SizedBox(
                  width: _maxAppWidth,
                  child: MediaQuery(
                    data: media.copyWith(size: Size(_maxAppWidth, media.size.height)),
                    child: child!,
                  ),
                ),
              ),
            );
          },
          theme: ThemeData(
            colorScheme: colorScheme,
            scaffoldBackgroundColor: _settings.bgColor,
            cardColor: _settings.cardColor,
            textTheme: ThemeData(brightness: isHighContrast ? Brightness.light : Brightness.dark)
                .textTheme
                .apply(
                  bodyColor: _settings.textColor,
                  displayColor: _settings.textColor,
                ),
            iconTheme: IconThemeData(color: _settings.textColor),
            useMaterial3: true,
          ),
          home: FutureBuilder<_StartScreen>(
            future: _loginCheck,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Scaffold(
                  backgroundColor: Color(0xFF020817),
                  body: Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF39FF14),
                    ),
                  ),
                );
              }

              switch (snapshot.data!) {
                case _StartScreen.app:
                  return const AppShell();
                case _StartScreen.chooseUsername:
                  return ChooseUsernameScreen(
                    initialUsername: CurrentUser().username,
                    onboarding: true,
                  );
                case _StartScreen.login:
                  return const LoginScreen();
              }
            },
          ),
        );
      },
    );
  }
}
