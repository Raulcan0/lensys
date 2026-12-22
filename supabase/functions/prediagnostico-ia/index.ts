// Prediagnóstico Shingo con IA a partir de los documentos que entrega la empresa.
//
// La app sube los documentos a Storage (bucket privado `documentos_evaluacion`, carpeta
// `documentos/<empresaId>/`) y llama a esta función. La función:
//   1. Lee cada documento (PDF, Word, PowerPoint, Excel, imágenes, texto).
//   2. Pide a Claude, en 3 partes en paralelo, que extraiga los hechos con el
//      método Lensys/Shingo (sistemas, comportamientos declarados con su
//      semáforo, indicadores, hallazgos, gaps y guía para el diagnóstico).
//   3. Calcula el pre-score con código (la misma regla del método, no la IA).
//   4. Guarda el prereporte en la tabla `prediagnosticos` y en
//      `documentos_evaluacion/preassessment/<empresaId>.json`, que usa el asistente.
//
// El trabajo pesado corre en segundo plano: la función responde de inmediato
// y la app consulta el avance en la tabla `prediagnosticos`.
//
// Secretos: ANTHROPIC_API_KEY. SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY los
// inyecta Supabase.
import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient } from "npm:@supabase/supabase-js@2";
import { strFromU8, unzipSync } from "npm:fflate@0.8.2";
import * as XLSX from "npm:xlsx@0.18.5";

const MODELO = "claude-haiku-5-5";
// Bucket privado: los documentos de la empresa son confidenciales.
const BUCKET = "documentos_evaluacion";
const MAX_IMAGENES = 15; // por documento
const MAX_BYTES_IMAGEN = 3_500_000;
const MAX_BYTES_PDF = 15_000_000;
const MAX_CARACTERES_TEXTO = 300_000; // por documento

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const anthropic = new Anthropic();
const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

// ================================================================ Modelo Shingo (fijo)
const DIMENSIONES = {
  D1: { nombre: "Habilitadores culturales", puntos: 250, pesos: { ejecutivos: 0.35, gerentes: 0.40, miembros: 0.25 } },
  D2: { nombre: "Mejora continua", puntos: 350, pesos: { ejecutivos: 0.33, gerentes: 0.33, miembros: 0.34 } },
  D3: { nombre: "Alineación empresarial", puntos: 200, pesos: { ejecutivos: 0.40, gerentes: 0.35, miembros: 0.25 } },
} as const;
type DimId = keyof typeof DIMENSIONES;
const ROLES = ["ejecutivos", "gerentes", "miembros"] as const;
type Rol = (typeof ROLES)[number];

const PRINCIPIOS: Record<string, [string, DimId]> = {
  P01: ["Respetar a cada individuo", "D1"], P02: ["Liderar con humildad", "D1"],
  P03: ["Buscar la perfección", "D2"], P04: ["Abrazar el pensamiento científico", "D2"],
  P05: ["Enfocarse en el proceso", "D2"], P06: ["Asegurar la calidad en la fuente", "D2"],
  P07: ["Mejorar el flujo y jalón de valor", "D2"], P08: ["Pensar sistémicamente", "D3"],
  P09: ["Crear constancia de propósito", "D3"], P10: ["Crear valor para el cliente", "D3"],
};

// id, nombre en la app, principio, definición corta
const BENCHMARKS: [number, string, string, string][] = [
  [1, "Soporte", "P01", "La organización invierte en que cada persona crezca y desarrolle su potencial."],
  [2, "Reconocimiento", "P01", "Se agradece y reconoce a tiempo el aporte de cada persona."],
  [3, "Comunidad", "P01", "Lugar de trabajo física y emocionalmente seguro, y cuidado del entorno y del medio ambiente."],
  [4, "Liderazgo de Servidor", "P02", "El líder pone primero las necesidades de su equipo y lo apoya para que tenga éxito."],
  [5, "Valorar", "P02", "Admitir errores y debilidades propias y aprender de los demás sin miedo."],
  [6, "Empoderar", "P02", "Delegar decisiones al nivel adecuado y confiar en quien hace el trabajo."],
  [7, "Mentalidad", "P03", "Cuestionar el 'siempre se ha hecho así' y seguir mejorando lo ya mejorado."],
  [8, "Estructura", "P03", "Mejorar con un método (PDCA, A3, Kaizen), no de forma improvisada."],
  [9, "Reflexionar", "P04", "Decidir después de analizar a fondo el problema y aprender de lo ocurrido."],
  [10, "Análisis", "P04", "Probar ideas y decidir con datos y hechos, no con opiniones."],
  [11, "Colaborar", "P04", "Pedir y usar las ideas de quienes están más cerca del trabajo."],
  [12, "Comprender", "P05", "Ir al gemba a observar el proceso real antes de opinar o decidir."],
  [13, "Diseño", "P05", "Diseñar los procesos para que el desperdicio no ocurra o se haga visible."],
  [14, "Atribución", "P05", "Ante un problema, revisar primero el proceso y el estándar, no culpar a la persona."],
  [15, "A Prueba de Errores", "P06", "Procesos que evitan el error o lo detectan y detienen al instante."],
  [16, "Propiedad", "P06", "Cada persona se siente dueña de la calidad de su trabajo."],
  [17, "Conectar", "P06", "Cada persona entiende cómo su trabajo afecta al siguiente proceso."],
  [18, "Ininterrumpido", "P07", "El trabajo fluye sin esperas ni paros entre pasos."],
  [19, "Demanda", "P07", "Producir solo lo que el cliente pide, cuando lo pide."],
  [20, "Eliminar", "P07", "Buscar y quitar desperdicios como parte del trabajo diario."],
  [21, "Optimizar", "P08", "Mejorar mi área sin perjudicar a otras; pensar en el sistema completo."],
  [22, "Impacto", "P08", "Saber cómo mi trabajo y mis cambios afectan a otras áreas."],
  [23, "Alinear", "P09", "El propósito guía las decisiones y las metas de todos."],
  [24, "Aclarar", "P09", "Todos entienden para qué existe la empresa y qué aporta a la sociedad."],
  [25, "Comunicar", "P09", "El propósito y las metas se comunican y se notan en el día a día."],
  [26, "Relación", "P10", "Mantener relación cercana con clientes para anticipar sus necesidades."],
  [27, "Valor", "P10", "Saber qué valora realmente el cliente y compartirlo con toda la organización."],
  [28, "Medida", "P10", "Medir el avance contra los objetivos para saber dónde estamos."],
];

