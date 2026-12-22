# Asistente de evaluación (Supabase Edge Function)

Analiza las calificaciones capturadas en la app contra el prediagnóstico de la empresa y le sugiere al consultor qué observar, dónde más evaluar y a quién más entrevistar. Usa Claude (`claude-haiku-5-5`). La clave de la API vive solo en el servidor; la app nunca la ve.

## Puesta en marcha

1. Instala la CLI de Supabase y enlaza el proyecto:
   ```
   supabase login
   supabase link --project-ref <ref-del-proyecto>
   ```
2. Crea una clave de API en la Console de Anthropic (platform.claude.com) y guárdala como secreto de la función:
   ```
   supabase secrets set ANTHROPIC_API_KEY=<tu-clave>
   ```
3. Publica la función:
   ```
   supabase functions deploy asistente-evaluacion
   ```
4. Sube el prediagnóstico de cada empresa al bucket `reportes` con la ruta `preassessment/<empresaId>.json`, donde `<empresaId>` es el id de la empresa en Supabase. Los JSON se generan con `build_preassessment_json.py`:
   - San Fernando (simulado): `C:\proyectos\SanFernando\Prediagnostico_Shingo_SanFernando\Datos\Preassessment_SanFernando.json`
   - MPT: `C:\proyectos\MPT\Prediagnostico_Shingo_MPT\Datos\Preassessment_MPT.json`

Sin prediagnóstico la función responde que no lo encuentra.

5. Crea la tabla donde se guardan los análisis (una sola vez). En el panel de Supabase, abre SQL Editor y ejecuta el contenido de `supabase/migrations/20261221000000_asistente_ia.sql`. Crea las tablas nuevas `asistente_sugerencias`, `asistente_guias` y `hallazgos_evaluacion`, y no modifica nada existente.

## Análisis automático al guardar

Cada vez que el consultor guarda una calificación, la app llama a la función con `modo: "analisis"`. La función calcula el estado de la evaluación, lee las últimas 3 sugerencias de la empresa y pide a Claude de 3 a 5 prioridades con su motivo (sin evidencia de implementación, falta información, datos que no coinciden o falta evaluar), el lugar, qué preguntar u observar y la referencia a hallazgos o preguntas de la guía. Guarda el resultado en `asistente_sugerencias` para no repetirse y para que todos los consultores vean las mismas prioridades.

## Qué recibe y qué hace

La app envía la empresa, la pantalla abierta (comportamiento, cargo, calificación propuesta y observación), las calificaciones que ya tiene en memoria (sin nombres de personas) y la conversación.

La función calcula con código, no con la IA: la cobertura por rol, el promedio y la dispersión de cada comportamiento por rol, la diferencia en puntos contra el estimado documental, los pendientes con más puntos en juego y el puntaje proyectado. Claude recibe ese estado y el prediagnóstico (en caché por empresa) y responde con sugerencias. Nunca cambia calificaciones.

Escala en sitio: 0-5 → 0%, 10%, 30%, 50%, 70%, 90%.
