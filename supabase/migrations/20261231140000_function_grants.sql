-- Droits de l'Edge Function create-driver, qui agit avec la clé secrète
-- (rôle service_role). Sans l'option « Grant API access to new tables
-- automatically », ce rôle n'a aucun droit sur les tables : on accorde
-- seulement ce dont la fonction a besoin.
grant usage on schema public to service_role;
grant select on public.profiles to service_role;
grant insert (id, role, insurer_id, must_change_password)
  on public.profiles to service_role;
