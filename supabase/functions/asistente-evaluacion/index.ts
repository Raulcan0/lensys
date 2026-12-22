// Asistente de evaluación Shingo: analiza las calificaciones capturadas en la app
// contra el prediagnóstico de la empresa y le dice al consultor qué evaluar después.
//
// Secretos (supabase secrets set ...): ANTHROPIC_API_KEY.
// SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY los inyecta Supabase.
// Prediagnóstico: bucket privado `documentos_evaluacion`, ruta
// `preassessment/<empresaId>.json` (lo genera la función prediagnostico-ia).
import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient } from "npm:@supabase/supabase-js@2";

const MODELO = "claude-haiku-5-5";
const ESCALA_PCT = [0, 0.1, 0.3, 0.5, 0.7, 0.9]; // calificación 0-5 → % Shingo
const ROLES = ["ejecutivos", "gerentes", "miembros"] as const;
type Rol = (typeof ROLES)[number];

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const anthropic = new Anthropic(); // lee ANTHROPIC_API_KEY
const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

interface Calificacion {
  dimension_id?: string;
  principio?: string;
  comportamiento?: string;
  cargo?: string;
  valor?: number;
  observaciones?: string;
  asociado_id?: string;
}
interface Peticion {
  empresaId: string;
  /**
   * "chat" (por defecto), "analisis" (al guardar: qué sigue), "guia" (al
   * entrar a un comportamiento), "calificar" (analiza las notas del
   * consultor) o "guardar_hallazgos".
   */
  modo?: "chat" | "analisis" | "guia" | "calificar" | "guardar_hallazgos";
  /** Notas del consultor (modo calificar). */
  notas?: string;
  /** Guía mostrada al consultor (modo calificar). */
  guia?: unknown;
  /** Hallazgos aceptados por el consultor (modo guardar_hallazgos). */
  hallazgos?: { tipo: string; titulo: string; descripcion: string; evidencia?: string }[];
  calificacionId?: string;
  asociadoId?: string;
  actual?: {
    dimensionId?: string;
    principio?: string;
    comportamiento?: string;
    cargo?: string;
    calificacionPropuesta?: number;
    observacionBorrador?: string;
  };
  calificaciones: Calificacion[];
  mensajes: { rol: "user" | "assistant"; texto: string }[];
}

// ---------------------------------------------------------------- utilidades
const norm = (s = "") =>
  s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();

const ALIAS: Record<string, string> = {
  reconocer: "reconocimiento", apoyo: "soporte", "liderazgo de servicio": "liderazgo de servidor",
  valentia: "valorar", analizar: "analisis", disenar: "diseno", relacionar: "relacion", medir: "medida",
};

function rolDe(cargo = ""): Rol {
  const c = norm(cargo);
  if (c.includes("miembro")) return "miembros";
  if (c.includes("gerente")) return "gerentes";
  return "ejecutivos";
}

// deno-lint-ignore no-explicit-any
type Pre = any;

const cacheCompleto = new Map<string, { pre: Pre; leido: number }>();
const cacheLigero = new Map<string, { pre: Pre; leido: number }>();
// El prereporte puede regenerarse (al subir más documentos): se relee cada 5 min.
const VIGENCIA_CACHE_MS = 5 * 60_000;

/** Prediagnóstico completo de la empresa (incluye lo declarado por la empresa). */
async function prediagnosticoCompleto(empresaId: string): Promise<Pre | null> {
  const c = cacheCompleto.get(empresaId);
  if (c && Date.now() - c.leido < VIGENCIA_CACHE_MS) return c.pre;
  const { data, error } = await supabase.storage.from("documentos_evaluacion").download(`preassessment/${empresaId}.json`);
  if (error || !data) return null;
  const pre = JSON.parse(await data.text());
  cacheCompleto.set(empresaId, { pre, leido: Date.now() });
  cacheLigero.delete(empresaId);
  return pre;
}

/** Versión ligera para análisis generales: sin los comportamientos declarados
 * uno por uno ni la agenda (menos tokens por consulta). */
