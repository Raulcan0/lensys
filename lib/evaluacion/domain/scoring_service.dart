import 'dart:developer' as dev;

import 'package:lensys/evaluacion/domain/models/comportamiento.dart';
import 'package:lensys/evaluacion/domain/models/dimension.dart';
import 'package:lensys/evaluacion/domain/models/principio.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';

/// Punto del gráfico "Evaluación principio-rol".
class PuntoPrincipioRol {
  /// Promedio del nivel (0..5).
  final double x;

  /// Posición del principio en [ShingoCatalogo.principios] (1..10).
  final double y;
  final Nivel nivel;

  const PuntoPrincipioRol({
    required this.x,
    required this.y,
    required this.nivel,
  });
}

/// Fila de la tabla "Resultados en tiempo real" (principio + comportamiento).
class FilaResumenComportamiento {
  final String principio;
  final String comportamiento;
  final Map<String, int> sumas;
  final Map<String, int> conteos;
  final Map<String, Set<String>> sistemas;
  final Map<String, List<String>> observaciones;

  FilaResumenComportamiento({
    required this.principio,
    required this.comportamiento,
    required this.sumas,
    required this.conteos,
    required this.sistemas,
    required this.observaciones,
  });

  /// Promedio con 2 decimales o '-' si no hay calificaciones del nivel.
  String textoPromedio(String nivel) {
    final suma = sumas[nivel] ?? 0;
    final count = conteos[nivel]!;
    return count > 0 ? (suma / count).toStringAsFixed(2) : '-';
  }

  String textoSistemas(String nivel) {
    final s = sistemas[nivel]!;
    return s.isEmpty ? '-' : s.join(', ');
  }

  String textoObservaciones(String nivel) {
    final obs = observaciones[nivel]!;
    return obs.isNotEmpty ? obs.join(' | ') : '-';
  }
}

/// Utilidad para promedio de “sistemas” por nivel (visual en detalles).
class SistemasPromedio {
  final Map<String, Set<String>> _sistemasPorNivel = {
    'Ejecutivo': <String>{},
    'Gerente': <String>{},
    'Miembro': <String>{},
  };

  void agregar(String nivel, List<String> sistemas) {
    final key = nivel.capitalize();
    if (_sistemasPorNivel.containsKey(key)) {
      _sistemasPorNivel[key]!.addAll(sistemas);
    }
  }

  double promedio() {
    final totalSistemas = _sistemasPorNivel.values.fold<int>(
      0,
      (sum, set) => sum + set.length,
    );
    final nivelesConSistemas =
        _sistemasPorNivel.values.where((set) => set.isNotEmpty).length;
    return nivelesConSistemas == 0
        ? 0.0
        : totalSistemas / _sistemasPorNivel.length;
  }
}

/// Cálculos de promedios y puntajes de la evaluación. Funciones puras: no
/// dependen de Flutter, Supabase ni del estado de la app.
class ScoringService {
  ScoringService._();

  // ---------------------------------------------------------------------
  // Avance
  // ---------------------------------------------------------------------

  /// Fracción de avance de una dimensión: calificaciones / comportamientos.
  static double progresoDimension(int calificaciones, String dimensionId) =>
      calificaciones / ShingoCatalogo.totalComportamientos(dimensionId);

  // ---------------------------------------------------------------------
  // Tabla de resultados ('Dimensión N' -> id -> filas)
  // ---------------------------------------------------------------------

  /// Todas las filas de una dimensión de la tabla.
  static List<Map<String, dynamic>> filasDeDimension(
    TablaDatos tabla,
    String claveInterna,
  ) {
    final evalMap = tabla[claveInterna];
    return evalMap != null
        ? evalMap.values.expand((l) => l).toList()
        : <Map<String, dynamic>>[];
  }

