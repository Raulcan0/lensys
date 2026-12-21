import 'package:flutter/material.dart';
import 'package:lensys/lmes/models/empresa.dart';
import 'package:lensys/lmes/services/calculadorlmes.dart';
import 'package:lensys/lmes/screens/menuevaluacion.dart';
import 'package:uuid/uuid.dart';

class EmpresasScreen extends StatefulWidget {
  const EmpresasScreen({super.key});

  @override
  State<EmpresasScreen> createState() => _EmpresasScreenState();
}

class _EmpresasScreenState extends State<EmpresasScreen> {
  final LmesCrudService _crudService = LmesCrudService();
  final List<Empresa> _empresas = [];
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarEmpresas();
  }

  Future<void> _cargarEmpresas() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final empresas = await _crudService.getEmpresas();
      if (!mounted) return;

      setState(() {
        _empresas
          ..clear()
          ..addAll(empresas);
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.toString();
      });
    }
  }

  void _abrirMenuNuevaEvaluacion(Empresa empresa) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MenuNuevaEvaluacionScreen(empresa: empresa),
      ),
    );
  }

  Future<void> _mostrarFormularioEmpresa() async {
    final nombreController = TextEditingController();
    final empleadosController = TextEditingController();

    final resultado = await showDialog<Empresa>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Nueva empresa'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nombreController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nombre de la empresa',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 13),
              TextField(
                controller: empleadosController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Total empleados',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final nombre = nombreController.text.trim();
                final empleados =
                    int.tryParse(empleadosController.text.trim()) ?? 0;

                Navigator.of(context).pop(
                  Empresa(
                    id: const Uuid().v4(),
                    nombre: nombre.isEmpty ? 'Empresa sin nombre' : nombre,
                    totalEmpleados: empleados,
                  ),
                );
              },
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );

    nombreController.dispose();
    empleadosController.dispose();

    if (resultado != null) {
      try {
        await _crudService.crearEmpresa(
          resultado.nombre,
          resultado.totalEmpleados,
        );
        await _cargarEmpresas();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo guardar la empresa: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        centerTitle: true,
        title: const Text('Empresas'),
      ),
      body: RefreshIndicator(
        onRefresh: _cargarEmpresas,
        child:
            _cargando
                ?  ListView(
                  children: [
                    const SizedBox(height: 220),
                    const Center(child: CircularProgressIndicator()),
                  ],
                )
                : _error != null
                ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      'No se pudieron cargar las empresas.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: ElevatedButton(
                        onPressed: _cargarEmpresas,
                        child: const Text('Reintentar'),
                      ),
                    ),
                  ],
                )
                : _empresas.isEmpty
                ?  ListView(
                  children: [
                    const SizedBox(height: 220),
                    const Center(child: Text('Aun no hay empresas registradas.')),
                  ],
                )
                : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _empresas.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final empresa = _empresas[index];
                    return Card(
                      elevation: 1,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        title: Text(empresa.nombre),
                        subtitle: Text(
                          'Total empleados: ${empresa.totalEmpleados}',
                          style: const TextStyle(fontSize: 16),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => _abrirMenuNuevaEvaluacion(empresa),
                      ),
                    );
                  },
                ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _mostrarFormularioEmpresa,
        tooltip: 'Agregar empresa',
        child: const Icon(Icons.add_business),
      ),
    );
  }
}