async function prediagnostico(empresaId: string): Promise<Pre | null> {
  const completo = await prediagnosticoCompleto(empresaId);
  if (!completo) return null;
  const c = cacheLigero.get(empresaId);
  if (c) return c.pre;
  const pre = structuredClone(completo);
  for (const x of pre.comportamientos ?? []) delete x.declarados_por_la_empresa;
  delete pre.agenda;
  delete pre.documentos_analizados;
  cacheLigero.set(empresaId, { pre, leido: Date.now() });
  return pre;
}

function buscarComportamiento(pre: Pre, nombre = ""): Pre | undefined {
  const n = norm(nombre.split(":")[0]);
  const clave = ALIAS[n] ?? n;
  return pre.comportamientos.find((c: Pre) => norm(c.nombre) === clave);
}

/** Lo que el prediagnóstico dice de un comportamiento y rol. */
function contextoComportamiento(pre: Pre, comp: Pre, rol: Rol) {
  const rolGuia = { ejecutivos: "ejecutivos", gerentes: "gerentes", miembros: "miembros" }[rol];
  return {
    comportamiento: { id: comp.id, nombre: comp.nombre, principio: comp.principio, dimension_id: comp.dimension_id,
      definicion: comp.definicion },
    rol,
    prediagnostico_rol: comp.por_rol?.[rol],
    declarado_por_la_empresa: (comp.declarados_por_la_empresa ?? []).filter((d: Pre) => d.rol === rol),
    hallazgos_relacionados: (pre.hallazgos ?? []).filter((h: Pre) =>
      h.principio_id === comp.principio_id || (h.principio_id == null && (h.dimension_id === `D${comp.dimension_id}` || h.dimension_id?.includes("-")))),
    preguntas_guia_previas: (pre.guia ?? []).filter((g: Pre) => g.principio_id === comp.principio_id && (g.rol === rolGuia)),
    gaps: (pre.gaps ?? []).filter((g: Pre) => g.dimension_id === `D${comp.dimension_id}` || g.dimension_id?.includes("-")),
    sedes: pre.sedes,
  };
}

// ---------------------------------------------------------------- estado calculado (los números los hace el código)
function calcularEstado(pre: Pre, p: Peticion) {
  const porNombre = new Map<string, Pre>();
  for (const c of pre.comportamientos) porNombre.set(norm(c.nombre), c);
  const buscar = (nombre = "") => {
    const n = norm(nombre.split(":")[0]);
    return porNombre.get(ALIAS[n] ?? n);
  };

  const celdas = new Map<string, { valores: number[]; observaciones: string[]; asociados: Set<string> }>();
  const sinMapear = new Set<string>();
  for (const c of p.calificaciones) {
    const comp = buscar(c.comportamiento);
    if (!comp) { if (c.comportamiento) sinMapear.add(c.comportamiento); continue; }
    if (typeof c.valor !== "number") continue;
    const k = `${comp.id}|${rolDe(c.cargo)}`;
    const celda = celdas.get(k) ?? { valores: [], observaciones: [], asociados: new Set() };
    celda.valores.push(c.valor);
    if (c.observaciones) celda.observaciones.push(c.observaciones.slice(0, 150));
    if (c.asociado_id) celda.asociados.add(c.asociado_id);
    celdas.set(k, celda);
  }

  const evaluados: unknown[] = [];
  const pendientes: { comportamiento: string; id: string; dimension_id: string; rol: Rol; puntos_en_juego: number; estimado_documental: number | null; declarados_por_empresa: number; autoevaluacion: Record<string, number> }[] = [];
  const dispersion: unknown[] = [];
  const proyeccion: Record<string, number> = { "1": 0, "2": 0, "3": 0 };
  const documental: Record<string, number> = { "1": 0, "2": 0, "3": 0 };

  for (const comp of pre.comportamientos) {
    for (const rol of ROLES) {
      const r = comp.por_rol[rol];
      const est = r.estimado_documental ?? 0.35;
      documental[comp.dimension_id] += r.puntos_maximos * est;
      const celda = celdas.get(`${comp.id}|${rol}`);
      if (!celda) {
        proyeccion[comp.dimension_id] += r.puntos_maximos * est;
        pendientes.push({ comportamiento: comp.nombre, id: comp.id, dimension_id: comp.dimension_id, rol,
          puntos_en_juego: r.puntos_maximos, estimado_documental: r.estimado_documental,
          declarados_por_empresa: r.comportamientos_declarados ?? 0, autoevaluacion: r.autoevaluacion ?? {} });
        continue;
      }
      const prom = celda.valores.reduce((a, b) => a + b, 0) / celda.valores.length;
      const pct = ESCALA_PCT[Math.round(prom)] ?? 0;
      proyeccion[comp.dimension_id] += r.puntos_maximos * pct;
      const fila = {
        comportamiento: comp.nombre, id: comp.id, rol, n: celda.valores.length, personas: celda.asociados.size,
        promedio: +prom.toFixed(2), min: Math.min(...celda.valores), max: Math.max(...celda.valores),
        pct_observado: pct, estimado_documental: r.estimado_documental,
        diferencia_puntos: +((pct - est) * r.puntos_maximos).toFixed(1),
        observaciones: celda.observaciones.slice(-2),
        sin_observacion: celda.valores.length - celda.observaciones.length,
        declarados_por_empresa: r.comportamientos_declarados ?? 0,
      };
      evaluados.push(fila);
      if (fila.max - fila.min >= 2) dispersion.push({ comportamiento: comp.nombre, rol, valores: celda.valores });
    }
  }
  pendientes.sort((a, b) => b.puntos_en_juego - a.puntos_en_juego);

  const cobertura = Object.fromEntries(ROLES.map((rol) => {
    const hechos = pre.comportamientos.filter((c: Pre) => celdas.has(`${c.id}|${rol}`)).length;
    return [rol, `${hechos}/${pre.comportamientos.length}`];
  }));
  const r1 = (x: number) => +x.toFixed(1);
  return {
    total_calificaciones: p.calificaciones.length,
    cobertura_por_rol: cobertura,
    puntaje: {
      documental_D1_D3: Object.fromEntries(Object.entries(documental).map(([k, v]) => [k, r1(v)])),
      proyectado_con_lo_observado_D1_D3: Object.fromEntries(Object.entries(proyeccion).map(([k, v]) => [k, r1(v)])),
      resultados_documental: pre.prescore?.por_dimension?.D4,
      nota: "Proyectado = observado donde hay calificación + estimado documental donde no.",
    },
    evaluados,
    pendientes_mayor_impacto: pendientes.slice(0, 12),
    total_pendientes: pendientes.length,
    calificaciones_dispersas: dispersion,
    comportamientos_no_reconocidos: [...sinMapear],
  };
}

