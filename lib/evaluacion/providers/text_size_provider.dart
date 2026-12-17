import 'package:flutter_riverpod/legacy.dart';

/// Provider que maneja el tamaño de texto global (en puntos)
final textSizeProvider = StateProvider<double>((ref) => 14.0);
