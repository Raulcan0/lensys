-- Permite volver a subir un documento con el mismo nombre (subida con
-- reemplazo): Storage necesita permiso de actualización además de inserción.
drop policy if exists "documentos_evaluacion actualizar" on storage.objects;
create policy "documentos_evaluacion actualizar" on storage.objects
  for update to authenticated
  using (bucket_id = 'documentos_evaluacion')
  with check (bucket_id = 'documentos_evaluacion');
