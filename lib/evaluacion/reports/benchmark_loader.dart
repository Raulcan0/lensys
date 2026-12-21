import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Carga los JSON de benchmark que alimentan las interpretaciones de los
/// reportes.
///
/// Nota: lee `assets/t1.json`..`assets/t3.json`, la misma ruta que usaba el
/// dashboard. Si esos archivos no existen en assets, la lista sale vacía y
/// los reportes muestran "Interpretación no encontrada".
Future<List<Map<String, dynamic>>> cargarBenchmarkReportes() async {
  final List<Map<String, dynamic>> allData = [];

  for (int i = 1; i <= 3; i++) {
    try {
      final jsonString = await rootBundle.loadString('assets/diagnostico/t$i.json');
      final List<dynamic> data = json.decode(jsonString);
      allData.addAll(data.cast<Map<String, dynamic>>());
    } catch (e) {
      debugPrint('Error cargando diagnostico/t$i.json: $e');
    }
  }

  return allData;
}
