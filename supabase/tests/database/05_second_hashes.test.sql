begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

insert into public.insurers (id, name) values
  ('a0000000-0000-0000-0000-000000000000', 'Compagnie A');
insert into auth.users (id, email) values
  ('d1000000-0000-0000-0000-000000000000', 'conducteur1@a.fr');
insert into public.profiles (id, role, insurer_id) values
  ('d1000000-0000-0000-0000-000000000000', 'driver', 'a0000000-0000-0000-0000-000000000000');
insert into public.devices (id, owner_id) values
  ('e1000000-0000-0000-0000-000000000000', 'd1000000-0000-0000-0000-000000000000');

select set_config('request.jwt.claims', '{"sub":"d1000000-0000-0000-0000-000000000000","role":"authenticated"}', true);
set local role authenticated;

select lives_ok($$
  insert into public.fingerprints (device_id, seq, segment_hash, started_at, ended_at, second_hashes)
  values ('e1000000-0000-0000-0000-000000000000', 1, repeat('a', 64),
          now() - interval '10 seconds', now(),
          array[repeat('b', 64), repeat('c', 64)])
$$, 'TI-13 : un conducteur envoie les empreintes par seconde avec son empreinte');

select lives_ok($$
  insert into public.fingerprints (device_id, seq, segment_hash, prev_hash, started_at, ended_at)
  values ('e1000000-0000-0000-0000-000000000000', 2, repeat('d', 64), repeat('a', 64),
          now(), now() + interval '10 seconds')
$$, 'TI-13 : les empreintes par seconde restent facultatives');

select throws_like($$
  insert into public.fingerprints (device_id, seq, segment_hash, prev_hash, started_at, ended_at, second_hashes)
  values ('e1000000-0000-0000-0000-000000000000', 3, repeat('e', 64), repeat('d', 64),
          now() + interval '10 seconds', now() + interval '20 seconds',
          array['pas un hash'])
$$, '%fingerprints_second_hashes_format%', 'TI-13 : une empreinte par seconde mal formée est refusée');

select throws_like($$
  insert into public.fingerprints (device_id, seq, segment_hash, prev_hash, started_at, ended_at, second_hashes)
  values ('e1000000-0000-0000-0000-000000000000', 3, repeat('e', 64), repeat('d', 64),
          now() + interval '10 seconds', now() + interval '20 seconds',
          array_fill(repeat('f', 64), array[61]))
$$, '%fingerprints_second_hashes_format%', 'TI-13 : au plus 60 empreintes par seconde');

select throws_like($$
  update public.fingerprints set second_hashes = array[repeat('0', 64)]
$$, 'permission denied%', 'TI-13 : les empreintes par seconde ne peuvent pas être modifiées');

reset role;
select * from finish();
rollback;
