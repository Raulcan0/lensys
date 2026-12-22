import 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';

/// Fila del resumen de la evaluación de resultados.
class ResumenCategoria {
  final String categoria;
  final double puntos;
  final double porcentaje;
  final bool esTotal;

  ResumenCategoria({
    required this.categoria,
    required this.puntos,
    required this.porcentaje,
    this.esTotal = false,
  });
}

/// Calcula los puntos de la evaluación de resultados (máximo 200): cada
/// subcategoría (o categoría sin subcategorías) vale lo mismo.
class ShingoResumenService {
  static List<ResumenCategoria> generarResumen(
    Map<String, ShingoResultData> hojas,
  ) {
    final List<ResumenCategoria> resumen = [];
    double totalPts = 0;
    int subcatCount = 0;

    // Validar que el mapa no esté vacío
    if (hojas.isEmpty) {
      resumen.add(
        ResumenCategoria(
          categoria: 'TOTAL',
          puntos: 0,
          porcentaje: 0,
          esTotal: true,
        ),
      );
      return resumen;
    }

    // Contar subcategorías (si no hay, cuenta la principal)
    hojas.forEach((_, cat) {
      if (cat.subcategorias.isEmpty) {
        subcatCount++;
      } else {
        subcatCount += cat.subcategorias.length;
      }
    });
    final puntosPorSubcat = subcatCount > 0 ? 200 / subcatCount : 0;

    hojas.forEach((nombre, cat) {
      if (cat.subcategorias.isEmpty) {
        final calif = cat.calificacion.toDouble();
        final puntos = calif * puntosPorSubcat / 5;
        final porcentaje =
            puntosPorSubcat > 0
                ? (puntos / puntosPorSubcat * 100).toDouble()
                : 0.0;
        totalPts += puntos;
        resumen.add(
          ResumenCategoria(
            categoria: nombre,
            puntos: puntos,
            porcentaje: porcentaje,
            esTotal: false,
          ),
        );
      } else {
        cat.subcategorias.forEach((subnombre, subcat) {
          final calif = subcat.calificacion.toDouble();
          final puntos = calif * puntosPorSubcat / 5;
          final porcentaje =
              puntosPorSubcat > 0
                  ? (puntos / puntosPorSubcat * 100).toDouble()
                  : 0.0;
          totalPts += puntos;
          resumen.add(
            ResumenCategoria(
              categoria: '$nombre > $subnombre',
              puntos: puntos,
              porcentaje: porcentaje,
              esTotal: false,
            ),
          );
        });
      }
    });

    resumen.add(
      ResumenCategoria(
        categoria: 'TOTAL',
        puntos: totalPts,
        porcentaje: subcatCount > 0 ? totalPts / 200 * 100 : 0,
        esTotal: true,
      ),
    );

    return resumen;
  }
}
