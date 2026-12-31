# PreuvCam

PreuvCam est une dashcam à preuve d'intégrité, réalisée pour le cours de Cloud Computing du Master MIAGE (Université de Haute-Alsace, 2026).

Le téléphone du conducteur filme la route en segments de 10 secondes. Pour chaque segment, il calcule une empreinte SHA-256, la chaîne à l'empreinte précédente et l'envoie dans le cloud. Les vidéos restent sur le téléphone. Après un accident, le conducteur transmet les segments utiles à son assureur, qui vérifie dans le cloud qu'ils n'ont pas été modifiés, qu'aucun segment ne manque, à quel moment chacun a été filmé et s'ils ont été envoyés à temps.

Le projet comprend deux applications :

| Application | Utilisateur | Plateforme |
| --- | --- | --- |
| PreuvCam | Le conducteur | Android |
| PreuvCam Assureur | L'agent de la compagnie d'assurance | Navigateur web, ordinateur ou téléphone |

Démonstration du décodeur : [epsi12-lab.github.io/Dashcam](https://epsi12-lab.github.io/Dashcam/) (comptes de démonstration sur demande).

## Architecture

```
Téléphone Android (PreuvCam)          Supabase (cloud, Paris)       Navigateur (PreuvCam Assureur)
 caméra, segments de 10 s     ──▶   PostgreSQL + RLS          ◀──   vérification des vidéos
 SHA-256, chaînage, file locale      Auth, temps réel, pg_cron        suivi en direct
 rétention locale, export            purge des empreintes             gel des empreintes
```

Seules les empreintes (quelques centaines d'octets par segment) passent par le réseau. Les vidéos ne quittent le téléphone que lorsque le conducteur les exporte. Le décodeur calcule les empreintes des fichiers reçus dans le navigateur, sans les envoyer nulle part.

![Schéma de la base de données](docs/architecture/schema_bd.png)

## Organisation du dépôt

| Dossier | Contenu |
| --- | --- |
| `packages/dashcam_core` | Code Dart commun : hachage, nommage des segments, règles de vérification |
| `apps/encoder` | PreuvCam, l'application Android du conducteur (Flutter) |
| `apps/decoder` | PreuvCam Assureur, l'application web de l'assureur (Flutter Web) |
| `supabase` | Quatre migrations SQL (`supabase/migrations/`, appliquées dans l'ordre de leur horodatage), données de démonstration, tests pgTAP |
| `tools/demo_segments` | Simulateur qui produit des segments et leurs empreintes sans téléphone |
| `docs` | Schéma de la base, captures d'écran et rapport (voir [docs/README.md](docs/README.md)) |
| `.github/workflows` | Intégration continue et publication du décodeur |

## Prérequis

| Outil | Version |
| --- | --- |
| Flutter | 3.38.9 (Dart 3.10.8) |
| Supabase CLI | 3.0.0 |
| Docker | Docker Engine avec Docker Compose |
| Android | Un téléphone Android avec le débogage USB activé, et `adb` |
| Navigateur | Chrome ou Chromium |

Flutter, Dart et la Supabase CLI sont figés à ces versions, en local comme dans la CI. Docker, Android et le navigateur ne le sont pas : les versions récentes conviennent.

Le projet a été développé sous Ubuntu. iOS n'est pas pris en charge (pas de Mac pour compiler).

## Configuration

Chaque application lit sa configuration au moment de la compilation, dans un fichier `env/<nom>.json` passé avec `--dart-define-from-file`. Le dépôt ne fournit pas de modèle : la règle `apps/*/env/*.json` du `.gitignore` exclut ces fichiers, que vous créez vous-même.

| Variable | Application | Par défaut | Rôle |
| --- | --- | --- | --- |
| `SUPABASE_URL` | Les deux | `http://127.0.0.1:54321` (pile locale) | Adresse du projet Supabase |
| `SUPABASE_KEY` | Les deux | Aucune : l'application s'arrête au démarrage si elle manque | Clé publique (`sb_publishable_...`) |
| `PROFILE` | PreuvCam | `real` | `demo` réduit la rétention locale à 2 minutes |

PreuvCam (`apps/encoder/env/dev.json`) :

```json
{
  "SUPABASE_URL": "http://127.0.0.1:54321",
  "SUPABASE_KEY": "sb_publishable_...",
  "PROFILE": "demo"
}
```

PreuvCam Assureur (`apps/decoder/env/dev.json`) :

```json
{
  "SUPABASE_URL": "http://127.0.0.1:54321",
  "SUPABASE_KEY": "sb_publishable_..."
}
```

`dev.json` pointe vers la pile locale, `cloud.json` vers le projet Supabase hébergé (même format, avec l'URL et la clé du projet). La clé à utiliser est toujours la clé publique. La clé secrète ne doit jamais apparaître dans une application ni dans le dépôt.

Avec `PROFILE` à `demo`, seule la durée de conservation des vidéos change (2 minutes au lieu de 24 heures), pour que la purge soit visible pendant une démonstration. Le quota de 2 Go et la sauvegarde d'une séquence (60 secondes avant l'appui, 30 secondes après) restent les mêmes.

## Installation locale

### 1. Base de données

Le réseau Docker est limité à `127.0.0.1`, pour que les ports de Supabase ne soient pas exposés sur le réseau local (les ports publiés par Docker contournent le pare-feu `ufw`). Toutes les commandes qui lancent des conteneurs doivent recevoir l'option `--network-id`. Un alias évite de l'oublier :

```bash
# Une seule fois
docker network create -o 'com.docker.network.bridge.host_binding_ipv4=127.0.0.1' local-network
alias sb='supabase --network-id local-network'

# Démarrer Supabase, puis reconstruire la base à partir des migrations
sb start
sb db reset
```

`db reset` applique les migrations puis `supabase/seed.sql`, qui crée deux compagnies et quatre comptes :

| Compte | Rôle | Compagnie |
| --- | --- | --- |
| `conducteur1@alpha.test` | Conducteur | Assur Alpha |
| `conducteur2@alpha.test` | Conducteur | Assur Alpha |
| `agent@alpha.test` | Agent | Assur Alpha |
| `agent@beta.test` | Agent | Assur Beta |

Le mot de passe de démonstration local est défini dans `seed.sql`, et le simulateur le reçoit par la variable `DEMO_PASSWORD`. Il ne doit jamais être réutilisé dans le cloud. La clé publique locale s'affiche avec `supabase status`.

`sb stop` arrête la pile en conservant les données.

### 2. PreuvCam (téléphone)

```bash
cd apps/encoder
adb reverse tcp:54321 tcp:54321
flutter run --dart-define-from-file=env/dev.json
```

`adb reverse` permet au téléphone de joindre la pile locale par le câble USB. La configuration réseau qui autorise HTTP vers `127.0.0.1` n'existe que dans la version de débogage : la version de production n'accepte que HTTPS.

### 3. PreuvCam Assureur (navigateur)

```bash
cd apps/decoder
flutter run -d web-server --dart-define-from-file=env/dev.json
```

Ouvrez l'adresse affichée dans le terminal. L'option `web-server` évite un plantage de Chrome installé en snap. En mode `web-server`, les erreurs de l'application s'affichent dans la console du navigateur (F12), pas dans le terminal.

### 4. Simulateur (facultatif)

Pour tester le décodeur sans téléphone, le simulateur se connecte comme conducteur, enregistre un téléphone neuf, puis produit des segments factices (1 Mo de données aléatoires chacun) et envoie leurs empreintes au rythme d'un enregistrement réel :

```bash
cd tools/demo_segments
export DEMO_EMAIL=conducteur1@alpha.test
export DEMO_PASSWORD=...
dart run bin/demo_segments.dart --count 5                        # jeu normal
dart run bin/demo_segments.dart --count 5 --out demo_late --late  # dernier envoi retardé
```

| Option | Par défaut | Rôle |
| --- | --- | --- |
| `--count` | | Nombre de segments à produire |
| `--duration` | 10 | Durée d'un segment, en secondes |
| `--out` | `demo_videos` | Dossier des fichiers produits |
| `--late` | désactivée | Retarde l'envoi du dernier segment, pour déclencher l'alerte « Envoi différé » |

`DEMO_EMAIL` et `DEMO_PASSWORD` sont obligatoires. `SUPABASE_URL` et `SUPABASE_KEY` ont pour valeur par défaut la pile locale et sa clé publique de démonstration : définissez-les pour viser un autre projet. Les dossiers `demo_*` sont ignorés par Git.

## Tests

| Partie | Commande | Tests | Contenu |
| --- | --- | --- | --- |
| Code commun | `cd packages/dashcam_core && dart test` | 59 | Hachage, empreintes par seconde, nommage, verdicts, localisation d'une modification |
| PreuvCam | `cd apps/encoder && flutter test --exclude-tags integration` | 48 | File locale, envoi, rétention, export, période d'export, mot de passe, détection de choc |
| PreuvCam Assureur | `cd apps/decoder && flutter test --exclude-tags integration` | 12 | Service de vérification, création d'un conducteur |
| Base | `sb test db` | 38 | Contraintes, droits d'accès, purge, premier mot de passe, empreintes par seconde (pgTAP) |
| Fonction `create-driver` | `deno test supabase/functions/create-driver` | 3 | Mot de passe temporaire, adresse email |

Chaque application a aussi 6 tests d'intégration, dans `test/integration/`, étiquetés `integration`. Ils nécessitent la pile locale démarrée et se lancent avec `flutter test --tags integration`.

## Intégration et publication continues

| Workflow | Déclenchement | Jobs | Rôle |
| --- | --- | --- | --- |
| `ci.yml` | Chaque push sur `main` et chaque pull request | `core`, `database`, `encoder`, `decoder` | Analyse statique stricte et tests de chaque partie |
| `pages.yml` | Push sur `main` qui touche le décodeur, le code commun ou `pages.yml`, ou lancement manuel | `build`, `deploy` | Construction de PreuvCam Assureur et publication sur GitHub Pages |

Chaque workflow ne reçoit que les droits dont il a besoin. La publication suppose deux réglages du dépôt :

1. Dans `Settings`, puis `Pages`, la source est « GitHub Actions ».
2. Dans `Settings`, puis `Secrets and variables`, puis `Actions`, onglet `Variables`, les variables `SUPABASE_URL` et `SUPABASE_KEY` contiennent l'URL et la clé publique du projet cloud. Le job `build` les lit.

## Déploiement dans le cloud

1. Créez un projet sur [supabase.com](https://supabase.com), dans une région de l'Union européenne. À la création, décochez « Grant API access to new tables automatically » et cochez « Enable RLS on new tables automatically ».
2. Liez le dépôt et poussez les migrations, en simulant d'abord :

```bash
supabase login
supabase link --project-ref <référence-du-projet>
supabase db push --remote --dry-run
supabase db push --remote
```

Sans `--remote`, la CLI 3 vise la pile locale.

3. Déployez l'Edge Function de création des comptes conducteurs, et limitez les appels au site du décodeur :

```bash
supabase functions deploy create-driver
supabase secrets set ALLOWED_ORIGIN=https://epsi12-lab.github.io
```

La fonction lit la clé secrète dans les variables que Supabase lui fournit : elle n'est jamais copiée à la main. En local, `sb start` sert la fonction automatiquement.

4. Créez les agents : copiez `supabase/seed.sql` dans le SQL Editor du tableau de bord, remplacez le mot de passe de démonstration par un mot de passe propre au cloud, exécutez, puis fermez l'onglet sans l'enregistrer.
5. Créez `env/cloud.json` dans chaque application, avec l'URL et la clé publique du projet.

### PreuvCam, APK de production

1. Construisez l'APK, depuis `apps/encoder` :

```bash
flutter build apk --release --dart-define-from-file=env/cloud.json
```

Le fichier produit est `build/app/outputs/flutter-apk/app-release.apk`. Les fichiers `*.apk` sont ignorés par Git.

2. Installez-le sur le téléphone. Par câble : `adb install -r build/app/outputs/flutter-apk/app-release.apk`. Sans câble : copiez l'APK sur le téléphone (Google Drive, par exemple), ouvrez-le et autorisez l'installation d'applications de cette source.

3. Si une version de débogage est déjà installée, l'installation échoue pour cause de signature différente. Désinstallez-la d'abord avec `adb uninstall fr.uha.dashcam_encoder`. Cela efface aussi les vidéos et la file d'empreintes de cette version.

L'APK est signé avec la clé de débogage du modèle Flutter : c'est suffisant pour une démonstration, pas pour une publication sur le Play Store. Les mesures de performance doivent être faites avec cette version, nettement plus rapide que le mode debug.

### PreuvCam Assureur, sur GitHub Pages

Le décodeur est publié à l'adresse [epsi12-lab.github.io/Dashcam](https://epsi12-lab.github.io/Dashcam/). Le workflow `pages.yml` le construit et le publie automatiquement. Pour une construction manuelle :

```bash
cd apps/decoder
flutter build web --release --base-href /Dashcam/ \
  --dart-define=SUPABASE_URL=https://<référence>.supabase.co \
  --dart-define=SUPABASE_KEY=sb_publishable_...
```

L'option `--base-href` est indispensable, puisque le site est publié dans le sous-dossier `/Dashcam/`. La clé publique est visible dans le code publié, c'est prévu : les données sont protégées par la RLS, pas par le secret de cette clé. Après une nouvelle publication, un navigateur peut garder l'ancienne version en cache : faites un rechargement forcé (Ctrl+Maj+R).

## Documentation

Le dossier `docs/` contient le schéma de la base de données (source PlantUML et image), les captures d'écran des deux applications et le rapport du projet. Son contenu est décrit dans [docs/README.md](docs/README.md).

## Sécurité

Chaque table a la RLS activée, et les droits sont accordés colonne par colonne. Un conducteur n'insère que ses propres empreintes et ne peut pas fixer l'heure de réception, qui est attribuée par le serveur. Un agent ne voit que les téléphones et les empreintes de sa compagnie, y compris par le canal temps réel. Aucun rôle applicatif ne peut supprimer une empreinte, et le gel d'une empreinte par l'assureur est irréversible. Les empreintes non gelées sont purgées après 30 jours par une tâche `pg_cron`. Un agent crée les comptes conducteurs de sa compagnie depuis PreuvCam Assureur : l'Edge Function `create-driver` vérifie son jeton et son rôle, seule à détenir la clé secrète, et génère un mot de passe temporaire affiché une seule fois. Le conducteur doit le remplacer à sa première connexion ; l'obligation n'est levée que par la base, quand le mot de passe change réellement.

## Limites connues et évolutions

Chaque empreinte porte aussi l'empreinte du contenu de chaque seconde, image et son, lue dans la table des échantillons du MP4 sans décoder la vidéo. Quand un fichier est « Modifié », le décodeur distingue ainsi une retouche localisée (avec l'heure filmée des secondes touchées), une vidéo coupée, une vidéo réencodée, et un simple changement des métadonnées du conteneur. Il ne dit pas ce qui a été changé dans l'image : seule une analyse des images décodées le permettrait.

L'enregistrement s'arrête quand PreuvCam passe en arrière-plan : filmer en arrière-plan demanderait un service Android de premier plan. Une capture d'écran ou l'ouverture du volet de notifications ferme le segment en cours, puis l'enregistrement reprend seul. Après une absence de plus de 15 secondes, il faut toucher « Démarrer ». Environ une demi-seconde est perdue entre deux segments. Le débit vidéo est imposé par le profil du constructeur du téléphone, d'où un quota de 2 Go pour les vidéos locales. Un choc de plus de 25 m/s² (environ 2,5 g), mesuré par l'accéléromètre pendant l'enregistrement, sauvegarde la séquence comme le bouton ; ce seuil reste à calibrer sur route, et un téléphone mal fixé peut déclencher une sauvegarde à tort.

Les agents sont créés par l'opérateur de la plateforme ; les conducteurs, par l'agent de leur compagnie. Le mot de passe temporaire est transmis par l'agent lui-même, sans envoi d'email.

## Auteur

Bruce Tumpa Madila, M1 MIAGE, Université de Haute-Alsace, 2026.