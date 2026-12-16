# HakiOS sur Google Pixel 8 Pro (husky)

Notes de travail et correctifs pour faire tourner HakiOS — le noyau XNU porté et le système de l'iPhone 13 mini
(iOS 16.6.1, arm64e) — sur un **Google Pixel 8 Pro** (husky, Tensor G3 / zuma).

Ce dépôt part du projet [HakiOS](https://github.com/Martinvlba/hakios-xnu-kernel), qui gère déjà les Pixel 8 et 8a
(shiba, akita). Il contient uniquement des correctifs à appliquer par-dessus, avec le journal du portage.

## État (décembre 2026)

| Élément | État |
|---|---|
| Démarrage iOS depuis Android (app « Démarrer iOS », slot boot_a) | ✅ |
| Écran, tactile, clavier | ✅ |
| Stockage UFS, /var persistant, Sileo | ✅ |
| USB (usbmux, AFC) | ✅ |
| Wi-Fi | ✅ |
| Batterie, son | ✅ |
| Lampe torche | ✅ |
| App Appareil photo (icône, aperçu, déclencheur à 1×) | ✅ |
| Écran toujours allumé (horloge à chaque minute, dalle en mode basse consommation à 1 Hz, 10 nits) | ✅ |
| Capteurs de l'AoC (proximité, lumière, accéléromètre) ; dalle éteinte quand le capteur de proximité est couvert pendant l'écran toujours allumé | ✅ testé avec un signal simulé, pas encore à la main |
| Caméra ultra grand-angle : aperçu, mise au point, couleurs, photos à 1× | ✅ |
| Caméra principale | 🚧 le capteur répond et prend toute sa configuration, mais ne démarre pas son flux (images 53 à 68) |
| Selfie, téléobjectif | ⏳ traces Android relevées, pas commencés |
| App Store | ❌ hors du périmètre |

Le détail, essai par essai, est dans [RAPPORT.md](RAPPORT.md). Voir aussi [PHASE0.md](PHASE0.md) et [BOOT1.md](BOOT1.md).

## Contenu

- `*.patch` : correctifs pour l'arbre HakiOS (`git apply` à la racine), `husky-*` pour l'appareil, `kernel-*` pour le
  noyau et le système commun.
- `dualboot/` : module et app Android « Démarrer iOS » (sources seulement).
- `compteur/` : petite app iOS de test.
- `tools/`, `outils/` : scripts d'aide (lecture HFS, tables de partitions).
- `releve/`, `premier-boot/` : relevés du téléphone et journal du premier démarrage.

## Ce qui n'est PAS ici

- Aucun firmware (Google, Broadcom, Cirrus, Mali, AoC) : chacun l'extrait de son propre téléphone
  (`/vendor/firmware`), comme l'explique le projet HakiOS.
- Aucun binaire ni image système d'Apple.
- Aucune donnée propre à un appareil (numéros de série, ECID, adresses MAC, arbre de périphériques, réseau Wi-Fi).

## Licences

Mêmes licences que HakiOS : APSL 2.0 pour ce qui touche le noyau XNU et `drivers/`, MIT pour le reste
(voir le fichier `LICENSE` du projet HakiOS). Les informations matérielles viennent de l'observation du
téléphone sous Android (traces de registres, arbre de périphériques), pas du code des pilotes Google.

Projet de recherche indépendant, sans lien avec Apple ni Google. « iPhone », « iOS » et « Pixel » sont des marques de leurs propriétaires.