const CATEGORIAS_SISTEMA = [
  "Seguridad y salud", "Trabajo estandarizado del líder", "Desarrollo de personas", "Reconocimiento",
  "Reclutamiento e incorporación", "Sociedad y medio ambiente", "Generación e implementación de ideas", "Innovación",
  "Automatización inteligente", "Solución de problemas", "Gestión visual", "Evaluación (auditorías)", "Comunicación",
  "Medición y reportes", "Despliegue de la estrategia", "Desarrollo de proveedores", "Voz del cliente",
];
const CATEGORIAS_RESULTADO = [
  "Seguridad, ambiente y moral", "Finanzas, costo y productividad", "Entrega", "Calidad", "Satisfacción del cliente",
];
const UMBRALES: [string, number, number][] = [
  ["Sin reconocimiento", 0, 499], ["Shingo Bronce", 500, 649], ["Shingo Plata", 650, 799], ["Shingo Prize", 800, 1000],
];

// Regla de estimación documental del método (tope nivel 3 = 60% sin observación).
const REGLA_BASE: Record<string, number> = { Verde: 0.55, Amarillo: 0.40, Rojo: 0.25, "Sin calificar": 0.45 };
const FREQ_AJUSTE: Record<string, number> = {
  Diaria: 0, Semanal: 0, Mensual: -0.03, Bimestral: -0.03, Trimestral: -0.05, Semestral: -0.05, Anual: -0.08,
  "No declarada": -0.05, "Por evento": -0.05,
};
function estimar(auto: string, freq: string, rol: Rol) {
  let v = (REGLA_BASE[auto] ?? 0.45) + (FREQ_AJUSTE[freq] ?? -0.05);
  if (rol === "miembros" && ["Anual", "Semestral", "No declarada", "Por evento"].includes(freq)) v -= 0.03;
  return Math.round(Math.max(0.15, Math.min(0.6, v)) * 1000) / 1000;
}
const nivel = (p: number) => (p <= 0.2 ? 1 : p <= 0.4 ? 2 : p <= 0.6 ? 3 : p <= 0.8 ? 4 : 5);
const r2 = (x: number) => Math.round(x * 100) / 100;
const norm = (t = "") => t.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();

const CATALOGO_TEXTO = `MODELO SHINGO (fijo):
Dimensiones: D1 Habilitadores culturales (250 pts), D2 Mejora continua (350), D3 Alineación empresarial (200), Resultados (200).
Principios: ${Object.entries(PRINCIPIOS).map(([k, v]) => `${k} ${v[0]} (${v[1]})`).join("; ")}.
Comportamientos benchmark (benchmark_id, nombre, principio, definición):
${BENCHMARKS.map((b) => `${b[0]}. ${b[1]} (${b[2]}): ${b[3]}`).join("\n")}
Categorías clave de sistemas: ${CATEGORIAS_SISTEMA.join("; ")}.
Categorías de resultados (en este orden): ${CATEGORIAS_RESULTADO.join("; ")}.
Medidas de resultados fuertemente recomendadas por Shingo: ideas por colaborador e implementación, near-misses, encuesta de confianza, rotación, días de inventario, productividad del efectivo (flujo de caja), entrega a tiempo y completa (OTIF), tiempo total de entrega (lead time), defectos (PPM/reclamos), rendimiento a la primera (FPY), satisfacción del cliente / scorecard, participación de mercado. Shingo pide 3 años de datos mensuales con meta y sentido.
Roles: ejecutivos (líderes/directivos), gerentes (mandos medios), miembros (miembros del equipo/operativos).`;

const REGLAS_LECTURA = `Cómo leer los documentos:
- Los semáforos de autoevaluación suelen venir como color de celda en las tablas de comportamientos. En el texto extraído de Word aparecen como marcas [VERDE], [AMARILLO] o [ROJO] dentro de la celda. Léelos de la marca de color, no del texto.
- "Directivo" o "Líder" = ejecutivos; "Gerente" = gerentes; "Miembro" u "Operativo" = miembros.
- Las gráficas vienen como imágenes adjuntas: transcribe de ellas lo necesario (tendencias, metas, valores aproximados) y dilo cuando sea aproximado.
- Usa solo lo que esté en los documentos. Si algo no está, dilo; nunca lo inventes.
- Escribe en español, en texto plano.`;

// ================================================================ esquemas de extracción
const s = (type: string, extra: Record<string, unknown> = {}) => ({ type, ...extra });
const obj = (props: Record<string, unknown>) => ({
  type: "object", properties: props, required: Object.keys(props), additionalProperties: false,
});
const arr = (items: unknown) => ({ type: "array", items });
const ROL_ENUM = s("string", { enum: [...ROLES] });

const ESQUEMA_PERFIL = obj({
  empresa: obj({ nombre: s("string"), sector: s("string"), descripcion: s("string"), colaboradores_total: s("integer") }),
  proposito_y_principios: s("string"),
  sedes: arr(obj({ sede: s("string"), procesos: s("string"), colaboradores: s("integer"), turnos: s("integer") })),
  poblacion: arr(obj({ nivel: ROL_ENUM, sede: s("string"), total: s("integer") })),
  sistemas: arr(obj({
    nombre: s("string"), categoria: s("string", { enum: CATEGORIAS_SISTEMA }), dimension: s("string", { enum: ["D1", "D2", "D3"] }),
    objetivo: s("string"), estandares: s("string"), informes: s("string"), retroalimentacion: s("string"), cadencia: s("string"),
    kpi: s("string"), kbi_declarados: s("boolean"), mejora_documentada: s("boolean"), tiene_tabla_comportamientos: s("boolean"),
    gap: s("string"),
  })),
  indicadores: arr(obj({
    categoria: s("string", { enum: CATEGORIAS_RESULTADO }), indicador: s("string"),
    tipo_shingo: s("string", { enum: ["Fuertemente recomendada", "Apoyo"] }), se_mide: s("string", { enum: ["Sí", "Parcial", "No"] }),
    unidad: s("string"), sentido: s("string"), meta: s("string"), anios_con_datos: s("integer"), lectura: s("string"),
    // Valores leídos de tablas o gráficas (aproximados si vienen de una imagen).
    serie: arr(obj({ periodo: s("string"), valor: s("number"), meta: { anyOf: [s("number"), s("null")] } })),
  })),
  resultados_eval: arr(obj({
    categoria: s("string", { enum: CATEGORIAS_RESULTADO }), estabilidad: s("number"), tendencia_nivel: s("number"),
    alineacion: s("number"), mejora: s("number"), comentario: s("string"),
  })),
  cultura: s("string"),
  encuesta: arr(obj({ pregunta: s("string"), anio: s("integer"), media: s("number") })),
});