  static Map<String, double> _promediosPorNivel(
    List<Map<String, dynamic>> filas,
  ) {
    final suma = {'Ejecutivo': 0.0, 'Gerente': 0.0, 'Miembro': 0.0};
    final conteo = {'Ejecutivo': 0, 'Gerente': 0, 'Miembro': 0};
    for (final fila in filas) {
      final cargo = Nivel.desdeCargoConDefault(fila['cargo_raw'] ?? '').etiqueta;
      final valor = (fila['valor'] ?? 0).toDouble();
      if (suma.containsKey(cargo)) {
        suma[cargo] = suma[cargo]! + valor;
        conteo[cargo] = conteo[cargo]! + 1;
      }
    }
    return {
      for (final n in Nivel.values)
        n.etiqueta: conteo[n.etiqueta]! > 0
            ? suma[n.etiqueta]! / conteo[n.etiqueta]!
            : 0.0,
    };
  }

  /// Promedio (0..5) por dimensión ('1'..'3') y cargo
  /// ('EJECUTIVOS' | 'GERENTES' | 'MIEMBROS DE EQUIPO').
  static Map<String, Map<String, double>> promediosPorDimensionYCargo(
    TablaDatos tabla,
  ) {
    final Map<String, Map<String, double>> resultado = {};
    for (final dim in ShingoCatalogo.dimensiones) {
      final prom = _promediosPorNivel(filasDeDimension(tabla, dim.claveInterna));
      resultado[dim.id] = {
        for (final n in Nivel.values) n.plural: prom[n.etiqueta]!,
      };
    }
    return resultado;
  }

  /// Promedio (2 decimales) por 'Dimensión N' y 'Ejecutivo'|'Gerente'|'Miembro'.
  static Map<String, Map<String, double>> promediosParaDetalles(
    TablaDatos tabla,
  ) {
    final Map<String, Map<String, double>> resultado = {};
    for (final dim in ShingoCatalogo.dimensiones) {
      final prom = _promediosPorNivel(filasDeDimension(tabla, dim.claveInterna));
      resultado[dim.claveInterna] = {
        for (final n in Nivel.values)
          n.etiqueta: double.parse(prom[n.etiqueta]!.toStringAsFixed(2)),
      };
    }
    return resultado;
  }

  /// Puntos globales de comportamientos (máximo 800) según los pesos por
  /// dimensión y cargo de [ShingoCatalogo].
  static double totalPuntosGlobal(TablaDatos tabla) {
    final promedios = promediosPorDimensionYCargo(tabla);
    double total = 0;
    for (final id in promedios.keys) {
      final cargos = promedios[id]!;
      final dim = ShingoCatalogo.porId(id)!;
      final pesos = {
        for (final n in Nivel.values) n.plural: dim.puntosPorNivel[n]!,
      };
      cargos.forEach((cargo, prom) {
        total += (prom / 5.0) * pesos[cargo]!;
      });
    }
    return total;
  }

  /// Promedios por nivel + 'General' + 'Sistemas' de cada dimensión, para la
  /// pantalla de detalles. [dimensiones] son los nombres visibles en orden y
  /// [claveInterna] traduce cada nombre a 'Dimensión N'.
  static Map<String, Map<String, double>> promediosDetallePorDimension(
    TablaDatos tabla,
    List<String> dimensiones,
    Map<String, String> claveInterna,
  ) {
    final promediosPorDimension = <String, Map<String, double>>{};
    for (final dim in dimensiones) {
      final keyInterna = claveInterna[dim] ?? dim;
      final filas = filasDeDimension(tabla, keyInterna);

      final sumasNivel = {'Ejecutivo': 0.0, 'Gerente': 0.0, 'Miembro': 0.0};
      final conteosNivel = {'Ejecutivo': 0, 'Gerente': 0, 'Miembro': 0};
      final sistemasPromedio = SistemasPromedio();

      for (var f in filas) {
        final nivel = Nivel.desdeCargoConDefault(f['cargo_raw'] ?? '').etiqueta;
        final valor = (f['valor'] ?? 0).toDouble();
        final sistemas = parseSistemas(f['sistemas']);
        sumasNivel[nivel] = sumasNivel[nivel]! + valor;
        conteosNivel[nivel] = conteosNivel[nivel]! + 1;
        sistemasPromedio.agregar(nivel, sistemas);
      }

      final promediosNivel = <String, double>{};
      double totalProm = 0;
      sumasNivel.forEach((nivel, suma) {
        final cnt = conteosNivel[nivel]!;
        final prom = cnt > 0 ? suma / cnt : 0;
        promediosNivel[nivel] = double.parse(prom.toStringAsFixed(2));
        totalProm += prom;
      });
      promediosNivel['General'] = double.parse(
        (totalProm / sumasNivel.length).toStringAsFixed(2),
      );
      promediosNivel['Sistemas'] = double.parse(
        sistemasPromedio.promedio().toStringAsFixed(2),
      );
      promediosPorDimension[dim] = promediosNivel;
    }
    return promediosPorDimension;
  }

