class RespuestaLmes {
  final String evaluacionId;
  final int preguntaId;
  final String letra;
  final int valor;

  RespuestaLmes({
    required this.evaluacionId,
    required this.preguntaId,
    required this.letra,
    required this.valor,
  });

  Map<String, dynamic> toMap() => {
    'evaluacion_id': evaluacionId,
    'pregunta_id': preguntaId,
    'letra': letra,
    'valor': valor,
  };

  factory RespuestaLmes.fromMap(Map<String, dynamic> map) {
    return RespuestaLmes(
      evaluacionId: map['evaluacion_id'],
      preguntaId: map['pregunta_id'],
      letra: map['letra'],
      valor: map['valor'],
    );
  }
}
