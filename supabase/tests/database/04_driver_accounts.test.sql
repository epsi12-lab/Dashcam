begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

insert into public.insurers (id, name) values
  ('a0000000-0000-0000-0000-000000000000', 'Compagnie A');
insert into auth.users (id, email, encrypted_password) values
  ('d1000000-0000-0000-0000-000000000000', 'nouveau@a.fr', 'temporaire'),
  ('d2000000-0000-0000-0000-000000000000', 'autre@a.fr', 'temporaire');
insert into public.profiles (id, role, insurer_id, must_change_password) values
  ('d1000000-0000-0000-0000-000000000000', 'driver', 'a0000000-0000-0000-0000-000000000000', true),
  ('d2000000-0000-0000-0000-000000000000', 'driver', 'a0000000-0000-0000-0000-000000000000', true);

select col_default_is('public', 'profiles', 'must_change_password', 'false',
  'TI-12 : un profil existant n''a pas à changer son mot de passe');

-- Une modification qui ne touche pas le mot de passe laisse l'obligation.
update auth.users set email = 'autre2@a.fr' where id = 'd2000000-0000-0000-0000-000000000000';
select is((select must_change_password from public.profiles
           where id = 'd2000000-0000-0000-0000-000000000000'), true,
  'TI-12 : changer l''email ne lève pas l''obligation');

-- Le changement du mot de passe lève l'obligation.
update auth.users set encrypted_password = 'definitif' where id = 'd1000000-0000-0000-0000-000000000000';
select is((select must_change_password from public.profiles
           where id = 'd1000000-0000-0000-0000-000000000000'), false,
  'TI-12 : changer le mot de passe lève l''obligation');

-- Le conducteur ne peut pas lever l'obligation sans changer son mot de passe.
select set_config('request.jwt.claims', '{"sub":"d2000000-0000-0000-0000-000000000000","role":"authenticated"}', true);
set local role authenticated;

select throws_like($$
  update public.profiles set must_change_password = false
  where id = 'd2000000-0000-0000-0000-000000000000'
$$, 'permission denied%', 'TI-12 : un conducteur ne peut pas lever l''obligation lui-même');

select throws_like($$
  insert into public.profiles (id, role, insurer_id)
  values ('d3000000-0000-0000-0000-000000000000', 'agent', 'a0000000-0000-0000-0000-000000000000')
$$, 'permission denied%', 'TI-12 : un client ne peut pas créer de profil, seule la fonction le peut');

select * from finish();
rollback;