  /// Agrupa las filas de una dimensión por principio y comportamiento con
  /// sumas, conteos, sistemas y observaciones por nivel.
  static List<FilaResumenComportamiento> resumenPorComportamiento(
    List<Map<String, dynamic>> filas,
  ) {
    final sumas = <String, Map<String, Map<String, int>>>{};
    final conteos = <String, Map<String, Map<String, int>>>{};
    final sistemasPorNivel = <String, Map<String, Map<String, Set<String>>>>{};
    final observacionesPorNivel =
        <String, Map<String, Map<String, List<String>>>>{};

    for (var f in filas) {
      final String principio = f['principio'] ?? '';
      final String comportamiento = f['comportamiento'] ?? '';
      final nivel = Nivel.desdeCargoConDefault(f['cargo'] ?? '').etiqueta;
      final int valor = ((f['valor'] ?? 0) as num).toInt();
      final sistemas = parseSistemas(f['sistemas']);
      final observacion = f['observaciones'] ?? '';

      sumas.putIfAbsent(principio, () => {});
      sumas[principio]!.putIfAbsent(
        comportamiento,
        () => {'Ejecutivo': 0, 'Gerente': 0, 'Miembro': 0},
      );
      conteos.putIfAbsent(principio, () => {});
      conteos[principio]!.putIfAbsent(
        comportamiento,
        () => {'Ejecutivo': 0, 'Gerente': 0, 'Miembro': 0},
      );
      sistemasPorNivel.putIfAbsent(principio, () => {});
      sistemasPorNivel[principio]!.putIfAbsent(
        comportamiento,
        () => {
          'Ejecutivo': <String>{},
          'Gerente': <String>{},
          'Miembro': <String>{},
        },
      );
      observacionesPorNivel.putIfAbsent(principio, () => {});
      observacionesPorNivel[principio]!.putIfAbsent(
        comportamiento,
        () => {
          'Ejecutivo': <String>[],
          'Gerente': <String>[],
          'Miembro': <String>[],
        },
      );

      sumas[principio]![comportamiento]![nivel] =
          sumas[principio]![comportamiento]![nivel]! + valor;
      conteos[principio]![comportamiento]![nivel] =
          conteos[principio]![comportamiento]![nivel]! + 1;
      for (var s in sistemas) {
        sistemasPorNivel[principio]![comportamiento]![nivel]!.add(s);
      }
      if (observacion.isNotEmpty) {
        observacionesPorNivel[principio]![comportamiento]![nivel]!.add(
          observacion,
        );
      }
    }

    final resultado = <FilaResumenComportamiento>[];
    for (final e in sumas.entries) {
      final p = e.key;
      for (final cEntry in e.value.entries) {
        final c = cEntry.key;
        resultado.add(
          FilaResumenComportamiento(
            principio: p,
            comportamiento: c,
            sumas: e.value[c]!,
            conteos: conteos[p]![c]!,
            sistemas: sistemasPorNivel[p]![c]!,
            observaciones: observacionesPorNivel[p]![c]!,
          ),
        );
      }
    }
    return resultado;
  }

