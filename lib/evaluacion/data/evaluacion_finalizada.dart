import 'package:shared_preferences/shared_preferences.dart';

/// Marca de "evaluación finalizada" por empresa, guardada en el dispositivo.
///
/// Antes la marca se guardaba con el id de la evaluación, pero cada vez que
/// se abre una empresa se genera un id nuevo: la marca nunca se volvía a
/// leer y la evaluación seguía abierta. Ahora se guarda por empresa.
class EvaluacionFinalizada {
  EvaluacionFinalizada._();

  static String _clave(String empresaId) =>
      'evaluacion_finalizada_empresa_$empresaId';

  static Future<bool> esFinalizada(String empresaId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_clave(empresaId)) ?? false;
  }

  static Future<void> marcar(String empresaId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_clave(empresaId), true);
  }

  /// Vuelve a abrir la evaluación de la empresa.
  static Future<void> reabrir(String empresaId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_clave(empresaId));
  }
}