const ESQUEMA_COMPORTAMIENTOS = obj({
  comportamientos_declarados: arr(obj({
    benchmark_id: s("integer", { enum: BENCHMARKS.map((b) => b[0]) }), rol: ROL_ENUM, sistema: s("string"),
    comportamiento: s("string"),
    autoevaluacion: s("string", { enum: ["Verde", "Amarillo", "Rojo", "Sin calificar"] }),
    frecuencia: s("string", { enum: Object.keys(FREQ_AJUSTE) }), observacion: s("string"),
  })),
});

const ESQUEMA_HALLAZGOS = obj({
  hallazgos: arr(obj({
    id: s("string"), dimension_id: s("string", { enum: ["D1", "D2", "D3", "D4", "D1-D3"] }),
    principio_id: s("string", { enum: [...Object.keys(PRINCIPIOS), "-"] }), sistema: s("string"),
    tipo: s("string", { enum: ["Fortaleza", "Oportunidad", "Inconsistencia", "Brecha de información"] }),
    titulo: s("string"), descripcion: s("string"), evidencia: s("string"),
    prioridad: s("string", { enum: ["Crítica", "Alta", "Media", "Baja"] }),
  })),
  gaps: arr(obj({
    id: s("string"), gap: s("string"), dimension_id: s("string", { enum: ["D1", "D2", "D3", "D4", "D1-D3"] }),
    severidad: s("integer", { enum: [1, 2, 3, 4, 5] }), accion: s("string"), evidencia: s("string"),
  })),
  guia: arr(obj({
    id: s("string"), dimension_id: s("string", { enum: ["D1", "D2", "D3", "D4"] }),
    principio_id: s("string", { enum: [...Object.keys(PRINCIPIOS), "-"] }), rol: ROL_ENUM, lugar: s("string"),
    pregunta: s("string"), observar: s("string"),
    lente: s("string", { enum: ["Frecuencia", "Duración", "Intensidad", "Alcance", "Rol"] }), valida: s("string"),
  })),
  ajustes: arr(obj({
    dimension_id: s("string", { enum: ["D1", "D2", "D3"] }), rol: ROL_ENUM, ajuste: s("number"), motivo: s("string"),
  })),
  sintesis: obj({ resumen: s("string"), fortalezas: s("string"), oportunidades: s("string"), acciones: s("string") }),
});

const TAREA_PERFIL = `Extrae el perfil de la organización y su evaluación documental de sistemas y resultados:
- empresa, propósito y principios propios, sedes, y la población por nivel (ejecutivos, gerentes, miembros) y sede, si viene.
- Todos los sistemas declarados, con su categoría Shingo, dimensión y los campos de su ficha. "gap" = lo principal que le falta.
- Los indicadores de resultados que reporta la empresa y también las medidas fuertemente recomendadas que NO reporta (se_mide = "No", anios_con_datos = 0).
- resultados_eval: califica cada una de las 5 categorías de resultados con los 4 lentes Shingo (estabilidad, tendencia/nivel, alineación, mejora) entre 0 y 0.60 (sin observación en sitio el tope es 0.60), con un comentario que cite los datos.
- cultura: lo que dicen las encuestas de clima o compromiso (con años y valores si vienen).`;

const TAREA_COMPORTAMIENTOS = `Extrae TODOS los comportamientos declarados por la empresa en sus tablas de comportamientos por sistema: uno por fila de sistema × benchmark × rol.
- benchmark_id: el benchmark Shingo al que realmente corresponde la conducta descrita (si la empresa lo asignó mal, usa el correcto y explícalo en "observacion").
- autoevaluacion: el semáforo de la empresa (marca de color de la celda). Si la tabla no trae semáforo, "Sin calificar".
- frecuencia: la declarada. Si no viene, "No declarada". "Por evento" si dice que ocurre por evento.`;

const TAREA_HALLAZGOS = `Analiza los documentos como evaluador Shingo y prepara el diagnóstico presencial:
- hallazgos (15 a 25): fortalezas, oportunidades, inconsistencias entre documentos y brechas de información, con evidencia concreta. Ids H01, H02...
- gaps (8 a 12) ordenables por severidad, con la acción a tomar antes de la visita y la evidencia a pedir. Ids G01...
- guia (35 a 50 preguntas abiertas) para el diagnóstico presencial: por dimensión, principio y rol, con el lugar donde hacerla, qué observar, el lente Shingo y el hallazgo o gap que valida. Ids Q01...
- ajustes: por dimensión y rol, un ajuste entre -0.08 y +0.05 al estimado documental cuando la evidencia de cultura o resultados confirma o contradice lo declarado; 0 si no hay motivo. Un elemento por cada dimensión (D1, D2, D3) y rol.
- sintesis del prereporte: resumen, fortalezas, oportunidades y acciones sistémicas.`;

// ---------------------------------------------------------------- análisis por partes
// Cada documento se analiza por separado y los comportamientos por dimensión,
// para que ninguna respuesta sea tan larga que se corte. Al final, con lo
// extraído (sin volver a mandar los documentos), se hace la síntesis.
const { resultados_eval: _sinResultados, ...propsPerfilDoc } = ESQUEMA_PERFIL.properties as Record<string, unknown>;
const ESQUEMA_DOC = obj({ ...propsPerfilDoc, hechos_clave: arr(s("string")) });
const TAREA_DOC = `Extrae de ESTE documento (solo lo que contiene):
- empresa, propósito y principios, sedes y población por nivel y sede, si vienen.
- Los sistemas declarados, con su categoría Shingo, dimensión y los campos de su ficha. "gap" = lo principal que le falta.
- Los indicadores de resultados con lo que digan sus datos o gráficas (tendencia, metas, años con datos). Solo los que aparecen en el documento. En "serie" transcribe los valores por periodo (por ejemplo "2025-03" o "2024") con su meta si viene; si salen de una gráfica, aproxima. Máximo 40 puntos por indicador.
- cultura: lo que diga de encuestas de clima o compromiso. En "encuesta" pon la media de cada pregunta por año, si viene.
- hechos_clave: de 5 a 25 hechos concretos útiles para el evaluador (cifras, tendencias, inconsistencias entre datos, lo que falta), cada uno en una frase.
Si el documento no trae algo, deja la lista vacía o el texto vacío.`;