  // ---------------------------------------------------------------------
  // Dashboard (filas planas de la cache)
  // ---------------------------------------------------------------------

  /// Agrupa las filas por dimensión -> principio -> comportamiento y calcula
  /// los promedios por nivel de cada comportamiento.
  static List<Dimension> procesarDimensiones(List<Map<String, dynamic>> raw) {
    final Map<String, List<Map<String, dynamic>>> porDimension = {};
    for (final fila in raw) {
      final dimNombre = (fila['dimension_id']?.toString()) ?? 'Sin dimensión';
      porDimension.putIfAbsent(dimNombre, () => []).add(fila);
    }

    final List<Dimension> dimsModel = [];

    porDimension.forEach((dimNombre, filasDim) {
      double sumaGeneralDim = 0;
      int conteoGeneralDim = 0;

      // Agrupar por 'principio'
      final Map<String, List<Map<String, dynamic>>> porPrincipio = {};
      for (final fila in filasDim) {
        final priNombre = (fila['principio'] as String?) ?? 'Sin principio';
        porPrincipio.putIfAbsent(priNombre, () => []).add(fila);
      }

      final List<Principio> principiosModel = [];

      porPrincipio.forEach((priNombre, filasPri) {
        // Promedio del principio = todas sus calificaciones válidas.
        double sumaTotalPrincipio = 0;
        int conteoTotalPrincipio = 0;

        // Agrupar por 'comportamiento'
        final Map<String, List<Map<String, dynamic>>> porComportamiento = {};
        for (final filaP in filasPri) {
          final compNombre =
              (filaP['comportamiento'] as String?) ?? 'Sin comportamiento';
          porComportamiento.putIfAbsent(compNombre, () => []).add(filaP);
        }

        final List<Comportamiento> compsModel = [];

        porComportamiento.forEach((compNombre, filasComp) {
          double sumaEj = 0, sumaGe = 0, sumaMi = 0;
          int countEj = 0, countGe = 0, countMi = 0;

          for (final row in filasComp) {
            final valor = (row['valor'] as num?)?.toDouble() ?? 0.0;
            final nivel = Nivel.desdeCargo((row['cargo_raw'] as String?) ?? '');

            if (valor > 0) {
              sumaTotalPrincipio += valor;
              conteoTotalPrincipio++;
            }

            if (nivel == Nivel.ejecutivo) {
              sumaEj += valor;
              countEj++;
            } else if (nivel == Nivel.gerente) {
              sumaGe += valor;
              countGe++;
            } else if (nivel == Nivel.miembro) {
              sumaMi += valor;
              countMi++;
            }
          }

          final double promEj = (countEj > 0) ? (sumaEj / countEj) : 0.0;
          final double promGe = (countGe > 0) ? (sumaGe / countGe) : 0.0;
          final double promMi = (countMi > 0) ? (sumaMi / countMi) : 0.0;

          // Sistemas únicos y observaciones por cargo.
          final Set<String> sistemasSet = {};
          String observacionesEj = '';
          String observacionesGe = '';
          String observacionesMi = '';

          for (final row in filasComp) {
            final nivel = Nivel.desdeCargo((row['cargo_raw'] as String?) ?? '');

            final listaSistemas =
                (row['sistemas'] as List<dynamic>?)
                    ?.map((s) => s.toString().trim())
                    .where((s) => s.isNotEmpty)
                    .toList() ??
                <String>[];

            sistemasSet.addAll(listaSistemas);

            final obs = (row['observaciones'] as String?) ?? '';
            if (obs.isNotEmpty) {
              if (nivel == Nivel.ejecutivo) {
                observacionesEj = obs;
              } else if (nivel == Nivel.gerente) {
                observacionesGe = obs;
              } else if (nivel == Nivel.miembro) {
                observacionesMi = obs;
              }
            }
          }

          final List<String> sistemas = sistemasSet.toList();
          sistemas.sort();

          compsModel.add(
            Comportamiento(
              nombre: compNombre,
              promedioEjecutivo: promEj,
              promedioGerente: promGe,
              promedioMiembro: promMi,
              sistemas: sistemas,
              observaciones:
                  observacionesEj.isNotEmpty
                      ? observacionesEj
                      : observacionesGe.isNotEmpty
                      ? observacionesGe
                      : observacionesMi.isNotEmpty
                      ? observacionesMi
                      : null,
              nivel: null,
              principioId: priNombre,
              id: '',
              cargo: null,
            ),
          );
        });

        final double promedioPri =
            (conteoTotalPrincipio > 0)
                ? (sumaTotalPrincipio / conteoTotalPrincipio)
                : 0.0;

        dev.log(
          'Principio: $priNombre | total valores: $conteoTotalPrincipio, '
          'suma: $sumaTotalPrincipio, promedio: $promedioPri',
          name: 'ScoringService',
        );

        principiosModel.add(
          Principio(
            id: priNombre,
            dimensionId: dimNombre,
            nombre: priNombre,
            promedioGeneral: promedioPri,
            comportamientos: compsModel,
          ),
        );

        if (promedioPri > 0) {
          sumaGeneralDim += promedioPri;
          conteoGeneralDim++;
        }
      });

      final double promedioDim =
          (conteoGeneralDim > 0) ? (sumaGeneralDim / conteoGeneralDim) : 0.0;

      dimsModel.add(
        Dimension(
          id: dimNombre,
          nombre: dimNombre,
          promedioGeneral: promedioDim,
          principios: principiosModel,
        ),
      );
    });

    return dimsModel;
  }

