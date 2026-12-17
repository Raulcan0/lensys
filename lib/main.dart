import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// 📦 Imports Lensys
import 'package:lensys/auth/loader.dart';
import 'package:lensys/auth/login.dart';
import 'package:lensys/auth/recovery.dart';
import 'package:lensys/auth/register.dart';
import 'package:lensys/evaluacion/providers/text_size_provider.dart';
import 'package:lensys/evaluacion/providers/theme_provider.dart';
import 'package:lensys/evaluacion/services/evaluacion_cache_service.dart';
import 'package:lensys/evaluacion/utils/release.dart';
import 'package:lensys/evaluacion/widgets/actualizaciones.dart';
import 'package:lensys/home.dart';
import 'package:lensys/custom/configurations.dart';
import 'package:lensys/custom/service_locator.dart';

const String kAppId = 'lensys';
const int kCurrentBuild = 47;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeServices();

  runApp(const ProviderScope(child: MyApp()));
}

Future<void> _initializeServices() async {
  await Supabase.initialize(
    url: Configurations.mSupabaseUrl,
    anonKey: Configurations.mSupabaseKey,
  );

  setupLocator();

  await locator<EvaluacionCacheService>().init();
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  @override
  void initState() {
    super.initState();

    // 🔒 Ejecutar después del primer frame (ya existe MaterialApp)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final updateState = await ref.read(
        updateCheckerProvider((
          appId: kAppId,
          currentBuild: kCurrentBuild,
        )).future,
      );

      if (!mounted) return;

      if (updateState.hasUpdate && updateState.info != null) {
        showDialog(
          context: context,
          barrierDismissible: !updateState.info!.obligatoria,
          builder: (_) => ActualizacionDialog(info: updateState.info!),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final textSize = ref.watch(textSizeProvider);
    final scaleFactor = textSize / 14.0;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'LensysApp',

      /// 🔥 TEMAS
      themeMode: themeMode,
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: const Color(0xFF003056),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF003056),
          foregroundColor: Colors.white,
        ),
        textTheme: GoogleFonts.robotoTextTheme(ThemeData.light().textTheme),
      ),
      darkTheme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        textTheme: GoogleFonts.robotoTextTheme(ThemeData.dark().textTheme),
      ),

      /// 🔥 ESCALADO DE TEXTO
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scaleFactor)),
          child: child ?? const SizedBox(),
        );
      },

      /// 🔥 RUTAS
      routes: {
        '/loader': (_) => const LoaderScreen(),
        '/home': (_) => const HomeScreen(),
        '/login': (_) => const Login(),
        '/register': (_) => const RegisterScreen(),
        '/recovery': (_) => const Recovery(),
        '/empresas': (_) => const HomeScreen(),
      },

      /// 🔥 ENTRY POINT
      home: const LoaderScreen(),
    );
  }
}