// ---------------------------------------------------------------- prompt
const INSTRUCCIONES = `Eres el asistente de un consultor de Lensys que hace en sitio un diagnóstico de madurez con el Modelo Shingo.
Tienes el prediagnóstico documental de la empresa y el estado de la evaluación, que la app calcula y te envía en cada consulta.

Tu trabajo es guiar al consultor:
- Qué observar o preguntar ahora en el comportamiento y rol que tiene abierto, usando la guía y los hallazgos del prediagnóstico.
- Dónde más evaluar: comportamientos y roles pendientes con más puntos en juego, y sedes, áreas o turnos sin cubrir según la agenda y los hallazgos.
- A quién más entrevistar o qué evidencia pedir para confirmar o refutar un hallazgo.
- Alertas: calificaciones que contradicen la evidencia documental o las observaciones, dispersión alta entre evaluaciones (sugiere una segunda opinión), calificaciones altas sin evidencia.

Reglas:
- Solo sugieres. Nunca decides ni cambias la calificación: el consultor califica.
- Usa únicamente los números del estado y del prediagnóstico; no inventes datos. Si falta información, dilo.
- Cita los hallazgos y gaps por su id (por ejemplo H07, G02) y las preguntas de la guía por su id.
- Responde en español, en texto plano sin markdown (sin asteriscos ni almohadillas). Usa viñetas con "•".
- Sé breve: máximo 180 palabras, salvo que el consultor pida detalle. Empieza por la acción más importante.
- La escala en sitio es 0-5 (0 = no se observa). Un nivel de diferencia mueve unos 20 puntos porcentuales del peso de ese rol.`;