  /// Todos los comportamientos de las dimensiones.
  static List<Comportamiento> comportamientosDe(List<Dimension> dimensiones) =>
      dimensiones
          .expand((d) => d.principios)
          .expand((p) => p.comportamientos)
          .toList();

  /// Promedio por cargo ('ejecutivo'|'gerente'|'miembro') de cada principio,
  /// tomando todas las calificaciones > 0 de [raw].
  static Map<String, Map<String, double>> promediosPorCargoPrincipio(
    List<Dimension> dimensiones,
    List<Map<String, dynamic>> raw,
  ) {
    final Map<String, Map<String, double>> promediosPorPrincipio = {};

    for (final dim in dimensiones) {
      for (final pri in dim.principios) {
        promediosPorPrincipio[pri.nombre] = {
          'ejecutivo': 0.0,
          'gerente': 0.0,
          'miembro': 0.0,
        };
      }
    }

    final Map<String, Map<String, double>> sumas = {};
    final Map<String, Map<String, int>> conteos = {};

    for (final principio in promediosPorPrincipio.keys) {
      sumas[principio] = {'ejecutivo': 0.0, 'gerente': 0.0, 'miembro': 0.0};
      conteos[principio] = {'ejecutivo': 0, 'gerente': 0, 'miembro': 0};
    }

    for (final row in raw) {
      final principio = row['principio'] as String?;
      if (principio == null || !sumas.containsKey(principio)) continue;

      final valor = (row['valor'] as num?)?.toDouble() ?? 0.0;
      final nivel = Nivel.desdeCargo((row['cargo_raw'] as String?) ?? '');

      if (valor > 0 && nivel != null) {
        final k = nivel.minuscula;
        sumas[principio]![k] = sumas[principio]![k]! + valor;
        conteos[principio]![k] = conteos[principio]![k]! + 1;
      }
    }

    for (final principio in promediosPorPrincipio.keys) {
      for (final cargo in ['ejecutivo', 'gerente', 'miembro']) {
        final suma = sumas[principio]![cargo]!;
        final conteo = conteos[principio]![cargo]!;
        promediosPorPrincipio[principio]![cargo] =
            (conteo > 0) ? (suma / conteo) : 0.0;
      }
    }

    return promediosPorPrincipio;
  }

