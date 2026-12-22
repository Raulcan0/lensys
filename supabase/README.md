# IA de la evaluación Shingo (Supabase)

Dos funciones:

- `prediagnostico-ia`: lee los documentos que entrega la empresa (PDF, Word, PowerPoint, Excel, imágenes) y arma el prereporte con el método Shingo. Corre en segundo plano y deja el resultado en la tabla `prediagnosticos` y en `documentos_evaluacion/preassessment/<empresaId>.json`.
- `asistente-evaluacion`: en cada comportamiento le dice al consultor qué preguntar, qué pedir y qué escuchar; analiza sus notas, sugiere la calificación y guarda los hallazgos; al guardar dice qué sigue.

Las dos usan Claude Haiku 5.5 (el modelo más económico). La clave de la API vive solo en el servidor.

## Puesta en marcha (una sola vez)

1. En la carpeta de la app:
   ```
   supabase login
   supabase link --project-ref hdwbaswbinbjbnziwsyu
   ```
2. Guarda la clave de Anthropic (platform.claude.com → API Keys):
   ```
   supabase secrets set ANTHROPIC_API_KEY=<tu-clave>
   ```
3. En el panel de Supabase → SQL Editor, ejecuta `supabase/migrations/20261221000000_asistente_ia.sql`. Crea el bucket privado `documentos_evaluacion` y las tablas `prediagnosticos`, `asistente_guias`, `asistente_sugerencias` y `hallazgos_evaluacion`. No modifica nada existente.
4. Publica las funciones:
   ```
   supabase functions deploy prediagnostico-ia
   supabase functions deploy asistente-evaluacion
   ```

## Uso

1. Crear la empresa en la app: se abre "Documentos". Sube lo que entregó la empresa y toca "Analizar con IA" (tarda unos minutos).
2. "Ver prereporte": pre-score, madurez por dimensión y rol, muestra a entrevistar, hallazgos, gaps y medidas faltantes.
3. Dar de alta a los asociados y evaluar: en cada comportamiento el asistente guía al consultor. El prereporte se va completando con las calificaciones y los hallazgos del diagnóstico.

Costo aproximado (estimado) con Haiku 5.5: menos de 0.50 USD por empresa en el análisis de documentos y alrededor de 1 USD por una evaluación de 84 comportamientos.
