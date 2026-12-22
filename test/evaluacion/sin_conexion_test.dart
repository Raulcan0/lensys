import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/data/asociado_repository.dart';
import 'package:lensys/evaluacion/data/cache_local.dart';
import 'package:lensys/evaluacion/data/calificacion_repository.dart';
import 'package:lensys/evaluacion/data/cola_sincronizacion.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/domain/models/calificacion.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Puerto local que rechaza la conexión: simula estar sin internet.
SupabaseClient _sinInternet() => SupabaseClient('http://127.0.0.1:1', 'clave');

Calificacion _cal(String id, {int puntaje = 3}) => Calificacion(
  id: id,
  idAsociado: 'a1',
  idEmpresa: 'e1',
  idDimension: 1,
  comportamiento: 'Soporte',
  principioNombre: 'Respetar A Cada Individuo',
  puntaje: puntaje,
  fechaEvaluacion: DateTime(2026, 12, 21),
  observaciones: 'obs',
  sistemas: const ['Medición'],
  cargo: 'Gerente',
);

void main() {
  late ColaSincronizacion cola;
  late CalificacionRepository calificaciones;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cola = ColaSincronizacion();
    calificaciones = CalificacionRepository(client: _sinInternet(), cola: cola);
  });

  test(
    'sin conexión la calificación queda en la cola y se puede leer',
    () async {
      expect(await calificaciones.guardar(_cal('c1')), isFalse);
      expect(await cola.total(), 1);

      final leidas = await calificaciones.getCalificacionesPorAsociado('a1');
      expect(leidas.single.id, 'c1');
      expect(
        await calificaciones.getCalificacionExistente(
          idAsociado: 'a1',
          idEmpresa: 'e1',
          idDimension: 1,
          comportamiento: 'Soporte',
        ),
        isNotNull,
      );
      expect(await calificaciones.contar(empresaId: 'e1', dimensionId: '1'), 1);
      expect(
        (await calificaciones.obtenerFilasPorEmpresa('e1')).single['id'],
        'c1',
      );
    },
  );

  test('editar una calificación pendiente la reemplaza (no duplica)', () async {
    await calificaciones.guardar(_cal('c1', puntaje: 2));
    await calificaciones.guardar(_cal('c1', puntaje: 5));
    expect(await cola.total(), 1);
    final c = (await calificaciones.getCalificacionesPorAsociado('a1')).single;
    expect(c.puntaje, 5);
  });

  test('sin conexión se usa la copia de lo descargado antes', () async {
    await CacheLocal().guardarLista('calificaciones_empresa_e1', [
      _cal('remota', puntaje: 4).toMap(),
    ]);
    // El asociado nunca se abrió con conexión: se toma de la copia de la empresa.
    final leidas = await calificaciones.getCalificacionesPorAsociado('a1');
    expect(leidas.map((c) => c.id), ['remota']);

    await calificaciones.guardar(_cal('nueva'));
    expect(
      (await calificaciones.obtenerFilasPorEmpresa('e1')).map((f) => f['id']),
      ['remota', 'nueva'],
    );
  });

  test('sincronizar sin conexión no pierde nada', () async {
    await calificaciones.guardar(_cal('c1'));
    expect(await calificaciones.subirPendientes(), 0);
    expect(await cola.total(), 1);
  });

  test('asociado creado sin conexión aparece en la lista', () async {
    final asociados = AsociadoRepository(
      client: _sinInternet(),
      cola: cola,
      calificaciones: calificaciones,
    );
    final enServidor = await asociados.crearAsociado(
      id: 'a9',
      nombre: 'Ana',
      puesto: 'Supervisora',
      cargo: 'GERENTE',
      empresaId: 'e1',
      dimensionId: '1',
      antiguedad: 3,
    );
    expect(enServidor, isFalse);
    final lista = await asociados.getAsociadosPorEmpresa('e1');
    expect(lista.single.nombre, 'Ana');
    expect(await asociados.subirPendientes(), 0);
    expect(await cola.total(), 1);
  });

  test('clasificación de errores de conexión', () {
    expect(
      esErrorDeConexion(
        const StorageException('x', statusCode: 'SocketException'),
      ),
      isTrue,
    );
    expect(
      esErrorDeConexion(const StorageException('x', statusCode: '403')),
      isFalse,
    );
    expect(
      esErrorDeConexion(
        const PostgrestException(message: 'permiso', code: '42501'),
      ),
      isFalse,
    );
  });
}