  /// Promedio general por dimensión para el gráfico de anillos.
  static Map<String, double> datosMultiring(List<Dimension> dimensiones) {
    final Map<String, double> data = {};
    for (final dim in dimensiones) {
      final nombre = ShingoCatalogo.porId(dim.id)?.nombre ?? dim.nombre;
      data[nombre] = dim.promedioGeneral;
    }
    return data;
  }

  /// Puntos (promedio por cargo de cada principio) del gráfico
  /// principio-rol. [principios] define el orden del eje Y.
  static List<PuntoPrincipioRol> puntosPrincipioRol(
    List<Dimension> dimensiones,
    List<Map<String, dynamic>> raw, {
    List<String> principios = ShingoCatalogo.principios,
  }) {
    final promediosPorCargo = promediosPorCargoPrincipio(dimensiones, raw);
    final List<PuntoPrincipioRol> list = [];

    final Map<String, int> canonIndex = {};
    for (int i = 0; i < principios.length; i++) {
      final key = normalizarParaComparar(principios[i]);
      if (key.isNotEmpty) canonIndex[key] = i;
    }

    for (final principio in promediosPorCargo.keys) {
      final norm = normalizarParaComparar(principio);
      int? yRawIndex;

      if (norm.isNotEmpty && canonIndex.containsKey(norm)) {
        yRawIndex = canonIndex[norm];
      } else if (norm.isNotEmpty) {
        final match = canonIndex.keys.firstWhere(
          (k) => k.contains(norm) || norm.contains(k),
          orElse: () => '',
        );
        if (match.isNotEmpty) yRawIndex = canonIndex[match];
      }

      if (yRawIndex == null) {
        dev.log(
          '⚠️ Principio "$principio" no encontrado en el catálogo.',
          name: 'ScoringService',
        );
        continue;
      }

      final double yIndex = (yRawIndex + 1).toDouble();
      for (final nivel in Nivel.values) {
        final prom = promediosPorCargo[principio]![nivel.minuscula]!;
        if (prom > 0) {
          list.add(
            PuntoPrincipioRol(x: prom.clamp(0.0, 5.0), y: yIndex, nivel: nivel),
          );
        }
      }
    }

    return list;
  }

  /// Promedio por cargo (E, G, M) de cada comportamiento de [labels].
  static Map<String, List<double>> datosBarrasAgrupadas(
    List<Dimension> dimensiones, {
    List<String> labels = ShingoCatalogo.comportamientos,
  }) {
    final Map<String, List<double>> data = {};
    final comps = comportamientosDe(dimensiones);

    final Map<String, Comportamiento> compsByNorm = {};
    for (final c in comps) {
      final key = normalizarParaComparar(c.nombre);
      if (key.isNotEmpty) compsByNorm[key] = c;
    }

    final Set<String> normalizedChartLabels =
        labels
            .map((l) => normalizarParaComparar(l))
            .where((s) => s.isNotEmpty)
            .toSet();

    for (final label in labels) {
      final normLabel = normalizarParaComparar(label);
      Comportamiento? matched;
      if (normLabel.isNotEmpty && compsByNorm.containsKey(normLabel)) {
        matched = compsByNorm[normLabel];
      } else if (normLabel.isNotEmpty) {
        final candidates =
            compsByNorm.keys
                .where((k) => k.contains(normLabel) || normLabel.contains(k))
                .toList();
        if (candidates.isNotEmpty) {
          // Si otra etiqueta del gráfico coincide exactamente con un
          // candidato, no se le asigna a esta (evita que 'Valor' tome los
          // datos de 'Valorar').
          final filtered =
              candidates.where((c) {
                if (c != normLabel && normalizedChartLabels.contains(c)) {
                  return false;
                }
                return true;
              }).toList();

          if (filtered.isNotEmpty) {
            filtered.sort((a, b) {
              final da = (a.length - normLabel.length).abs();
              final db = (b.length - normLabel.length).abs();
              return da.compareTo(db);
            });
            matched = compsByNorm[filtered.first];
          }
        }
      }

      if (matched != null) {
        data[label] = [
          matched.promedioEjecutivo.clamp(0.0, 5.0),
          matched.promedioGerente.clamp(0.0, 5.0),
          matched.promedioMiembro.clamp(0.0, 5.0),
        ];
      } else {
        data[label] = [0.0, 0.0, 0.0];
        dev.log(
          '⚠️ GroupedBar: no se encontró comportamiento para etiqueta "$label"',
          name: 'ScoringService',
        );
      }
    }

    return data;
  }