// ---------------------------------------------------------------- análisis automático al guardar
const INSTRUCCIONES_ANALISIS = `${INSTRUCCIONES}

MODO ANÁLISIS: el consultor acaba de guardar una calificación. No te hizo una pregunta: analiza todos los datos y dile dónde evaluar después y por qué.
Devuelve de 3 a 5 prioridades, de la más a la menos importante. Para cada una indica el motivo:
- "sin_evidencia": no hay evidencia de que el comportamiento esté implementado (la empresa no declaró comportamientos para ese rol, su autoevaluación es roja, el estimado documental es bajo o las observaciones dicen que no se ve).
- "falta_informacion": hay pocas calificaciones o personas, observaciones vacías, un solo turno o sede, o la evidencia no alcanza para calificar con seguridad.
- "contradiccion": las calificaciones no coinciden entre sí, con el prediagnóstico o con las observaciones.
- "cobertura": comportamientos o roles sin evaluar con muchos puntos en juego.
No repitas una prioridad de las sugerencias anteriores si ya se atendió (ya tiene calificaciones nuevas); si sigue pendiente, puedes mantenerla.
"donde" es el lugar concreto (sede, área, turno o junta) tomado de la guía, la agenda o los hallazgos. "referencia" son los ids de hallazgos, gaps o preguntas de la guía que la sustentan.
Usa texto plano sin markdown.`;

const ESQUEMA_ANALISIS = {
  type: "object",
  properties: {
    resumen: { type: "string" },
    prioridades: {
      type: "array",
      items: {
        type: "object",
        properties: {
          comportamiento: { type: "string" },
          rol: { type: "string", enum: ["ejecutivos", "gerentes", "miembros"] },
          motivo: { type: "string", enum: ["sin_evidencia", "falta_informacion", "contradiccion", "cobertura"] },
          donde: { type: "string" },
          razon: { type: "string" },
          que_preguntar_u_observar: { type: "string" },
          referencia: { type: "string" },
        },
        required: ["comportamiento", "rol", "motivo", "donde", "razon", "que_preguntar_u_observar", "referencia"],
        additionalProperties: false,
      },
    },
  },
  required: ["resumen", "prioridades"],
  additionalProperties: false,
};

/** Últimas sugerencias guardadas de la empresa (para no repetirse). */
async function sugerenciasPrevias(empresaId: string) {
  const { data } = await supabase
    .from("asistente_sugerencias")
    .select("created_at, total_calificaciones, resumen, prioridades")
    .eq("empresa_id", empresaId)
    .order("created_at", { ascending: false })
    .limit(3);
  return data ?? [];
}

function sistemaConPrediagnostico(pre: Pre, instrucciones: string) {
  return [
    { type: "text" as const, text: instrucciones },
    // El prediagnóstico es estable por empresa: se cachea 1 hora, que
    // cubre las pausas normales entre consultas durante una visita.
    { type: "text" as const, text: "PREDIAGNÓSTICO DOCUMENTAL:\n" + JSON.stringify(pre), cache_control: { type: "ephemeral" as const, ttl: "1h" as const } },
  ];
}

// ---------------------------------------------------------------- guía y calificación por comportamiento
const ESCALA_TEXTO = `Escala de calificación en sitio (0-5), con los lentes Shingo:
0 = no se observa; no hay evidencia del comportamiento.
1 = infrecuente o raro, iniciado, apático, aislado.
2 = por evento o irregular, experimental, compromiso individual, en silos.
3 = frecuente y común, repetible, compromiso local, en una operación o función.
4 = consistente, establecido y estable, compromiso amplio, en múltiples procesos.
5 = constante y uniforme, culturalmente arraigado, compromiso total, en toda la empresa.`;

const INSTRUCCIONES_GUIA = `Eres analista y consultor de Lensys en un diagnóstico Shingo en sitio. La empresa compite por el Shingo Prize y ya tiene su prediagnóstico (evaluación documental).
El consultor va a evaluar un comportamiento con una persona (te doy su rol y su puesto). Prepárale una guía breve y práctica, como la daría un evaluador con experiencia:
- contexto_previo: 1 o 2 frases con lo que dice el prediagnóstico de este comportamiento y rol (qué declaró la empresa, su autoevaluación, el estimado documental y el hallazgo previo a confirmar o refutar).
- preguntas: 3 o 4 preguntas cortas y directas, en segunda persona, adaptadas al puesto (por ejemplo: "¿Cómo haces que el desarrollo de tu gente sea prioridad y no solo tema de RH?"). Primero las que validan hallazgos previos. "referencia" = ids de hallazgos, gaps o preguntas previas que valida, o vacío.
- pide: la evidencia concreta que debe pedir (documentos, registros, cifras) para sustentar la calificación.
- escucha_verde: la señal de que el comportamiento está vivo (por ejemplo: lo menciona solo, da cifras y lo revisa en su rutina).
- escucha_rojo: la señal de alerta (por ejemplo: "eso lo ve RH" o habla de cursos sin datos).
- despues_sigue: a quién conviene entrevistar después para contrastar lo que diga esta persona (puesto o área, nunca nombres).
Usa solo la información dada; si algo no está, no lo inventes. Español, texto plano sin markdown.`;