function esquemaComportamientos(dim: DimId) {
  return obj({
    comportamientos_declarados: arr(obj({
      benchmark_id: s("integer", { enum: BENCHMARKS.filter((b) => PRINCIPIOS[b[2]][1] === dim).map((b) => b[0]) }),
      rol: ROL_ENUM, sistema: s("string"), comportamiento: s("string"),
      autoevaluacion: s("string", { enum: ["Verde", "Amarillo", "Rojo", "Sin calificar"] }),
      frecuencia: s("string", { enum: Object.keys(FREQ_AJUSTE) }), observacion: s("string"),
    })),
  });
}
const tareaComportamientos = (dim: DimId) => `${TAREA_COMPORTAMIENTOS}
En esta respuesta incluye SOLO los comportamientos de la dimensión ${dim} (${DIMENSIONES[dim].nombre}), es decir, de los benchmarks ${BENCHMARKS.filter((b) => PRINCIPIOS[b[2]][1] === dim).map((b) => `${b[0]} ${b[1]}`).join(", ")}. Si este documento no tiene tablas de comportamientos, devuelve la lista vacía.
Copia el comportamiento en una frase corta (máximo 25 palabras).`;

const { guia: _sinGuia, ...propsHallazgos } = ESQUEMA_HALLAZGOS.properties as Record<string, unknown>;
const SECCIONES = ["Resumen", "Principios y comportamientos", "Sistemas", "Resultados", "Cultura y seguridad",
  "Hallazgos y gaps", "Guía presencial", ...CATEGORIAS_RESULTADO];
const CLAVES_SOLICITUD = `G1 Propósito, misión, visión, valores y comportamientos esperados · G2 Plan estratégico y despliegue · G3 Organigrama con personas por director y gerente · G4 Historia de la transformación · G5 Tablero / Balanced Scorecard con KPI y metas · G6 Inventario de sistemas corporativos con ficha · G7 Encuesta de cultura · G8 Políticas de gestión de personas · G9 Seguridad, salud y sostenibilidad · G10 Comunicación interna · G11 Voz del cliente y desarrollo de proveedores · G12 Auditorías, certificaciones y diagnósticos previos · G13 Contactos · RC1 Seguridad/ambiente/moral corporativos · RC2 Financiero/costo/productividad corporativos · RC3 Entrega corporativa (OTIF) · RC4 Calidad corporativa · RC5 Satisfacción del cliente corporativa · U1 Perfil de la unidad · U2 Plantilla por nivel, área y turno · U3 Organigrama de la unidad · U4 Mapa de procesos / VSM · U5 Inventario de sistemas locales · U6 Iniciativas de mejora de 3 años · U7 Ejemplos de estándares y rutinas · U8 Ideas recibidas e implementadas por mes · RU1 Seguridad/ambiente/moral de la unidad · RU2 Financiero/costo/productividad de la unidad · RU3 Entrega de la unidad · RU4 Calidad de la unidad · RU5 Satisfacción del cliente de la unidad`;
const ESQUEMA_SINTESIS = obj({
  resultados_eval: (ESQUEMA_PERFIL.properties as Record<string, unknown>).resultados_eval,
  ...propsHallazgos,
  sintesis_secciones: arr(obj({
    seccion: s("string", { enum: SECCIONES }), hallazgos: s("string"), fortalezas: s("string"),
    oportunidades: s("string"), acciones: s("string"),
  })),
  checklist: arr(obj({
    clave: s("string", { enum: ["G1", "G2", "G3", "G4", "G5", "G6", "G7", "G8", "G9", "G10", "G11", "G12", "G13", "RC1", "RC2", "RC3", "RC4", "RC5", "U1", "U2", "U3", "U4", "U5", "U6", "U7", "U8", "RU1", "RU2", "RU3", "RU4", "RU5"] }),
    estado: s("string", { enum: ["Entregado", "Parcial", "No entregado"] }), evidencia: s("string"),
  })),
});
const TAREA_SINTESIS = `Con la EXTRACCIÓN de los documentos (abajo), actúa como evaluador Shingo y arma el prereporte:
- resultados_eval: califica las 5 categorías de resultados con los 4 lentes Shingo (estabilidad, tendencia/nivel, alineación, mejora) entre 0 y 0.60 (sin observación en sitio el tope es 0.60), con un comentario que cite los datos.
- hallazgos (15 a 25): fortalezas, oportunidades, inconsistencias y brechas de información, con evidencia concreta. Ids H01, H02...
- gaps (8 a 12) con severidad, la acción antes de la visita y la evidencia a pedir. Ids G01...
- ajustes: por cada dimensión (D1, D2, D3) y rol, un ajuste entre -0.08 y +0.05 al estimado documental cuando la cultura o los resultados confirman o contradicen lo declarado; 0 si no hay motivo.
- sintesis: resumen, fortalezas, oportunidades y acciones sistémicas.
- sintesis_secciones: una por cada sección del dashboard (${SECCIONES.join(", ")}), con hallazgos, fortalezas, oportunidades y acciones sistémicas de esa sección, en 1 a 3 frases cada una, citando datos.
- checklist: para cada clave de la solicitud de información previa, si la información venía en los documentos (Entregado, Parcial o No entregado) y en qué documento. Claves: ${CLAVES_SOLICITUD}.`;

const ESQUEMA_GUIA_PREVIA = obj({ guia: (ESQUEMA_HALLAZGOS.properties as Record<string, unknown>).guia });
const TAREA_GUIA = `Con la EXTRACCIÓN y los HALLAZGOS (abajo), prepara la guía del diagnóstico presencial: de 35 a 50 preguntas abiertas por dimensión, principio y rol, con el lugar donde hacerla, qué observar, el lente Shingo y el hallazgo o gap que valida (su id). Ids Q01...`;

// ================================================================ lectura de documentos
type Bloque =
  | { type: "text"; text: string }
  | { type: "image"; source: { type: "base64"; media_type: string; data: string } }
  | { type: "document"; source: { type: "base64"; media_type: "application/pdf"; data: string }; title?: string };

