-- Sugerencias del asistente de evaluación (una fila por análisis automático).
-- Solo la escribe y lee la función asistente-evaluacion (service role); la app
-- no accede directo, por eso RLS queda activo sin políticas.
create table if not exists public.asistente_sugerencias (
  id uuid primary key default gen_random_uuid(),
  empresa_id text not null,
  created_at timestamptz not null default now(),
  total_calificaciones int not null default 0,
  resumen text not null,
  prioridades jsonb not null default '[]'::jsonb,
  calificacion_guardada jsonb
);
create index if not exists asistente_sugerencias_empresa_idx
  on public.asistente_sugerencias (empresa_id, created_at desc);
alter table public.asistente_sugerencias enable row level security;

-- Guía generada por comportamiento, rol y puesto (una por empresa, para no pagarla dos veces).
create table if not exists public.asistente_guias (
  empresa_id text not null,
  comportamiento text not null,
  rol text not null,
  puesto text not null default '',
  guia jsonb not null,
  created_at timestamptz not null default now(),
  primary key (empresa_id, comportamiento, rol, puesto)
);
alter table public.asistente_guias enable row level security;

-- Hallazgos de la evaluación en sitio (los que el consultor acepta al guardar).
create table if not exists public.hallazgos_evaluacion (
  id uuid primary key default gen_random_uuid(),
  empresa_id text not null,
  calificacion_id text,
  asociado_id text,
  dimension_id text,
  principio text,
  comportamiento text,
  cargo text,
  tipo text not null check (tipo in ('fortaleza', 'oportunidad', 'brecha', 'inconsistencia')),
  titulo text not null,
  descripcion text not null,
  evidencia text,
  created_at timestamptz not null default now()
);
create index if not exists hallazgos_evaluacion_empresa_idx
  on public.hallazgos_evaluacion (empresa_id, comportamiento, cargo);
alter table public.hallazgos_evaluacion enable row level security;

-- Prereporte generado por la IA a partir de los documentos de la empresa.
-- La app lee el estado y el resultado; solo la función prediagnostico-ia escribe.
create table if not exists public.prediagnosticos (
  empresa_id text primary key,
  estado text not null default 'pendiente' check (estado in ('pendiente', 'analizando', 'listo', 'error')),
  progreso text,
  documentos jsonb,
  resultado jsonb,
  error text,
  actualizado timestamptz not null default now()
);
alter table public.prediagnosticos enable row level security;
drop policy if exists "prediagnosticos lectura" on public.prediagnosticos;
create policy "prediagnosticos lectura" on public.prediagnosticos
  for select to authenticated using (true);

-- Bucket privado para los documentos que entrega cada empresa y su prereporte.
insert into storage.buckets (id, name, public)
values ('documentos_evaluacion', 'documentos_evaluacion', false)
on conflict (id) do nothing;
drop policy if exists "documentos_evaluacion leer" on storage.objects;
create policy "documentos_evaluacion leer" on storage.objects
  for select to authenticated using (bucket_id = 'documentos_evaluacion');
drop policy if exists "documentos_evaluacion subir" on storage.objects;
create policy "documentos_evaluacion subir" on storage.objects
  for insert to authenticated with check (bucket_id = 'documentos_evaluacion');
drop policy if exists "documentos_evaluacion borrar" on storage.objects;
create policy "documentos_evaluacion borrar" on storage.objects
  for delete to authenticated using (bucket_id = 'documentos_evaluacion');

-- La app muestra en el prereporte los hallazgos del diagnóstico en sitio.
drop policy if exists "hallazgos_evaluacion lectura" on public.hallazgos_evaluacion;
create policy "hallazgos_evaluacion lectura" on public.hallazgos_evaluacion
  for select to authenticated using (true);