const ESQUEMA_GUIA = {
  type: "object",
  properties: {
    contexto_previo: { type: "string" },
    preguntas: {
      type: "array",
      items: {
        type: "object",
        properties: { texto: { type: "string" }, referencia: { type: "string" } },
        required: ["texto", "referencia"],
        additionalProperties: false,
      },
    },
    pide: { type: "string" },
    escucha_verde: { type: "string" },
    escucha_rojo: { type: "string" },
    despues_sigue: { type: "string" },
  },
  required: ["contexto_previo", "preguntas", "pide", "escucha_verde", "escucha_rojo", "despues_sigue"],
  additionalProperties: false,
};

const INSTRUCCIONES_CALIFICAR = `Eres analista y consultor de Lensys en un diagnóstico Shingo en sitio. La empresa compite por el Shingo Prize.
El consultor evaluó un comportamiento con un rol y te pasa sus notas (lo que observó y lo que le respondieron). Con esas notas, el prediagnóstico y la guía:
- Propón una calificación de 0 a 5 con la escala de abajo y justifícala con lo que dicen las notas, lente por lente (frecuencia, duración, intensidad, alcance).
- Indica tu confianza (alta, media o baja). Si las notas no alcanzan para calificar con seguridad, dilo en "falta_informacion" y propone qué preguntar o ver.
- Extrae los hallazgos: fortaleza, oportunidad, brecha (algo que debería existir y no se vio) o inconsistencia (contradice lo declarado en el prediagnóstico). Cada uno con un título corto, una descripción y la evidencia de las notas que lo sustenta. Si confirma o refuta un hallazgo previo, menciónalo por su id.
La calificación final la decide el consultor: tú solo propones. No inventes hechos que no estén en las notas.
Español, texto plano sin markdown.

${ESCALA_TEXTO}`;

const ESQUEMA_CALIFICAR = {
  type: "object",
  properties: {
    calificacion_sugerida: { type: "integer", enum: [0, 1, 2, 3, 4, 5] },
    confianza: { type: "string", enum: ["alta", "media", "baja"] },
    justificacion: { type: "string" },
    lentes: {
      type: "object",
      properties: {
        frecuencia: { type: "string" }, duracion: { type: "string" },
        intensidad: { type: "string" }, alcance: { type: "string" },
      },
      required: ["frecuencia", "duracion", "intensidad", "alcance"],
      additionalProperties: false,
    },
    falta_informacion: { type: "string" },
    hallazgos: {
      type: "array",
      items: {
        type: "object",
        properties: {
          tipo: { type: "string", enum: ["fortaleza", "oportunidad", "brecha", "inconsistencia"] },
          titulo: { type: "string" },
          descripcion: { type: "string" },
          evidencia: { type: "string" },
        },
        required: ["tipo", "titulo", "descripcion", "evidencia"],
        additionalProperties: false,
      },
    },
  },
  required: ["calificacion_sugerida", "confianza", "justificacion", "lentes", "falta_informacion", "hallazgos"],
  additionalProperties: false,
};

/** Llamada con salida JSON validada por esquema. Devuelve null si no se pudo. */
async function pedirJson(instrucciones: string, contenido: string, esquema: Record<string, unknown>, maxTokens = 6000) {
  const resp = await anthropic.messages.create({
    model: MODELO,
    max_tokens: maxTokens,
    output_config: { effort: "medium", format: { type: "json_schema", schema: esquema } },
    system: instrucciones,
    messages: [{ role: "user", content: contenido }],
  });
  if (resp.stop_reason === "refusal" || resp.stop_reason === "max_tokens") return null;
  const texto = resp.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("");
  try {
    return JSON.parse(texto);
  } catch {
    return null;
  }
}

