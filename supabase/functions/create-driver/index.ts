// Création d'un compte conducteur par un agent de l'assureur.
//
// Le décodeur n'envoie que le jeton de session de l'agent. La clé secrète,
// qui permet de créer un compte, ne quitte jamais cette fonction.
// Le jeton est vérifié ici auprès de Supabase Auth (verify_jwt = false
// dans config.toml), ce qui fonctionne avec les anciennes clés JWT comme
// avec les nouvelles clés asymétriques.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { normalizeEmail, temporaryPassword } from './password.ts';

const cors = {
  'Access-Control-Allow-Origin': Deno.env.get('ALLOWED_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function reply(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });
}

/** Clé secrète par défaut, ou l'ancienne clé service_role à défaut. */
function secretKey(): string {
  const keys = Deno.env.get('SUPABASE_SECRET_KEYS');
  if (keys) {
    const key = JSON.parse(keys)['default'];
    if (key) return key;
  }
  return Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return reply({ error: 'method_not_allowed' }, 405);

  const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '');
  if (!token) return reply({ error: 'unauthorized' }, 401);

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, secretKey(), {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // 1. L'appelant est un utilisateur connecté...
  const { data: caller, error: authError } = await admin.auth.getUser(token);
  if (authError || !caller.user) return reply({ error: 'unauthorized' }, 401);

  // 2. ... et c'est un agent : le conducteur est créé dans sa compagnie.
  const { data: agent, error: profileReadError } = await admin
    .from('profiles')
    .select('role, insurer_id')
    .eq('id', caller.user.id)
    .maybeSingle();
  if (profileReadError) {
    // Erreur de la base (droits, réseau) : ce n'est pas un refus de rôle.
    console.error('lecture du profil', profileReadError.message);
    return reply({ error: 'create_failed' }, 500);
  }
  if (agent?.role !== 'agent') return reply({ error: 'forbidden' }, 403);

  let email: string | null;
  try {
    email = normalizeEmail((await req.json())?.email);
  } catch {
    email = null;
  }
  if (!email) return reply({ error: 'invalid_email' }, 400);

  const password = temporaryPassword();
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
  });
  if (createError || !created.user) {
    console.error('création du compte', createError?.message);
    const exists = createError?.code === 'email_exists' || createError?.status === 422;
    return reply({ error: exists ? 'email_exists' : 'create_failed' }, exists ? 409 : 500);
  }

  const { error: profileError } = await admin.from('profiles').insert({
    id: created.user.id,
    role: 'driver',
    insurer_id: agent.insurer_id,
    must_change_password: true,
  });
  if (profileError) {
    // Pas de compte sans profil : il serait inutilisable.
    console.error('création du profil', profileError.message);
    await admin.auth.admin.deleteUser(created.user.id);
    return reply({ error: 'create_failed' }, 500);
  }

  // Le mot de passe temporaire n'est renvoyé qu'une fois, ici, et n'est
  // conservé nulle part en clair.
  return reply({ email, temporaryPassword: password }, 201);
});