function b64(bytes: Uint8Array) {
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

const decodificarXml = (t: string) =>
  t.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&");

/** Color de relleno de celda → marca de semáforo. */
function semaforo(hex: string): string {
  const h = hex.replace("#", "").toUpperCase();
  if (h.length !== 6 || h === "AUTO" || h === "FFFFFF") return "";
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
  if (g > 150 && r < 200 && b < 150 && g > r) return "[VERDE]";
  if (r > 200 && g > 180 && b < 120) return "[AMARILLO]";
  if (r > 180 && g < 120 && b < 120) return "[ROJO]";
  return "";
}

/** Texto de un document.xml de Word, con tablas en filas "a | b | c" y semáforos. */
function textoDocx(xml: string): string {
  const out: string[] = [];
  let celda = "", fila: string[] = [], enCelda = false, linea = "", color = "";
  const re = /<w:tc>|<w:tc |<\/w:tc>|<w:tr[ >]|<\/w:tr>|<w:shd [^>]*w:fill="([0-9A-Fa-f]{6}|auto)"[^>]*\/>|<w:t(?: [^>]*)?>([^<]*)<\/w:t>|<\/w:p>|<w:tab\/>|<w:br\/>/g;
  let m: RegExpExecArray | null;
  while ((m = re.exec(xml))) {
    const t = m[0];
    if (t.startsWith("<w:tc")) { enCelda = true; celda = ""; color = ""; }
    else if (t === "</w:tc>") { fila.push((color ? color + " " : "") + celda.trim()); enCelda = false; }
    else if (t.startsWith("<w:tr")) fila = [];
    else if (t === "</w:tr>") out.push(fila.join(" | "));
    else if (t.startsWith("<w:shd")) { if (enCelda && m[1]) color = semaforo(m[1]) || color; }
    else if (m[2] !== undefined) { if (enCelda) celda += decodificarXml(m[2]); else linea += decodificarXml(m[2]); }
    else if (t === "</w:p>") { if (enCelda) celda += " "; else { if (linea.trim()) out.push(linea.trim()); linea = ""; } }
    else if (t === "<w:tab/>" || t === "<w:br/>") { if (enCelda) celda += " "; else linea += " "; }
  }
  return out.join("\n");
}

function textoPptx(archivos: Record<string, Uint8Array>): string {
  return Object.keys(archivos)
    .filter((k) => /^ppt\/slides\/slide\d+\.xml$/.test(k))
    .sort((a, b) => +a.match(/\d+/)![0] - +b.match(/\d+/)![0])
    .map((k, i) => {
      const xml = strFromU8(archivos[k]);
      const textos = [...xml.matchAll(/<a:t>([^<]*)<\/a:t>/g)].map((x) => decodificarXml(x[1]));
      return `--- Diapositiva ${i + 1} ---\n${textos.join(" ")}`;
    })
    .join("\n");
}

function textoXlsx(bytes: Uint8Array): string {
  const wb = XLSX.read(bytes, { type: "array" });
  return wb.SheetNames.map((n: string) => {
    const csv = XLSX.utils.sheet_to_csv(wb.Sheets[n], { blankrows: false });
    return `--- Hoja: ${n} ---\n${csv.slice(0, 40_000)}`;
  }).join("\n");
}

const MIME_IMAGEN: Record<string, string> = { png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", gif: "image/gif", webp: "image/webp" };

/** Un documento leído: su contenido (texto o PDF) y sus imágenes. */
interface Documento { nombre: string; contenido: Bloque[]; imagenes: Bloque[]; leido: string }

const esImagen = (nombre: string) => !!MIME_IMAGEN[nombre.split(".").pop()!.toLowerCase()];

async function listarDocumentos(empresaId: string): Promise<string[]> {
  const { data, error } = await supabase.storage.from(BUCKET).list(`documentos/${empresaId}`, { limit: 100 });
  if (error) throw new Error("No pude listar los documentos: " + error.message);
  return (data ?? []).map((f: { name: string }) => f.name).filter((n: string) => n && !n.startsWith("."));
}

/** Descarga y lee un documento. Devuelve null si no se puede usar. */
async function leerDocumento(empresaId: string, nombre: string): Promise<Documento> {
  const ext = nombre.split(".").pop()!.toLowerCase();
  const { data: blob, error } = await supabase.storage.from(BUCKET).download(`documentos/${empresaId}/${nombre}`);
  if (error || !blob) return { nombre, contenido: [], imagenes: [], leido: "no se pudo descargar" };
  const bytes = new Uint8Array(await blob.arrayBuffer());
  const imagen = (ext2: string, b: Uint8Array): Bloque[] => {
    const mime = MIME_IMAGEN[ext2];
    if (!mime || b.length > MAX_BYTES_IMAGEN || b.length < 3000) return [];
    return [
      { type: "text", text: `Imagen (gráfica o figura) de ${nombre}:` },
      { type: "image", source: { type: "base64", media_type: mime, data: b64(b) } },
    ];
  };
  try {
    if (ext === "pdf") {
      if (bytes.length > MAX_BYTES_PDF) return { nombre, contenido: [], imagenes: [], leido: "omitido: PDF de más de 15 MB" };
      return { nombre, imagenes: [], leido: "PDF completo", contenido: [
        { type: "document", title: nombre, source: { type: "base64", media_type: "application/pdf", data: b64(bytes) } },
      ] };
    }
    if (MIME_IMAGEN[ext]) {
      const img = imagen(ext, bytes);
      return { nombre, contenido: [], imagenes: img, leido: img.length ? "imagen" : "imagen omitida (tamaño)" };
    }
    let texto = "";
    const imagenes: Bloque[] = [];
    if (ext === "docx" || ext === "pptx" || ext === "xlsx") {
      const zip = unzipSync(bytes);
      if (ext === "docx" && zip["word/document.xml"]) texto = textoDocx(strFromU8(zip["word/document.xml"]));
      if (ext === "pptx") texto = textoPptx(zip);
      if (ext === "xlsx") texto = textoXlsx(bytes);
      // Las gráficas suelen venir como imágenes dentro del archivo.
      for (const [ruta, contenido] of Object.entries(zip) as [string, Uint8Array][]) {
        const m = ruta.match(/\/media\/[^/]+\.(png|jpe?g|gif|webp)$/i);
        if (m && imagenes.length < MAX_IMAGENES * 2) imagenes.push(...imagen(m[1].toLowerCase(), contenido));
      }
    } else if (["txt", "csv", "md", "json"].includes(ext)) {
      texto = new TextDecoder().decode(bytes);
    } else {
      return { nombre, contenido: [], imagenes: [], leido: `formato .${ext} no soportado` };
    }
    const recorte = texto.slice(0, MAX_CARACTERES_TEXTO);
    return {
      nombre, imagenes,
      contenido: [{ type: "text", text: `===== DOCUMENTO: ${nombre} =====\n${recorte}` }],
      leido: `texto${recorte.length < texto.length ? " (recortado)" : ""}${imagenes.length ? ` + ${imagenes.length / 2} imágenes` : ""}`,
    };
  } catch (err) {
    return { nombre, contenido: [], imagenes: [], leido: "error al leer: " + (err as Error).message };
  }
}

// ================================================================ llamadas a Claude
const SISTEMA = `Eres evaluador experto del Modelo Shingo y analista de Lensys. Analizas los documentos que una organización entregó antes de su evaluación Shingo para armar el prereporte del diagnóstico.\n\n${CATALOGO_TEXTO}\n\n${REGLAS_LECTURA}`;

async function extraer(contenido: Bloque[], tarea: string, esquema: Record<string, unknown>) {
  const stream = anthropic.messages.stream({
    model: MODELO,
    max_tokens: 64000,
    output_config: { effort: "medium", format: { type: "json_schema", schema: esquema } },
    system: SISTEMA,
    // deno-lint-ignore no-explicit-any
    messages: [{ role: "user", content: [...contenido, { type: "text", text: tarea }] as any }],
  });
  const resp = await stream.finalMessage();
  if (resp.stop_reason === "refusal") throw new Error("La IA no pudo procesar este contenido.");
  if (resp.stop_reason === "max_tokens") throw new Error("respuesta incompleta");
  const texto = resp.content.flatMap((b: { type: string; text?: string }) => (b.type === "text" ? [b.text ?? ""] : [])).join("");
  return JSON.parse(texto);
}

/** Ejecuta las tareas con un máximo de [n] al mismo tiempo. */
async function enParalelo<T>(tareas: (() => Promise<T>)[], n = 4): Promise<T[]> {
  const res: T[] = new Array(tareas.length);
  let siguiente = 0;
  await Promise.all(Array.from({ length: Math.min(n, tareas.length) }, async () => {
    while (siguiente < tareas.length) {
      const k = siguiente++;
      res[k] = await tareas[k]();
    }
  }));
  return res;
}

// ================================================================ cálculo del prereporte (código, no IA)
// deno-lint-ignore no-explicit-any
type Any = any;

function construirPrereporte(empresaNombre: string, perfil: Any, comps: Any, analisis: Any, resumen: { nombre: string; leido: string }[]) {
  const declarados: Any[] = comps.comportamientos_declarados ?? [];
  const ajuste = new Map<string, Any>();
  for (const a of analisis.ajustes ?? []) {
    ajuste.set(`${a.dimension_id}|${a.rol}`, { ...a, ajuste: Math.max(-0.08, Math.min(0.05, Number(a.ajuste) || 0)) });
  }
  const nPorDim: Record<string, number> = { D1: 0, D2: 0, D3: 0 };
  for (const b of BENCHMARKS) nPorDim[PRINCIPIOS[b[2]][1]]++;

  const comportamientos = BENCHMARKS.map(([id, nombre, pid, def]) => {
    const dim = PRINCIPIOS[pid][1];
    const d = DIMENSIONES[dim];
    const delComp = declarados.filter((x) => x.benchmark_id === id);
    const porRol = Object.fromEntries(ROLES.map((rol) => {
      const filas = delComp.filter((x) => x.rol === rol);
      const est = filas.map((x) => estimar(x.autoevaluacion, x.frecuencia, rol));
      const prom = est.length ? est.reduce((a, b) => a + b, 0) / est.length : null;
      const aj = ajuste.get(`${dim}|${rol}`)?.ajuste ?? 0;
      const auto: Record<string, number> = {};
      for (const x of filas) auto[x.autoevaluacion] = (auto[x.autoevaluacion] ?? 0) + 1;
      return [rol, {
        estimado_documental: prom == null ? null : Math.round(Math.max(0, Math.min(1, prom + aj)) * 1000) / 1000,
        comportamientos_declarados: filas.length,
        autoevaluacion: auto,
        puntos_maximos: r2((d.puntos * d.pesos[rol]) / nPorDim[dim]),
      }];
    }));
    return {
      id: String(id), nombre, nombre_shingo: nombre, principio_id: pid, principio: PRINCIPIOS[pid][0],
      dimension_id: dim.slice(1), definicion: def, por_rol: porRol,
      declarados_por_la_empresa: delComp.map((x) => ({ rol: x.rol, sistema: x.sistema, comportamiento: x.comportamiento,
        autoevaluacion: x.autoevaluacion, frecuencia: x.frecuencia, observacion: x.observacion })),
    };
  });

  // Puntaje por dimensión y rol: promedio de los comportamientos declarados (35% si no hay ninguno).
  const porDimRol: Any[] = [];
  const porDimension: Record<string, number> = {};
  for (const dim of ["D1", "D2", "D3"] as DimId[]) {
    const d = DIMENSIONES[dim];
    let tot = 0;
    for (const rol of ROLES) {
      const est = declarados
        .filter((x) => PRINCIPIOS[BENCHMARKS[x.benchmark_id - 1][2]][1] === dim && x.rol === rol)
        .map((x) => estimar(x.autoevaluacion, x.frecuencia, rol));
      const prom = est.length ? est.reduce((a, b) => a + b, 0) / est.length : 0.35;
      const aj = ajuste.get(`${dim}|${rol}`);
      const pct = Math.max(0, Math.min(1, prom + (aj?.ajuste ?? 0)));
      const pts = r2(d.puntos * d.pesos[rol] * pct);
      tot += pts;
      porDimRol.push({ dimension_id: dim.slice(1), dimension: d.nombre, rol, num_comportamientos: est.length,
        promedio_documental: r2(prom), ajuste: aj?.ajuste ?? 0, motivo_ajuste: aj?.motivo ?? "", pct_final: r2(pct),
        nivel: nivel(pct), puntos: pts, puntos_maximos: r2(d.puntos * d.pesos[rol]) });
    }
    porDimension[dim] = Math.round(tot * 10) / 10;
  }
  const resultados = (perfil.resultados_eval ?? []).map((r: Any) => {
    const lentes = [r.estabilidad, r.tendencia_nivel, r.alineacion, r.mejora].map((x: number) => Math.max(0, Math.min(0.6, Number(x) || 0)));
    const prom = lentes.reduce((a: number, b: number) => a + b, 0) / 4;
    return { categoria: r.categoria, estabilidad: lentes[0], tendencia_nivel: lentes[1], alineacion: lentes[2], mejora: lentes[3],
      promedio: r2(prom), nivel: nivel(prom), puntos: r2(40 * prom), comentario: r.comentario };
  });
  porDimension.D4 = Math.round(resultados.reduce((a: number, r: Any) => a + r.puntos, 0) * 10) / 10;
  const total = Math.round((porDimension.D1 + porDimension.D2 + porDimension.D3 + porDimension.D4) * 10) / 10;
  const reconocimiento = UMBRALES.find(([, a, b]) => total >= a && total <= b)?.[0] ?? "Sin reconocimiento";

  return {
    empresa: perfil.empresa?.nombre || empresaNombre,
    generado: new Date().toISOString(),
    metodo: "Pre-score documental con la hoja de puntaje Shingo 2026 (tope 60% sin observación). Escala en sitio 0-5 → 0%, 10%, 30%, 50%, 70%, 90%.",
    perfil: { ...perfil.empresa, proposito_y_principios: perfil.proposito_y_principios, cultura: perfil.cultura },
    prescore: { total, por_dimension: porDimension, reconocimiento, puntos_para_bronce: Math.max(0, Math.round(500 - total)),
      umbrales: UMBRALES },
    por_dimension_y_rol: porDimRol,
    comportamientos,
    sistemas: perfil.sistemas ?? [],
    indicadores: perfil.indicadores ?? [],
    resultados,
    hallazgos: (analisis.hallazgos ?? []).map((h: Any) => ({ ...h, principio_id: h.principio_id === "-" ? null : h.principio_id })),
    gaps: analisis.gaps ?? [],
    guia: (analisis.guia ?? []).map((g: Any) => ({ ...g, principio_id: g.principio_id === "-" ? null : g.principio_id })),
    sedes: perfil.sedes ?? [],
    poblacion: perfil.poblacion ?? [],
    medidas_faltantes: (perfil.indicadores ?? []).filter((i: Any) => i.se_mide === "No").map((i: Any) => i.indicador),
    sintesis: analisis.sintesis ?? null,
    sintesis_secciones: analisis.sintesis_secciones ?? [],
    checklist: analisis.checklist ?? [],
    encuesta: perfil.encuesta ?? [],
    documentos_analizados: resumen,
  };
}

// ================================================================ proceso por pasos
// Supabase corta una función que trabaja demasiado tiempo. Por eso la app
// pide el análisis en pasos cortos: cada llamada hace una sola parte y la
// guarda en Storage. Si algo se interrumpe, se continúa desde donde quedó.
interface Paso { k: number; tipo: "doc" | "comp" | "sintesis" | "guia" | "calcular"; doc?: string; dim?: DimId; etiqueta: string }

const carpetaTrabajo = (empresaId: string) => `trabajo/${empresaId}`;

async function guardarJson(ruta: string, dato: unknown) {
  const { error } = await supabase.storage.from(BUCKET).upload(ruta, new TextEncoder().encode(JSON.stringify(dato)),
    { upsert: true, contentType: "application/json", cacheControl: "0" });
  if (error) throw new Error("No pude guardar el avance: " + error.message);
}
async function leerJson(ruta: string): Promise<Any | null> {
  const { data, error } = await supabase.storage.from(BUCKET).download(ruta);
  if (error || !data) return null;
  return JSON.parse(await data.text());
}
async function pasosHechos(empresaId: string): Promise<number[]> {
  const { data } = await supabase.storage.from(BUCKET).list(carpetaTrabajo(empresaId), { limit: 1000 });
  return (data ?? []).map((f: { name: string }) => f.name.match(/^p(\d+)\.json$/)?.[1]).filter(Boolean).map(Number);
}
const estadoTabla = (empresaId: string, estado: string, extra: Record<string, unknown> = {}) =>
  supabase.from("prediagnosticos").upsert({ empresa_id: empresaId, estado, actualizado: new Date().toISOString(), ...extra });

async function iniciar(empresaId: string, reiniciar: boolean) {
  let plan: Paso[] | null = reiniciar ? null : await leerJson(`${carpetaTrabajo(empresaId)}/plan.json`);
  if (!plan) {
    const { data: viejos } = await supabase.storage.from(BUCKET).list(carpetaTrabajo(empresaId), { limit: 1000 });
    if (viejos?.length) await supabase.storage.from(BUCKET).remove(viejos.map((f: { name: string }) => `${carpetaTrabajo(empresaId)}/${f.name}`));
    const docs = await listarDocumentos(empresaId);
    if (docs.length === 0) throw new Error("No hay documentos en la evaluación.");
    plan = [];
    for (const d of docs) {
      plan.push({ k: plan.length, tipo: "doc", doc: d, etiqueta: `Analizando ${d}` });
      if (!esImagen(d)) {
        for (const dim of ["D1", "D2", "D3"] as DimId[]) {
          plan.push({ k: plan.length, tipo: "comp", doc: d, dim, etiqueta: `Comportamientos ${dim} de ${d}` });
        }
      }
    }
    plan.push({ k: plan.length, tipo: "sintesis", etiqueta: "Armando hallazgos y gaps" });
    plan.push({ k: plan.length, tipo: "guia", etiqueta: "Preparando la guía del diagnóstico" });
    plan.push({ k: plan.length, tipo: "calcular", etiqueta: "Calculando el pre-score" });
    await guardarJson(`${carpetaTrabajo(empresaId)}/plan.json`, plan);
  }
  const hechos = await pasosHechos(empresaId);
  await estadoTabla(empresaId, "analizando", { progreso: `Paso ${hechos.length} de ${plan.length}`, error: null });
  return { plan, hechos };
}

/** Une lo extraído de cada documento. */
async function unirPartes(empresaId: string, plan: Paso[]) {
  const perfil: Any = { empresa: { nombre: "", sector: "", descripcion: "", colaboradores_total: 0 },
    proposito_y_principios: "", sedes: [], poblacion: [], sistemas: [], indicadores: [], cultura: "", hechos_clave: [],
    encuesta: [] };
  const comps: Any = { comportamientos_declarados: [] };
  const resumen: { nombre: string; leido: string }[] = [];
  const vistosSis = new Set<string>(), vistosInd = new Set<string>();
  for (const paso of plan.filter((p) => p.tipo === "doc" || p.tipo === "comp")) {
    const parte = await leerJson(`${carpetaTrabajo(empresaId)}/p${paso.k}.json`);
    if (!parte) continue;
    if (parte.aviso) resumen.push({ nombre: "Aviso", leido: `${paso.doc}: ${parte.aviso}` });
    if (paso.tipo === "doc" && parte.leido) resumen.push({ nombre: paso.doc!, leido: parte.leido });
    const r = parte.r;
    if (!r) continue;
    if (paso.tipo === "comp") { comps.comportamientos_declarados.push(...(r.comportamientos_declarados ?? [])); continue; }
    const e = r.empresa ?? {};
    if (!perfil.empresa.nombre && e.nombre) perfil.empresa.nombre = e.nombre;
    if (!perfil.empresa.sector && e.sector) perfil.empresa.sector = e.sector;
    if (e.descripcion && e.descripcion.length > perfil.empresa.descripcion.length) perfil.empresa.descripcion = e.descripcion;
    perfil.empresa.colaboradores_total = Math.max(perfil.empresa.colaboradores_total, e.colaboradores_total ?? 0);
    if (r.proposito_y_principios) perfil.proposito_y_principios += (perfil.proposito_y_principios ? "\n" : "") + r.proposito_y_principios;
    if ((r.sedes ?? []).length > perfil.sedes.length) perfil.sedes = r.sedes;
    if ((r.poblacion ?? []).length > perfil.poblacion.length) perfil.poblacion = r.poblacion;
    for (const x of r.sistemas ?? []) { const k = norm(x.nombre); if (!vistosSis.has(k)) { vistosSis.add(k); perfil.sistemas.push(x); } }
    for (const x of r.indicadores ?? []) {
      const k = norm(x.indicador);
      const previo = perfil.indicadores.find((i: Any) => norm(i.indicador) === k);
      if (!vistosInd.has(k)) { vistosInd.add(k); perfil.indicadores.push(x); }
      else if (previo && (x.serie ?? []).length > (previo.serie ?? []).length) previo.serie = x.serie;
    }
    for (const e of r.encuesta ?? []) {
      if (!perfil.encuesta.some((y: Any) => norm(y.pregunta) === norm(e.pregunta) && y.anio === e.anio)) perfil.encuesta.push(e);
    }
    if (r.cultura) perfil.cultura += (perfil.cultura ? "\n" : "") + r.cultura;
    for (const h of r.hechos_clave ?? []) perfil.hechos_clave.push(`[${paso.doc}] ${h}`);
  }
  return { perfil, comps, resumen };
}

function bloqueExtraccion(perfil: Any, comps: Any): Bloque[] {
  const conteo: Record<string, Record<string, number>> = {};
  for (const c of comps.comportamientos_declarados) {
    const k = `${c.benchmark_id} ${BENCHMARKS[c.benchmark_id - 1]?.[1]} · ${c.rol}`;
    conteo[k] = conteo[k] ?? {};
    conteo[k][c.autoevaluacion] = (conteo[k][c.autoevaluacion] ?? 0) + 1;
  }
  return [{ type: "text", text: "EXTRACCIÓN DE LOS DOCUMENTOS:\n" +
    JSON.stringify({ perfil, comportamientos_declarados_por_benchmark_y_rol: conteo }) }];
}

/** Ejecuta un paso del plan y guarda su resultado. */
async function ejecutarPaso(empresaId: string, empresaNombre: string, k: number) {
  const plan: Paso[] | null = await leerJson(`${carpetaTrabajo(empresaId)}/plan.json`);
  if (!plan) throw new Error("No hay un análisis iniciado.");
  const paso = plan[k];
  if (!paso) throw new Error("Paso inexistente.");
  const ruta = `${carpetaTrabajo(empresaId)}/p${k}.json`;

  if (paso.tipo === "doc" || paso.tipo === "comp") {
    const d = await leerDocumento(empresaId, paso.doc!);
    let r: Any = null, aviso: string | null = null;
    try {
      if (paso.tipo === "doc") {
        if (d.contenido.length || d.imagenes.length) r = await extraer([...d.contenido, ...d.imagenes], TAREA_DOC, ESQUEMA_DOC);
      } else if (d.contenido.length) {
        r = await extraer(d.contenido, tareaComportamientos(paso.dim!), esquemaComportamientos(paso.dim!));
      }
    } catch (e) {
      aviso = `${paso.tipo === "doc" ? "perfil" : `comportamientos de ${paso.dim}`} incompleto (${(e as Error).message})`;
    }
    await guardarJson(ruta, { r, aviso, leido: d.leido });
  } else {
    const hechos = await pasosHechos(empresaId);
    const faltan = plan.filter((p) => p.k < k && !hechos.includes(p.k));
    if (faltan.length) throw new Error(`Faltan pasos anteriores (${faltan.map((p) => p.k).join(", ")}).`);
    if (paso.tipo === "sintesis") {
      const { perfil, comps } = await unirPartes(empresaId, plan);
      const analisis = await extraer(bloqueExtraccion(perfil, comps), TAREA_SINTESIS, ESQUEMA_SINTESIS);
      await guardarJson(ruta, analisis);
    } else if (paso.tipo === "guia") {
      const { perfil, comps } = await unirPartes(empresaId, plan);
      const sintesis = await leerJson(`${carpetaTrabajo(empresaId)}/p${k - 1}.json`);
      const guia = await extraer([...bloqueExtraccion(perfil, comps), { type: "text",
        text: "HALLAZGOS Y GAPS:\n" + JSON.stringify({ hallazgos: sintesis?.hallazgos, gaps: sintesis?.gaps }) }], TAREA_GUIA, ESQUEMA_GUIA_PREVIA);
      await guardarJson(ruta, guia);
    } else {
      const { perfil, comps, resumen } = await unirPartes(empresaId, plan);
      const analisis = (await leerJson(`${carpetaTrabajo(empresaId)}/p${k - 2}.json`)) ?? {};
      const guia = (await leerJson(`${carpetaTrabajo(empresaId)}/p${k - 1}.json`)) ?? {};
      analisis.guia = guia.guia ?? [];
      perfil.resultados_eval = analisis.resultados_eval ?? [];
      const pre = construirPrereporte(empresaNombre, perfil, comps, analisis, resumen);
      (pre as Any).hechos_clave = perfil.hechos_clave;
      await guardarJson(`preassessment/${empresaId}.json`, pre);
      await guardarJson(ruta, { ok: true });
      await estadoTabla(empresaId, "listo", { progreso: "Prereporte listo", resultado: pre, error: null, documentos: resumen });
      return { listo: true };
    }
  }
  const hechos = await pasosHechos(empresaId);
  await estadoTabla(empresaId, "analizando", { progreso: `${paso.etiqueta} (${hechos.length} de ${plan.length})` });
  return { listo: false, hechos: hechos.length, total: plan.length };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
  let p: { empresaId?: string; empresaNombre?: string; accion?: string; paso?: number; reiniciar?: boolean };
  try {
    p = await req.json();
  } catch {
    return json({ error: "Cuerpo inválido" }, 400);
  }
  if (!p.empresaId) return json({ error: "Falta empresaId" }, 400);
  try {
    if (p.accion === "paso") {
      if (typeof p.paso !== "number") return json({ error: "Falta el número de paso" }, 400);
      return json(await ejecutarPaso(p.empresaId, p.empresaNombre ?? "", p.paso));
    }
    // accion "iniciar" (por defecto)
    return json(await iniciar(p.empresaId, p.reiniciar === true));
  } catch (e) {
    console.error(e);
    const mensaje = (e as Error).message ?? String(e);
    await estadoTabla(p.empresaId, "error", { progreso: "Error", error: mensaje });
    return json({ error: mensaje }, 500);
  }
});