  /// Promedio de calificación por sistema y nivel ('E'|'G'|'M').
  static Map<String, Map<String, double>> datosBarrasSistemas(
    List<Map<String, dynamic>> raw, {
    List<String> sistemasOrdenados = ShingoCatalogo.sistemas,
  }) {
    final Map<String, Map<String, double>> sumasPorSistemaNivel = {};
    final Map<String, Map<String, int>> conteosPorSistemaNivel = {};

    for (final sistemaNombre in sistemasOrdenados) {
      sumasPorSistemaNivel[sistemaNombre] = {'E': 0.0, 'G': 0.0, 'M': 0.0};
      conteosPorSistemaNivel[sistemaNombre] = {'E': 0, 'G': 0, 'M': 0};
    }

    final Map<String, String> canonicalMap = {};
    for (final sys in sistemasOrdenados) {
      canonicalMap[normalizarParaComparar(sys)] = sys;
    }

    for (final row in raw) {
      String? nivelKey;
      if (row.containsKey('cargo_raw') && row['cargo_raw'] != null) {
        nivelKey = Nivel.desdeCargo(row['cargo_raw'].toString())?.clave;
      } else if (row.containsKey('nivel') && row['nivel'] != null) {
        nivelKey = Nivel.desdeClave(row['nivel'].toString().toUpperCase())?.clave;
      }

      if (nivelKey == null) continue;

      final double valorCalificacion =
          (row['valor'] as num?)?.toDouble() ?? 0.0;

      final listaSistemasEnFila = parseSistemas(row['sistemas']);

      // Evitar doble conteo por fila
      final seenThisRow = <String>{};

      for (final rawSistema in listaSistemasEnFila) {
        final key = normalizarParaComparar(rawSistema);
        String? sistemaCanon = canonicalMap[key];

        if (sistemaCanon == null && key.isNotEmpty) {
          final match = canonicalMap.keys.firstWhere(
            (k) => k.contains(key) || key.contains(k),
            orElse: () => '',
          );
          if (match.isNotEmpty) sistemaCanon = canonicalMap[match];
        }

        if (sistemaCanon != null) {
          if (seenThisRow.contains(sistemaCanon)) continue;
          if (valorCalificacion > 0) {
            sumasPorSistemaNivel[sistemaCanon]![nivelKey] =
                (sumasPorSistemaNivel[sistemaCanon]![nivelKey] ?? 0.0) +
                valorCalificacion;
            conteosPorSistemaNivel[sistemaCanon]![nivelKey] =
                (conteosPorSistemaNivel[sistemaCanon]![nivelKey] ?? 0) + 1;
          }
          seenThisRow.add(sistemaCanon);
        } else {
          dev.log(
            '⚠️ Sistema no mapeado: "$rawSistema" (normalizado: "$key")',
            name: 'ScoringService',
          );
        }
      }
    }

    final Map<String, Map<String, double>> promediosData = {};
    for (final sistemaNombre in sistemasOrdenados) {
      promediosData[sistemaNombre] = {'E': 0.0, 'G': 0.0, 'M': 0.0};
      for (final nivelKey in ['E', 'G', 'M']) {
        final double suma = sumasPorSistemaNivel[sistemaNombre]![nivelKey]!;
        final int conteo = conteosPorSistemaNivel[sistemaNombre]![nivelKey]!;
        promediosData[sistemaNombre]![nivelKey] =
            conteo > 0 ? suma / conteo : 0.0;
      }
    }
    return promediosData;
  }
}
