# Documentation de PreuvCam

| Dossier | Contenu |
| --- | --- |
| `architecture/` | Schéma de la base de données : source PlantUML (`schema_bd.puml`) et image générée (`schema_bd.png`) |
| `captures/` | Captures d'écran de PreuvCam et de PreuvCam Assureur, numérotées dans l'ordre de la démonstration |
| `rapport/` | Rapport du projet : source AsciiDoc (`rapport.adoc`) et version PDF |

Le PDF est généré à partir de la source avec Asciidoctor. Pour régénérer
l'image du schéma après une modification de la base :
`plantuml docs/architecture/schema_bd.puml`.

Le [README du dépôt](../README.md) décrit l'installation, la configuration et
le déploiement.