// ---------------------------------------------------------------- handler
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  let p: Peticion;
  try {
    p = await req.json();
  } catch {
    return json({ error: "Cuerpo inválido" }, 400);
  }
  const analisis = p.modo === "analisis";
  const porComportamiento = p.modo === "guia" || p.modo === "calificar" || p.modo === "guardar_hallazgos";
  if (!p.empresaId || (!analisis && !porComportamiento && (!Array.isArray(p.mensajes) || p.mensajes.length === 0))) {
    return json({ error: "Faltan empresaId o mensajes" }, 400);
  }

  if (p.modo === "guardar_hallazgos") {
    const filas = (p.hallazgos ?? []).filter((h) => h?.titulo).map((h) => ({
      empresa_id: p.empresaId,
      calificacion_id: p.calificacionId ?? null,
      asociado_id: p.asociadoId ?? null,
      dimension_id: p.actual?.dimensionId ?? null,
      principio: p.actual?.principio ?? null,
      comportamiento: p.actual?.comportamiento ?? null,
      cargo: p.actual?.cargo ?? null,
      tipo: h.tipo,
      titulo: h.titulo,
      descripcion: h.descripcion,
      evidencia: h.evidencia ?? null,
    }));
    if (filas.length === 0) return json({ guardados: 0 });
    const { error } = await supabase.from("hallazgos_evaluacion").insert(filas);
    if (error) {
      console.error(error.message);
      return json({ error: "No se pudieron guardar los hallazgos." }, 500);
    }
    return json({ guardados: filas.length });
  }

  if (p.modo === "guia" || p.modo === "calificar") {
    const completo = await prediagnosticoCompleto(p.empresaId);
    if (!completo) {
      return json({ error: "Esta empresa no tiene prediagnóstico cargado (documentos_evaluacion/preassessment/" + p.empresaId + ".json)." }, 404);
    }
    const comp = buscarComportamiento(completo, p.actual?.comportamiento);
    if (!comp) return json({ error: `No reconozco el comportamiento "${p.actual?.comportamiento}".` }, 400);
    const rol = rolDe(p.actual?.cargo);
    const ctx = contextoComportamiento(completo, comp, rol);
    try {
      if (p.modo === "guia") {
        // La guía de un comportamiento, rol y puesto se genera una vez por empresa.
        const puesto = norm((p.actual as Pre)?.puesto ?? "") || rol;
        const { data: previa } = await supabase.from("asistente_guias").select("guia")
          .eq("empresa_id", p.empresaId).eq("comportamiento", comp.nombre).eq("rol", rol).eq("puesto", puesto).maybeSingle();
        if (previa?.guia) return json(previa.guia);
        const guia = await pedirJson(INSTRUCCIONES_GUIA,
          `PERSONA A ENTREVISTAR: rol ${rol}, puesto "${(p.actual as Pre)?.puesto ?? "no indicado"}"\n\n` +
          "PREDIAGNÓSTICO DE ESTE COMPORTAMIENTO Y ROL:\n" + JSON.stringify(ctx), ESQUEMA_GUIA);
        if (!guia) return json({ error: "No pude preparar la guía. Intenta de nuevo." }, 502);
        const { error } = await supabase.from("asistente_guias")
          .upsert({ empresa_id: p.empresaId, comportamiento: comp.nombre, rol, puesto, guia },
            { onConflict: "empresa_id,comportamiento,rol,puesto" });
        if (error) console.error("No se guardó la guía:", error.message);
        return json(guia);
      }
      if (!p.notas || p.notas.trim().length < 10) {
        return json({ error: "Escribe primero tus notas: lo que observaste y lo que te respondieron." }, 400);
      }
      const contenido = `PREDIAGNÓSTICO DE ESTE COMPORTAMIENTO Y ROL:\n${JSON.stringify(ctx)}\n\n` +
        `GUÍA QUE SE LE DIO AL CONSULTOR:\n${JSON.stringify(p.guia ?? null)}\n\n` +
        `CALIFICACIÓN QUE TIENE EN PANTALLA: ${p.actual?.calificacionPropuesta ?? "sin calificar"}\n` +
        `SISTEMAS QUE SELECCIONÓ: ${JSON.stringify((p.actual as Pre)?.sistemas ?? [])}\n\n` +
        `NOTAS DEL CONSULTOR:\n${p.notas.slice(0, 6000)}`;
      const r = await pedirJson(INSTRUCCIONES_CALIFICAR, contenido, ESQUEMA_CALIFICAR);
      if (!r) return json({ error: "No pude analizar las notas. Intenta de nuevo." }, 502);
      return json(r);
    } catch (e) {
      console.error(e);
      return json({ error: "El asistente no está disponible en este momento." }, 502);
    }
  }

  const pre = await prediagnostico(p.empresaId);
  if (!pre) {
    return json({ respuesta: "Esta empresa no tiene prediagnóstico cargado (documentos_evaluacion/preassessment/" + p.empresaId +
      ".json). Puedo ayudarte solo con la guía general del modelo." });
  }
  const estado = calcularEstado(pre, { ...p, calificaciones: p.calificaciones ?? [] });

  try {
    if (analisis) {
      const previas = await sugerenciasPrevias(p.empresaId);
      const contexto = `ESTADO DE LA EVALUACIÓN (calculado por la app):\n${JSON.stringify(estado)}\n\n` +
        `CALIFICACIÓN RECIÉN GUARDADA: ${JSON.stringify(p.actual ?? {})}\n\n` +
        `SUGERENCIAS ANTERIORES (de la más reciente a la más antigua):\n${JSON.stringify(previas)}\n\n` +
        "Analiza los datos y dime dónde evaluar después y por qué.";
      const resp = await anthropic.messages.create({
        model: MODELO,
        max_tokens: 6000,
        output_config: { effort: "medium", format: { type: "json_schema", schema: ESQUEMA_ANALISIS } },
        system: sistemaConPrediagnostico(pre, INSTRUCCIONES_ANALISIS),
        messages: [{ role: "user", content: contexto }],
      });
      if (resp.stop_reason === "refusal" || resp.stop_reason === "max_tokens") {
        return json({ error: "No pude completar el análisis. Intenta de nuevo." }, 502);
      }
      const texto = resp.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("");
      let resultado: { resumen: string; prioridades: unknown[] };
      try {
        resultado = JSON.parse(texto);
        if (typeof resultado.resumen !== "string" || !Array.isArray(resultado.prioridades)) throw new Error("forma");
      } catch {
        return json({ error: "El análisis llegó incompleto. Intenta de nuevo." }, 502);
      }
      const { error } = await supabase.from("asistente_sugerencias").insert({
        empresa_id: p.empresaId,
        total_calificaciones: estado.total_calificaciones,
        resumen: resultado.resumen,
        prioridades: resultado.prioridades,
        calificacion_guardada: p.actual ?? null,
      });
      if (error) console.error("No se guardó la sugerencia:", error.message);
      return json({ ...resultado, cobertura_por_rol: estado.cobertura_por_rol, puntaje: estado.puntaje });
    }

    const historial = p.mensajes.slice(-12).map((m) => ({ role: m.rol, content: m.texto }));
    const ultimo = historial.pop()!;
    const contexto = `ESTADO DE LA EVALUACIÓN (calculado por la app):\n${JSON.stringify(estado)}\n\n` +
      `PANTALLA ABIERTA: ${JSON.stringify(p.actual ?? {})}\n\nCONSULTA DEL CONSULTOR: ${ultimo.content}`;
    const resp = await anthropic.messages.create({
      model: MODELO,
      max_tokens: 4000,
      output_config: { effort: "medium" },
      system: sistemaConPrediagnostico(pre, INSTRUCCIONES),
      messages: [...historial, { role: "user", content: contexto }],
    });
    if (resp.stop_reason === "refusal") {
      return json({ respuesta: "No pude responder esa consulta. Reformúlala, por favor." });
    }
    const texto = resp.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("\n").trim();
    return json({ respuesta: texto, estado: { cobertura_por_rol: estado.cobertura_por_rol, puntaje: estado.puntaje } });
  } catch (e) {
    console.error(e);
    return json({ error: "El asistente no está disponible en este momento." }, 502);
  }
});
