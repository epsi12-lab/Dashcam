-- Empreinte du contenu de chaque seconde (image et son) d'un segment, calculée par
-- l'encodeur à partir de la table des échantillons du MP4. Elle permet au
-- décodeur de localiser une modification. Facultative : les anciennes
-- empreintes et les fichiers illisibles comme MP4 n'en ont pas.
alter table public.fingerprints
  add column second_hashes text[]
  constraint fingerprints_second_hashes_format check (
    second_hashes is null
    or (
      cardinality(second_hashes) between 1 and 60
      and array_to_string(second_hashes, ',') ~ '^[0-9a-f]{64}(,[0-9a-f]{64})*$'
    )
  );

-- Envoyée avec l'empreinte, puis figée comme elle : aucun droit de
-- modification n'est accordé sur cette colonne.
grant insert (second_hashes) on public.fingerprints to authenticated;
