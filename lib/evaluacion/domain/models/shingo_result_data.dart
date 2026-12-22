import 'dart:io';

/// Hoja de la evaluación de resultados Shingo (una categoría o subcategoría).
class ShingoResultData {
  Map<String, String> campos;
  File? imagen;
  int calificacion;
  Map<String, ShingoResultData> subcategorias;

  ShingoResultData({
    Map<String, String>? campos,
    this.imagen,
    int? calificacion,
    Map<String, ShingoResultData>? subcategorias,
  }) : campos =
           campos ??
           {
             'Cómo se calcula': '',
             'Cómo se mide': '',
             '¿Por qué es importante?': '',
             'Sistemas usados para mejorar': '',
             'Explicación de desviaciones': '',
             'Cambios en 3 años': '',
             'Cómo se definen metas': '',
           },
       calificacion = calificacion ?? 0,
       subcategorias = subcategorias ?? {};

  Map<String, dynamic> toJson() => {
    'campos': campos,
    'imagen': imagen?.path,
    'calificacion': calificacion,
    'subcategorias': subcategorias.map((k, v) => MapEntry(k, v.toJson())),
  };

  factory ShingoResultData.fromJson(Map<String, dynamic> json) =>
      ShingoResultData(
        campos: Map<String, String>.from(json['campos'] ?? {}),
        imagen: json['imagen'] != null ? File(json['imagen']) : null,
        calificacion: json['calificacion'] ?? 0,
        subcategorias:
            (json['subcategorias'] != null)
                ? Map<String, ShingoResultData>.from(
                  (json['subcategorias'] as Map).map(
                    (k, v) => MapEntry(
                      k,
                      ShingoResultData.fromJson(
                        Map<String, dynamic>.from(v as Map),
                      ),
                    ),
                  ),
                )
                : {},
      );
}
