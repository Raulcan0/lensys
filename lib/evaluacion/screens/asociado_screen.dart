import 'package:lensys/evaluacion/services/supabase_service.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/asociado.dart';
import '../models/empresa.dart';
import 'principios_screen.dart';
import '../widgets/drawer_lensys.dart';
import 'package:lensys/evaluacion/widgets/chat_screen.dart';
import 'package:google_fonts/google_fonts.dart';

class AsociadoScreen extends StatefulWidget {
  final Empresa empresa;
  final String dimensionId;
  final String nombreDimension;
  final String evaluacionId;

  const AsociadoScreen({
    super.key,
    required this.empresa,
    required this.dimensionId,
    required this.evaluacionId,
    required this.nombreDimension,
  });

  @override
  State<AsociadoScreen> createState() => _AsociadoScreenState();
}

class _AsociadoScreenState extends State<AsociadoScreen>
    with SingleTickerProviderStateMixin {
  final supabase = Supabase.instance.client;
  final SupabaseService _supabaseService = SupabaseService();
  final Map<String, double> progresoAsociado = {};
  final GlobalKey<ScaffoldState> _scaffoldKeyAsociado =
      GlobalKey<ScaffoldState>();

  List<Asociado> ejecutivos = [];
  List<Asociado> gerentes = [];
  List<Asociado> miembros = [];

  TabController? _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _cargarAsociados();
  }

  Future<void> _cargarAsociados() async {
    try {
      final asociadosCargados = await _supabaseService.getAsociadosPorEmpresa(
        widget.empresa.id,
      );

      // Obtiene el progreso en paralelo
      final futures =
          asociadosCargados
              .map(
                (asociado) => _supabaseService.obtenerProgresoAsociado(
                  evaluacionId: widget.empresa.id,
                  asociadoId: asociado.id,
                  dimensionId: widget.dimensionId,
                ),
              )
              .toList();
      final progresos = await Future.wait(futures);

      progresoAsociado.clear();
      for (int i = 0; i < asociadosCargados.length; i++) {
        progresoAsociado[asociadosCargados[i].id] = progresos[i];
      }

      // Normalizamos cargo a mayúsculas para robustez
      ejecutivos =
          asociadosCargados
              .where((a) => a.cargo.toString().toUpperCase() == 'EJECUTIVO')
              .toList();
      gerentes =
          asociadosCargados
              .where((a) => a.cargo.toString().toUpperCase() == 'GERENTE')
              .toList();
      miembros =
          asociadosCargados
              .where(
                (a) =>
                    a.cargo.toString().toUpperCase() == 'MIEMBRO' ||
                    a.cargo.toString().toUpperCase() == 'MIEMBRO DE EQUIPO',
              )
              .toList();

      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      _mostrarAlerta('Error', 'Error al cargar asociados: $e');
    }
  }

  void _mostrarAlerta(String titulo, String mensaje) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder:
          (_) => AlertDialog(
            title: Text(titulo, style: GoogleFonts.roboto()),
            content: Text(mensaje, style: GoogleFonts.roboto()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Aceptar', style: GoogleFonts.roboto()),
              ),
            ],
          ),
    );
  }

  Future<void> _mostrarDialogoAgregarAsociado() async {
    final nombreController = TextEditingController();
    final antiguedadController = TextEditingController();
    final puestoController = TextEditingController();
    String cargoSeleccionado = 'Ejecutivo';

    showDialog(
      context: context,
      builder:
          (_) => AlertDialog(
            title: Text(
              'Nuevo Asociado',
              style: GoogleFonts.roboto(fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nombreController,
                    decoration: InputDecoration(
                      labelText: 'Nombre',
                      labelStyle: GoogleFonts.roboto(),
                      border: const OutlineInputBorder(),
                    ),
                    style: GoogleFonts.roboto(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: puestoController,
                    decoration: InputDecoration(
                      labelText: 'Puesto (ej. Gerente de Logística)',
                      labelStyle: GoogleFonts.roboto(),
                      border: const OutlineInputBorder(),
                    ),
                    style: GoogleFonts.roboto(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: antiguedadController,
                    decoration: InputDecoration(
                      labelText: 'Antigüedad (años)',
                      labelStyle: GoogleFonts.roboto(),
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    style: GoogleFonts.roboto(),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: cargoSeleccionado,
                    items:
                        ['Ejecutivo', 'Gerente', 'Miembro'].map((nivel) {
                          return DropdownMenuItem<String>(
                            value: nivel,
                            child: Text(nivel, style: GoogleFonts.roboto()),
                          );
                        }).toList(),
                    onChanged: (value) {
                      cargoSeleccionado = value!;
                    },
                    decoration: InputDecoration(
                      labelText: 'Nivel',
                      labelStyle: GoogleFonts.roboto(),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancelar', style: GoogleFonts.roboto()),
              ),
              ElevatedButton(
                onPressed: () async {
                  final nombre = nombreController.text.trim();
                  final puesto = puestoController.text.trim();
                  final antiguedadTexto = antiguedadController.text.trim();
                  final antiguedad = int.tryParse(antiguedadTexto);

                  if (nombre.isEmpty || puesto.isEmpty || antiguedad == null) {
                    _mostrarAlerta(
                      'Error',
                      'Completa todos los campos correctamente.',
                    );
                    return;
                  }

                  final nuevoId = const Uuid().v4();
                  final cargoUpper = cargoSeleccionado.toUpperCase();

                  final nuevo = Asociado(
                    id: nuevoId,
                    nombre: nombre,
                    cargo: cargoUpper, // 🔹 siempre en mayúsculas
                    empresaId: widget.empresa.id,
                    empleadosAsociados: [],
                    progresoDimensiones: {},
                    comportamientosEvaluados: {},
                    antiguedad: antiguedad,
                    puesto: puesto,
                  );

                  try {
                    await supabase.from('asociados').insert({
                      'id': nuevoId,
                      'nombre': nombre,
                      'puesto': puesto,
                      'cargo': cargoUpper, // 🔹 mayúsculas
                      'empresa_id': widget.empresa.id,
                      'dimension_id': widget.dimensionId,
                      'antiguedad': antiguedad,
                    });

                    if (!mounted) return;
                    setState(() {
                      switch (cargoUpper) {
                        case 'EJECUTIVO':
                          ejecutivos.add(nuevo);
                          _tabController?.index = 0;
                          break;
                        case 'GERENTE':
                          gerentes.add(nuevo);
                          _tabController?.index = 1;
                          break;
                        case 'MIEMBRO':
                        case 'MIEMBRO DE EQUIPO':
                          miembros.add(nuevo);
                          _tabController?.index = 2;
                          break;
                      }
                      progresoAsociado[nuevoId] = 0.0;
                    });

                    if (mounted) Navigator.pop(context);
                    _mostrarAlerta('Éxito', 'Asociado agregado exitosamente.');
                  } catch (e) {
                    if (mounted) Navigator.pop(context);
                    _mostrarAlerta('Error', 'Error al guardar asociado: $e');
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003056),
                  foregroundColor: Colors.white,
                ),
                child: Text('Asociar empleado', style: GoogleFonts.roboto()),
              ),
            ],
          ),
    );
  }

  Widget _buildLista(List<Asociado> lista) {
    return lista.isEmpty
        ? const Center(child: Text('SIN ASOCIADOS'))
        : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: ListView.builder(
            itemCount: lista.length,
            itemBuilder: (context, index) {
              final asociado = lista[index];
              final progreso = progresoAsociado[asociado.id] ?? 0.0;
              return Card(
                child: ListTile(
                  leading: Icon(
                    Icons.person_outline,
                    color:
                        Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : const Color(0xFF003056),
                  ),
                  title: Text(asociado.nombre, style: GoogleFonts.roboto()),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nivel: ${asociado.cargo.toUpperCase()}',
                        style: GoogleFonts.roboto(),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text('Progreso:', style: GoogleFonts.roboto()),
                          const SizedBox(width: 8),
                          Text(
                            '${(progreso * 100).toStringAsFixed(1)}%',
                            style: GoogleFonts.roboto(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: progreso,
                        color: Colors.green,
                        backgroundColor: Colors.grey[300],
                      ),
                      // El ID está oculto visualmente
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => PrincipiosScreen(
                              empresa: widget.empresa,
                              asociado: asociado,
                              dimensionId: widget.dimensionId,
                              evaluacionId: widget.evaluacionId,
                            ),
                      ),
                    ).then((_) => _cargarAsociados());
                  },
                ),
              );
            },
          ),
        );
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKeyAsociado,
      drawer: SizedBox(width: 300, child: const ChatWidgetDrawer()),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003056),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Center(
          child: Text(
            '${widget.nombreDimension}-${widget.empresa.nombre}',
            style: GoogleFonts.roboto(color: Colors.white),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu, color: Colors.white),
            onPressed: () => _scaffoldKeyAsociado.currentState?.openEndDrawer(),
          ),
                      const SizedBox(height: 20),
                      
        ],
        bottom: TabBar(
          controller: _tabController!,
          indicatorColor: Colors.grey.shade300,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.grey.shade300,
          labelStyle: GoogleFonts.roboto(fontWeight: FontWeight.w500),
          unselectedLabelStyle: GoogleFonts.roboto(),
          tabs: const [
            Tab(text: 'EJECUTIVOS'),
            Tab(text: 'GERENTES'),
            Tab(text: 'MIEMBROS DE EQUIPO'),
          ],
        ),
      ),
      endDrawer: const DrawerLensys(),
      body: Padding(
        padding: const EdgeInsets.only(top: 15.0),
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildLista(ejecutivos),
            _buildLista(gerentes),
            _buildLista(miembros),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await _mostrarDialogoAgregarAsociado();
          await _cargarAsociados();
        },
        backgroundColor: const Color(0xFF003056),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
        elevation: 8,
        child: const Icon(
          FluentIcons.people_add_16_regular,
          size: 25,
          color: Colors.white,
        ),
      ),
    );
  }
}
