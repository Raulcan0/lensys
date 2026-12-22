import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// 📦 Imports Lensys
import 'package:lensys/auth/loader.dart';
import 'package:lensys/auth/login.dart';
import 'package:lensys/auth/recovery.dart';
import 'package:lensys/auth/register.dart';
import 'package:lensys/evaluacion/application/text_size_provider.dart';
import 'package:lensys/evaluacion/application/theme_provider.dart';
import 'package:lensys/evaluacion/data/evaluacion_cache_repository.dart';
import 'package:lensys/evaluacion/application/release.dart';
import 'package:lensys/evaluacion/application/sincronizacion.dart';
import 'package:lensys/evaluacion/presentation/widgets/actualizaciones.dart';
import 'package:lensys/home.dart';
import 'package:lensys/custom/configurations.dart';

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

  await EvaluacionCacheService().init();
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

    // Sube lo que se haya guardado sin conexión y sigue revisando cada minuto
    // (después del primer frame: no se cambian providers durante el build).
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(sincronizacionProvider.notifier).iniciar(),
    );

    // 🔒 Ejecutar después del primer frame (ya existe MaterialApp)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final UpdateState updateState;
      try {
        updateState = await ref.read(
          updateCheckerProvider((
            appId: kAppId,
            currentBuild: kCurrentBuild,
          )).future,
        );
      } catch (e) {
        // Sin conexión no se revisan actualizaciones.
        debugPrint('No se pudo revisar actualizaciones: $e');
        return;
      }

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
