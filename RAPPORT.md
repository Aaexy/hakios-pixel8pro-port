# HakiOS sur Pixel 8 Pro (husky) : état des lieux et point de départ

> **11 décembre 2026 : premier démarrage réussi.** Lancé en RAM, avec le noyau et `hello` précompilés, sous Android 16 :
> - U-Boot s'affiche sur l'écran hk3 ;
> - le chargeur démarre XNU ;
> - le noyau atteint l'espace utilisateur et affiche **« Hello from user space on Darwin! »**.
>
> Sous Android 16, ces lignes ont été lues sur une vidéo de l'écran. **Après le passage à Android 17, le même démarrage a été refait, cette fois avec son journal complet** : [premier-boot/journal-android17.txt](premier-boot/journal-android17.txt), identifiant ECID retiré.
>
> Les patchs à appliquer après les 7 premiers, dans l'ordre :
> 1. `husky-first-run.patch` : la preuve lue sur la vidéo ;
> 2. `husky-android17.patch` : `pkvm_guest_firmware` réservé aux deux emplacements vus selon la version d'Android ;
> 3. `husky-first-run-log.patch` : le journal complet.
>
> **Reste Android 17** : son bootloader garde le journal, et il fournit le firmware GPU r54p2 attendu par le pilote.

> **11 décembre 2026, plus tard : noyau compilé depuis les sources, tactile fonctionnel.**
>
> **Le noyau.** Il est compilé dans WSL avec les pilotes zuma, au commit **4914fab** du dépôt de base (celui du Pixel 8). Le dernier commit, 6cd8689, ne s'assemble pas : il vise iOS 27.
>
> **Ce qui fonctionne sous ce noyau :**
> - **Tactile (FTM5)** : puce 36 40, firmware 0083. Les doigts sont suivis, avec un rapport toutes les 6 ms pendant un glissé. Les axes correspondent à ceux de l'écran.
>   - La cause du blocage : la puce ignore le **2e octet de chaque transfert SPI**, donc chaque commande est envoyée avec un octet de bourrage.
>   - Journal : `boot-info/first-boot-2026-12-11-husky-touch.txt`.
> - **Écran** : allumé et rafraîchi sous le noyau, vérifié avec la barre de test `touch_bar=1`.
> - **Températures** : les 7 capteurs du SoC et les 8 thermistances sont lus.
> - **Boutons** : volume +, volume − et marche/arrêt fonctionnent. Chaque appui et chaque relâchement apparaissent dans le journal, dans l'ordre, sans en manquer ni en doubler (`boot-info/first-boot-2026-12-11-husky-buttons.txt`).
>
> - **Les 9 cœurs** : ils tournent avec `cpus=9`. Sans ce paramètre explicite, le chargeur n'en démarre qu'un seul. Les cœurs moyens et le gros cœur démarrent d'abord, les 4 petits 28 s plus tard, comme sur le Pixel 8. Aucune erreur pendant 60 s (`boot-info/first-boot-2026-12-11-husky-9cores.txt`).
>
> - **USB** (`usbmux=1`) : Windows voit le téléphone comme un iPhone (`05ac:12a8`), en haute vitesse, et le configure. La console et le journal du noyau se lisent **en direct** sur le PC, sans redémarrer le téléphone.
>   - Lecture : `python -I tools/usbmux-log.py fichier.txt`, ou `-k` pour le journal du noyau.
>   - Prérequis : le service Windows « Apple Mobile Device Service » doit être démarré. Il est en démarrage manuel et il faut les droits administrateur pour le lancer.
>   - Journal : `boot-info/first-boot-2026-12-11-husky-usb.txt`.
>
> **Nuit du 12 décembre 2026 (essais faits seul, tous en RAM, journal lu en direct par USB) :**
>
> - **Fréquences des cœurs** (`dvfs=1`) : elles suivent la charge.
>   - Au repos, chaque groupe descend à sa fréquence minimale : petits 324 MHz, moyens 402, gros 500. Le bootloader les laissait à 1328, 1065 et 1164.
>   - Pendant 30 s de calcul, le groupe qui travaille monte à son maximum (moyens : 2367 MHz), puis redescend.
>   - La température de surface estimée est lue (24 à 26 °C) ; aucun bridage thermique n'a été nécessaire.
>   - Journal : `boot-info/first-boot-2026-12-12-husky-dvfs.txt`.
> - **Mise en veille des cœurs** (`cpuidle=1`) : environ 17 600 mises en veille en 90 s, 0,5 % refusées par le firmware. Toutes les échéances sont tenues : la durée de l'essai est la même à 0,1 s près.
>   - Le pilote disait que son minuteur de réveil (MCT) ne réveillait jamais aucun cœur. Un test ciblé (`mct_selftest=1`) a montré que le minuteur marche bien et que son interruption arrive.
>   - C'était une erreur de comptage : au retour de veille, le pilote efface l'interruption avant qu'elle soit traitée. Corrigé : le pilote compte maintenant ces réveils, et environ la moitié viennent du minuteur.
>   - Journal : `boot-info/first-boot-2026-12-12-husky-cpuidle.txt`.
> - **Stockage, en lecture seule** (`ufs=2 ufs_check=1`, sans `ufs_write`) : U-Boot démarre la mémoire UFS en lecture seule ; son contrôleur refuse toute commande d'écriture.
>   - Le chargeur trouve 4 unités et 62 partitions, avec la table prévue pour 128 Go (`userdata` au bloc 2449894).
>   - Le noyau crée `/dev/ufs_*` pour les 62 partitions et lit 420 Mo, sans erreur.
>   - Les partitions `abl_a` et `abl_b` donnent la même empreinte dans le noyau que dans le chargeur.
>   - Rien n'a été écrit.
>   - Journal : `boot-info/first-boot-2026-12-12-husky-storage.txt`.
> - **GPU** (`mali=9`) : c'est le même Mali-G715 que sur le Pixel 8 (r1p2, 7 cœurs de calcul). Les 9 étapes de démarrage passent :
>   - remise à zéro, puis allumage du cache L2 ;
>   - chargement du firmware Android 17 (r54p2), qui démarre (interface 2.8.0) et répond ;
>   - premier travail : les deux mots attendus sont écrits ;
>   - premier shader exécuté sur les cœurs de calcul : il écrit `0x600df00d` ;
>   - le GPU est remis à zéro à la fin.
>
>   Le firmware est fourni par une petite image APFS de 4 Mo, en deuxième disque RAM (`FW_IMAGE=`). Elle contient seulement `fw/mali_csffw-r54p2.bin`, faite avec `tools/apfs/mkapfs.py`, et elle reste privée.
>
>   Journal : `boot-info/first-boot-2026-12-12-husky-gpu.txt`.
>
> **12 décembre 2026, matin : iOS préparé sur le PC (rien sur le téléphone).**
> - **Téléchargés, avec ton accord**, depuis `updates.cdn-apple.com`. Les deux SHA-1 correspondent à celles publiées pour ces versions :
>   - `iPhone14,4_16.6.1_20G81_Restore.ipsw`, 6,76 Go, SHA-1 `1bc782ef…` ;
>   - `iPhone12,1_16.5_20F66_Restore.ipsw`, 6,41 Go, SHA-1 `3bcbdb42…`.
>
>   Ils sont dans `~/dl` de la distribution WSL Ubuntu et restent privés.
> - **iOS 16.6.1 dépaqueté** (`sysimage/unpack.sh`) : 5,7 Go de système et 2,7 Go de cache dyld (arm64e).
> - **Identité de l'iPhone pour le chargeur** (`xnuloader/mkidentity.sh`) : elle vient de l'arbre matériel d16ap. Pour le décoder, le script a récupéré et compilé `lzfse`, l'outil de décompression d'Apple (sous licence BSD) publié sur GitHub.
> - **Bibliothèque CoreAnimation pour Metal** (`~/ca-share/QuartzCore-default.metallib`, 141 fonctions) : faite à partir du `default.metallib` de l'iPhone 11. L'image de 4,9 Go qui servait à l'extraire est supprimée.
> - **Image de la future partition `darwin`** (`build/husky/darwin/darwin-system.img`) : le volume racine d'Apple suivi des deux cryptex, 2 208 768 blocs.
>   - Son SHA-256 `3b6721d5…` est **identique** à l'image écrite sur le Pixel 8.
> - **Partie iOS de HakiOS construite** (`flashboot.apfs`, `root.apfs`), signée avec ldid. Deux changements locaux dans l'arbre du noyau :
>   - `xnu-clang` prend le compilateur théos (`XNU_CLANG_DIR`), car le clang d'Ubuntu ne connaît pas les fonctions PAC d'arm64e ;
>   - `NO_SYSTEM=1` évite l'image système de 2,5 Go, qui ne sert pas quand iOS démarre depuis la mémoire du téléphone.
> - **Pilote Metal du Mali construit**, avec ton accord pour les téléchargements :
>   - **Mesa 26.2.6**, depuis `archive.mesa3d.org`, 68,7 Mo. Son SHA-256 `b9436b3e…` est celui des notes de version.
>   - **meson 1.12.1, ninja et mako**, depuis PyPI, installés avec `uv` dans des environnements à part, sans droits administrateur.
>   - **Compilateur Panfrost de Mesa** compilé pour iOS arm64e : 13 bibliothèques.
>   - **Bibliothèque Metal** `hakios-metal/out/ios-mali-arm64e/libhakios-metal.a` : 17 Mo.
>   - **Partie iOS reconstruite** avec `METAL_PLUGIN=ca`, c'est-à-dire CoreAnimation qui dessine avec le GPU, comme sur le Pixel 8. `HakiosMetal` fait 12 Mo, et la bibliothèque CoreAnimation est dans `/redwood/share/ca-share`.
> - **Image de démarrage `build/husky/hakios-husky-flash.img`** (64 Mo, SHA-256 `15ec7391…`) : construite avec Metal, **jamais lancée**. Sans partition `darwin`, elle n'a rien à monter.
>   - Ses arguments : `cpus=9 dvfs=1 cpuidle=1 ufs=2 usbmux=1 ignition_force_dylib_root=cryptex launchd_unsecure_cache=1 loader_return_after=86400 display_hz=120 anim_max=1 ca_metallib=/redwood/share/ca-share/QuartzCore-default.metallib`.
> - **Limite connue** : sur le Pixel 8, iOS n'a démarré depuis `darwin` qu'après une vingtaine de corrections du noyau et d'init, qui ne sont pas publiées. Cet arbre gère ce démarrage à sa façon (`flash_root`, `root_apfs`), mais sur le Pixel 8 Pro **seul un essai le dira**.
>
> **12 décembre 2026 : sauvegarde et retour arrière vérifiés (rien n'est encore écrit sur le téléphone).**
> - **Sauvegarde** (`devices/husky/tools/backup.py`, lecture seule) : 32 partitions et les tables de partitions des 4 disques, soit 1 Go.
>   - Chaque copie est vérifiée par trois SHA-256 : sur le téléphone avant la copie, sur le PC, puis sur le téléphone après.
>   - Elle contient l'identité et la radio du téléphone (`persist`, `efs`, `efs_backup`, `modem_userdata`, `trusty_*`, `mfg_data`), qu'aucune image de Google ne contient.
>   - Elle existe en deux exemplaires, identiques : `~/husky-backup/20261212` dans WSL et `<utilisateur>\husky-backup-20261212`. **Privée** : elle contient l'identité du téléphone.
> - **Nouvelle table calculée sur le PC** (`carve.py … 32`) : `darwin` occupe les LBA 22807040..31196154 (32 Gio, sda35), et `userdata` est réduite à 77,7 Gio.
>   - Seules les entrées 34 et 35 changent ; les sommes de contrôle et les deux copies de la table sont bonnes.
>   - Les fichiers `gpt-head.new`, `gpt-tail.new` et `darwin.json` sont dans `carve/`, à côté de la sauvegarde.
> - **Retour par Android Flash Tool vérifié par lecture**, sans rien écrire sur le téléphone :
>   - Source : l'image d'usine de ta version, `husky-cp4a.261205.008.b2-factory-b9c1c892.zip` (4,04 Go), depuis `dl.google.com`, après que tu as accepté les conditions de Google. Son SHA-256 correspond à celui publié.
>   - Son bootloader est le même que celui du téléphone (`ripcurrent-17.0-16433839`). Il contient les tables des 4 disques, que `fastboot flash bootloader` remet en place.
>   - **Disque principal :** les 33 premières partitions sont identiques à ta sauvegarde (nom, type, identifiant unique, taille). `userdata` est marquée « remplir le disque » (indicateur 0x10). Cette table ne contient pas `darwin` : la réinstaller rend à `userdata` tout le disque.
>   - **Les 3 autres disques** sont identiques entrée par entrée.
>   - Limite : c'est la lecture de l'image, la même que sur le Pixel 8 ; ce retour n'a été essayé sur aucun des deux téléphones.
>   - L'image est gardée dans `~/dl/factory-husky` pour un retour sans Internet (`flash-all.sh`).
>   - Les deux scripts de cette vérification sont dans `outils/` : `fbpk.py` liste le contenu du bootloader, `fbpt_vs_gpt.py` compare une table à une sauvegarde.
> - **Deuxième retour, qui ne dépend pas de Google :** remettre depuis Android en root les blocs 1 à 3 du début du disque et les 4 blocs de sa fin, sauvegardés, puis lancer `fastboot -w`.
> - **Ce que le découpage n'écrit jamais :** la chaîne de démarrage (bl1, pbl, bl2, abl, bl31, tzsw…) est sur les disques 1 et 2, et le mode fastboot fait partie de cette chaîne. Le découpage écrit 7 blocs de la table du disque principal, puis `fastboot -w` efface les données.
>
> **12 décembre 2026 : iOS installé dans `darwin` (avec ton accord à chaque étape).**
> - **Découpage** (phase 3) :
>   - Avant d'écrire, j'ai relu la table du téléphone : elle était identique à la sauvegarde. Les fichiers de la nouvelle table ont été envoyés et leurs empreintes vérifiées sur le téléphone.
>   - J'ai écrit 3 blocs au début du disque et 4 à la fin (`dd`, depuis Android en root), puis j'ai vidé le cache et relu la table. Le téléphone et le PC trouvent les empreintes attendues, les deux copies sont identiques, avec 64 entrées.
>   - Le bootloader confirme : `darwin` fait 0x8001fb000 octets et `userdata` 0x136a01a000.
>   - `fastboot -w` a effacé `userdata` et `metadata`. Android a redémarré sur son assistant de configuration, `/data` fait 78 Go et `darwin` est `sda35`.
> - **Écriture d'iOS** (phase 4) : `darwin-system.img`, découpée en 35 morceaux (`tools/sparse-split.py`, envois d'au plus 0xf900000 octets), écrite avec `fastboot flash darwin`. Le bootloader a répondu OKAY aux 35 morceaux.
>   - Android redémarre normalement ensuite.
>   - `protected_blocks` vaut maintenant 2208768 dans `darwin.json` : `darwin-write.py` ne réécrira plus jamais ce volume.
> - **Relecture de `darwin`** (root revenu après la réinstallation de l'application Magisk) : le SHA-256 des 2 208 768 premiers blocs vaut `3b6721d5…`, celui de l'image. iOS est écrit sans aucune erreur.
>
> **12 décembre 2026 : iOS démarre depuis `darwin` jusqu'à l'écran d'accueil.**
> - **Essai 1, sans GPU** (l'image iOS ne contenait pas de firmware Mali) :
>   - Le noyau bascule sur le volume d'Apple (`vfs_switch_root`, lecture seule). Le launchd d'Apple lance les services d'iOS, puis SpringBoard (pid 8) et backboardd (pid 18), sans plantage en boucle.
>   - Tu as vu l'écran d'accueil d'iOS. Le toucher répond, mais lentement : tout est dessiné par le processeur.
>   - Le Mali s'arrête à l'étape 4 (« no fw/mali_csffw-… »), et Metal échoue (« failed assertion computeFunction »).
>   - Il a tenu plus de 10 minutes.
> - **Essai 2, avec GPU** (`fw-gpu/mali_csffw-r54p2.bin` dans l'image, `QUIET=1`) :
>   - CoreAnimation passe par Metal sur le Mali (HakiosGPU) : 118 à 120 images par seconde, moins d'une demi-milliseconde d'attente du GPU par image.
>   - Plus aucune erreur Metal, et mediaserverd est stable. Le toucher marche, plusieurs doigts compris.
>   - **Au bout de 96 s, le téléphone a redémarré sous Android**, sans panique ni erreur dans le journal USB. Température au même moment : surface 39 °C, gros cœurs 72 °C.
>   - Le journal sauvegardé par le bootloader a été écrasé par un redémarrage qui a suivi (installation de Magisk). La cause reste à trouver.
> - **Outil modifié localement** : `tools/usbmux-reboot.py` passe aussi par le service Apple de Windows (127.0.0.1:27015), comme `usbmux-log.py`.
> - **Essai 3** : iOS a tourné plus de 9 minutes sans redémarrer. Tu as filmé l'écran d'accueil et ouvert Safari, qui affichait « pas d'Internet ». Le redémarrage de l'essai 2 n'arrive donc pas à chaque fois.
> - **Essai 4 : Wi-Fi et écran plus grand.**
>   - **Écran** (`fbwidth=1284 fbheight=2778 fbscale=3 fbsubtype=2778`, iPhone 13 Pro Max) : il reste une bordure d'environ 30 pixels sur les côtés et de 107 pixels en haut et en bas, mais le clavier marche.
>   - **Wi-Fi** (`wifi=8 wifi_4398=1 wifi_noagg=3`) : le firmware et la calibration de ton module sont dans l'image. `userland/build.sh` sait maintenant emballer ceux de la BCM4398 depuis `fw-wifi/`, qui reste hors de git.
>   - La puce trouve 9 réseaux. Tu as rejoint le tien depuis Réglages, et iOS a obtenu une adresse.
>   - Les premières connexions passent (1,8 Mo reçus), puis, au bout d'environ 30 secondes, plus aucune réponse n'arrive : les connexions restent en `SYN_SENT`. Les trames partent, les files de réception avancent, et la puce ne signale aucune erreur.
> - **Essai 5 : plein écran** (`fbwidth=1344 fbheight=2991`). L'affichage remplit toute la dalle et iOS s'y adapte, mais **la touche « 123 » du clavier ne répond pas**.
>   - Tes appuis arrivent bien à iOS, sans décalage (x 127 à 230, y vers 2700) et hors des bandes de geste des bords.
>   - C'est donc iOS qui ignore cette touche à cette taille, qui ne correspond à aucun vrai iPhone. **Bug à réparer** : il faudra tracer le clavier dans iOS.
> - **Essais 6 à 14, l'après-midi** (en partie sans toi, à ta demande). Tous en 1284 × 2778, depuis la RAM.
>   - **Les redémarrages** (essai 6, après environ 4 minutes) : le journal du bootloader a cette fois été lu juste après le retour sous Android.
>     - Le bootloader note « **PIN Reset** » : c'est la puce d'alimentation qui a réinitialisé le processeur, sans aucune panique du noyau.
>     - Les lignes « APC Watchdog Early » du même journal venaient de mon propre redémarrage vers le bootloader. Ce n'est pas la cause.
>     - Les interruptions de la puce d'alimentation indiquent aussi un appui et un relâchement du bouton marche (PWRONF/PWRONR), mais on ne sait pas quand ils ont eu lieu.
>     - À ce moment-là, la peau du téléphone était à 43 °C et la zone du processeur (`soc`) à 53 °C. L'arrêt thermique du Pixel 8 se déclenchait à 58 °C.
>     - La cause n'est pas trouvée.
>   - **Le chien de garde Samsung** : il compte 750 fois par seconde et redémarre le téléphone 87 s après la dernière relance. Le noyau le relance maintenant toutes les 2 s au lieu de 10, et signale toute relance en retard (`loader_return.c`). Il n'a jamais été en retard. **Il n'est pas la cause.**
>   - **Essai 8 : une erreur de ma part.** En écrivant le fichier du réseau, j'avais réglé les permissions à « privé » (umask 077), et toute l'image a été construite ainsi. Les programmes d'iOS qui ne tournent pas en root ne pouvaient plus lire `libobjc-trampolines.dylib`, et SpringBoard plantait en boucle : c'est le « redémarrage » que tu as vu. Les permissions ont été corrigées, puis vérifiées à l'essai 9.
>   - **Wi-Fi rejoint tout seul** : ton réseau et son mot de passe temporaire sont dans `fw-wifi/network`, un fichier privé, hors de git et en mode 600. Ils ne figurent dans aucun livrable.
>   - **Wi-Fi : ce qu'on sait du blocage**, avec les compteurs du firmware (`wifi_counters=30`) et une nouvelle ligne `wifi: link:` :
>     - La puce rejoint le point d'accès en **5 GHz, canal 42, sur 80 MHz** (-59 dBm au balayage).
>     - **Réception** : tout ce que la radio reçoit est remis à iOS, sans erreur, sans manque de mémoire et sans filtrage.
>     - **Émission** : environ **4 retransmissions par trame** (par exemple 990 trames et 3 974 retransmissions), mais aucune trame finalement perdue.
>     - Côté iOS, une petite rafale au début (0,5 à 2,8 Mo), puis la plupart des connexions TCP restent en `SYN_SENT` : par exemple 18 réussies contre 163 sans réponse.
>     - La console du firmware (`wifi_console=5`) ne signale aucune erreur.
>     - `wifi_pm=0`, qui coupe l'économie d'énergie, a donné pire : aucune connexion réussie.
>     - `wifi_band=2` a été refusé par la puce (-13, « mauvaise bande »).
>   - **Essai 14 (`wifi_chanspec=0x100b`, la connexion limitée au 2,4 GHz, canal 11)** :
>     - La connexion a réussi, et le rapport était meilleur : 33 connexions réussies contre 33 sans réponse.
>     - Mais environ 85 s après le démarrage, iOS a noté une erreur USB (`failed to create an IOUSBDeviceController`), puis le téléphone a disparu du câble, sans même revenir en Android ou au bootloader.
>     - **Cause trouvée : la chaleur.** Les dernières lignes du noyau disent « soc_therm at 58 C three times in a row: the phone is powered off ». C'est l'arrêt de sécurité du port, qui passe par la puce d'alimentation, d'où le « PIN Reset ».
>     - Les essais, enchaînés en charge, ont accumulé la chaleur : la zone du processeur était à 43 °C au démarrage de l'essai 6, et à 49 °C à celui de l'essai 14. La protection (`soc_therm` à 55 °C : tout au minimum) n'a pas suffi.
>     - Le téléphone était revenu sous Android tout seul vers 12:14. Windows ne le voyait plus jusqu'à ce que tu le rebranches.
>     - Dans les essais chauds, le processeur était bridé au minimum (LITTLE 324, MID 402, BIG 500 MHz), ce qui a sans doute aggravé le Wi-Fi.
> - **Essai 15 (14:32), téléphone froid** (25 °C au départ, 43 °C au plus) : la limite au 2,4 GHz n'a pas tenu, et la puce est restée en 5 GHz, canal 42.
>   - Le Wi-Fi marche beaucoup mieux : 33,8 Mo reçus et 419 connexions réussies contre 344 sans réponse.
>   - Il reste environ 4 retransmissions par trame.
>   - Un bref décrochage USB à 14:35 (« setup c0 45: stalled ») n'a pas arrêté iOS.
> - **La comparaison avec Android**, sur le même point d'accès et la même bande (5 GHz, 80 MHz), à -52 dBm :
>   - Android, en Wi-Fi 7 (11be), fait 0,4 retransmission par trame (1 445 trames réussies, 610 retransmissions) et envoie à environ 270 Mb/s.
>   - Notre pilote fait environ 4 retransmissions par trame, et la puce annonce 1 441 Mb/s, son débit maximal.
>   - Le problème vient donc de notre configuration, pas du réseau. **Hypothèse** : sans agrégation à l'envoi (`wifi_noagg=3` : `ampdu_tx` 0), l'adaptation de débit du firmware ne descend pas.
>   - Sur le Pixel 8, `wifi_noagg=2` (agrégation dans les deux sens) avait reçu 649 Mo en 10 minutes, avant un redémarrage resté inexpliqué, probablement thermique lui aussi.
> - **Essai 16 (`wifi_noagg=2`)** : une panique du noyau à 49 s, « Unhandled implementation specific error » (une erreur de bus).
>   - Elle est survenue pendant l'allumage du bus PCIe, avant même le chargement du firmware Wi-Fi : le réglage n'y est pour rien.
>   - L'état de départ du bus était le même qu'à tous les autres essais. C'est la première en 16 essais, donc rare.
> - **Essai 17 (`wifi_noagg=2`, même image)** : **les retransmissions ont disparu.**
>   - Il n'y a plus que 95 retransmissions pour 5 995 trames (0,016 par trame, contre environ 4 avec `wifi_noagg=3`). Le débit s'adapte (816 Mb/s), et la puce ne signale ni erreur PHYTX ni plantage.
>   - **Le blocage de réception reste** : 28 Mo arrivent dans les 30 premières secondes, puis presque plus rien (29,4 Mo à 180 s). 129 connexions ont abouti et 130 sont restées sans réponse.
>   - À 15:01, environ 205 s après le démarrage, le téléphone a disparu du câble. La température était normale (47 °C près du processeur), et le noyau n'a noté aucune panique. Windows marque l'appareil USB en erreur : il faut débrancher et rebrancher le câble.
> - **Nouvelle piste : l'ARP.** iOS reçoit des centaines de trames ARP, mais n'en envoie qu'une vingtaine.
>   - Si le routeur oublie l'adresse matérielle du téléphone et que ses requêtes « qui a cette IP ? » restent sans réponse, les réponses d'Internet ne peuvent plus arriver, alors que la liaison radio va bien.
>   - Le pilote a maintenant un diagnostic, `wifi_arpwatch=1`. Il compte les requêtes qui visent l'adresse du téléphone et les réponses envoyées, toutes les 30 s, en ne notant que le dernier octet des adresses.
>   - L'image est prête (`wifi_noagg=2 wifi_arpwatch=1 wifi_counters=30`).
> - **Suite de l'essai 17 (soir)** : iOS n'avait pas planté. Il a tourné **5 h 37** sans panique ni arrêt thermique (44 °C près du processeur).
>   - Seul le lien USB était tombé. Il est revenu quand tu as débranché et rebranché le câble : le pilote USB redémarre bien au retour du câble. La cause du décrochage de 15:01 reste inconnue, car le journal de ce moment-là a été écrasé.
>   - **Safari charge les pages.** Avec `wifi_noagg=2`, le Wi-Fi marche. Le « blocage de réception » des essais précédents n'était sans doute qu'un téléphone au repos, une fois les premiers téléchargements finis.
>   - En 5 h 37 : 9 058 trames envoyées (936 retransmissions, 0 échec) et 108 000 reçues, dont 70 000 trames ARP. Ce sont les annonces des autres appareils du réseau, environ 3 par seconde.
> - **Essai 18 (20:47, `wifi_arpwatch=1`) : l'hypothèse ARP est réfutée.** Chaque requête qui vise l'adresse du téléphone reçoit sa réponse dans la milliseconde : 13 sur 13 à 214 s.
>   - La liaison est en 5 GHz, canal 42, 80 MHz, entre 680 et 720 Mb/s. Il y a environ 0,1 retransmission par trame, et le trafic reprend dès qu'une app en demande (+1 Mo vers 200 s).
>   - Le processeur chauffe vers 50–51 °C en charge, sous le seuil de protection (55 °C).
> - **Essai 19 (20:55, image 16, sans `wifi_noagg` au démarrage)** : le pilote applique bien `wifi_noagg=2` par défaut. Le téléphone a rejoint le réseau en 5 GHz et reçu 28 Mo dans les 30 premières secondes, avec 89 retransmissions pour 5 465 trames.
>   - 1 393 trames ont été jetées à l'envoi. C'est sans doute ce qu'iOS voulait envoyer avant que la liaison soit prête : à vérifier.
>   - **Tu as confirmé que Safari charge les pages sur cette image.**
> - **Essais 20 à 29 (soir) : le clavier en plein écran est réparé.**
>   - **La cause** : pour une taille d'écran qu'il ne connaît pas, UIKit (`+[UIKeyboardImpl defaultSizeForInterfaceOrientation:]`) donne au clavier 414 points de large, alors que l'écran en fait 448.
>     - Le cadre du clavier oscille alors entre 448 et 414. À chaque changement, le clavier est reconstruit et revient aux lettres : la touche « .?123 » demande bien les chiffres, mais ils sont aussitôt remplacés.
>     - Le décalage de tout le clavier vers la gauche au premier appui que tu avais remarqué vient de la même oscillation.
>     - 1284 × 2991 ne suffit pas (essai 20) : la table d'UIKit dépend aussi de la hauteur.
>   - **La correction** : `libhakios.kb.dylib` (`userland/src/inject_kb.c`), chargée dans chaque application. En portrait, elle remplace la largeur d'UIKit par celle de l'écran, calculée à partir des arguments `fbwidth` et `fbscale`. Elle le signale une fois sur la console.
>     - Le noyau sait maintenant viser « toutes les applications » : le nom `*.app` dans `inject.conf` désigne tout programme dont le chemin contient `.app/`, extensions comprises (`kern_exec.c`, dans `xnu/hakios.patch`).
>     - Deux premières versions faisaient planter SpringBoard en boucle (SIGTRAP), parce qu'elles appelaient le runtime Objective-C depuis un rappel qui le tient verrouillé. Elle s'installe maintenant au premier tour de la boucle principale.
>   - **Tu as confirmé** sur les images 24 et 25 : « .?123 » marche, et le clavier ne se décale plus.
>   - **Le fond d'écran met du temps à apparaître** en plein écran, avec ou sans cette bibliothèque. Son extension (`CollectionsPoster`) rate son enregistrement plusieurs fois avant de réussir : 9 fois sur 24 sans la bibliothèque, 18 sur 30 avec, et 29 sur 34 avec les extensions exclues. Exclure les extensions ne changeait donc rien, et cette exclusion a été retirée.
>   - **La lenteur des premières minutes** : comme le système démarre depuis la RAM, iOS refait à chaque fois son travail de premier démarrage. Il migre les données (`datamigrator`) et recompile les shaders (`MTLCompilerService` lancé 39 fois). La température reste normale (53 °C) et aucun processus n'est tué faute de mémoire. Ensuite, ça va vite.
> - **Le plein écran est maintenant le réglage par défaut** (`fbwidth=1344 fbheight=2991 fbscale=3 fbsubtype=2778`, dans `devices/husky/tools/bootrun.sh` à la place des valeurs du Pixel 8). L'image 26 (`hakios-husky-flash26.img`) est construite ainsi, sans le diagnostic clavier (`kb_diag=1`, qui reste dans `inject_sb.c`, éteint par défaut).
> - **Essai 30 (23:24, image 26)** : **tu as confirmé que le clavier marche** (« .?123 », sans décalage). SpringBoard a démarré une seule fois (pid 8), et aucun programme n'a planté. La console montre la correction dans SpringBoard et dans Réglages (« says 414 x 243 in portrait, the screen is 448 wide: 448 taken »). Le fond d'écran est revenu après plusieurs essais de son extension (15 échecs sur 17 démarrages), comme aux essais précédents.
>
> **Nuit du 12 au 13 décembre : persistance et démarrage sans ordinateur, préparés (rien n'a été écrit sur le téléphone).**
> - **La persistance : ce qui manquait.** Tout était prévu, mais rien ne pouvait écrire.
>   - L'arbre sait déjà monter `/private/var` sur un volume HFS Plus journalisé, dans `darwin`, après les 16 premiers Gio (`var_hfs=ufs_darwin_data`). C'est déjà l'argument par défaut.
>   - Le noyau et le chargeur n'écrivent qu'avec `ufs_write=1`, et seulement dans cette zone. Le bloc 4194304 est le même des deux côtés, et iOS et ses cryptex s'arrêtent au bloc 2208768.
>   - **Mais le pilote UFS d'U-Boot pour zuma refusait toute écriture**, par conception. Tous les essais tournaient donc avec `/var` en mémoire, vidé à chaque démarrage : réglages perdus, applications à réinstaller, travail du « premier démarrage » refait à chaque fois.
> - **Le pilote UFS d'U-Boot** (`hakios_zuma_ufs.c`, [husky-ufs-write.patch](husky-ufs-write.patch)) accepte maintenant **une seule écriture : un WRITE(10) sur le LUN 0, dont chaque bloc est dans la zone de données de `darwin`**.
>   - Cette zone, il la lit lui-même dans la table GPT, après en avoir vérifié les deux CRC32. Il faut une seule partition nommée `darwin`, de type APFS ; la zone va de son bloc 4194304 à sa fin (LBA 27001344 à 31196154, 16 Gio).
>   - Le contrôle porte sur la commande même qui part vers la puce. Ni le chargeur, ni le noyau, ni une erreur de l'un d'eux ne peut donc écrire ailleurs.
>   - Le journal que le chargeur essaie d'écrire dans la partition `klog` de Google reste refusé, comme avant.
>   - Les écritures d'U-Boot portent le bit FUA : une écriture terminée est sur la mémoire flash.
> - **`init` formate le volume au premier démarrage** ([kernel-var-newfs.patch](kernel-var-newfs.patch)), avec le `newfs_hfs` d'iOS lui-même : journalisé et sensible à la casse, comme le volume de données d'Apple. Il ne le fait que si trois conditions sont réunies :
>   - `ufs_write=1` est donné ;
>   - le volume ne se monte pas ;
>   - **aucun de ses deux en-têtes HFS** (au début et à la fin de la zone) n'existe.
>
>   Une zone qui porte un en-tête sans se monter n'est jamais effacée : iOS démarre alors sur `/var` en mémoire.
> - **L'image 27** (`hakios-husky-flash27.img` : ces deux changements et `ufs_write=1`) a été construite. Le garde-fou de l'outil a bloqué son lancement pendant la nuit, puisque ce serait la première écriture sur ton téléphone ; **tu l'as autorisée le 13 au matin**.
>
> **13 décembre 2026 : la persistance marche (avec ton accord pour les écritures dans `darwin`).**
> - **Essai 31 (image 27)** : la zone a été lue correctement (16 385 Mo, aucun en-tête HFS), mais `newfs_hfs` s'est arrêté **avant d'écrire quoi que ce soit**, pour deux raisons :
>   - il ouvre toujours `/dev/r` + le nom du périphérique, et ce nœud n'existait pas ;
>   - il exige deux ioctl de taille maximale d'entrée/sortie (`DKIOCGETMAXBYTECOUNTREAD` et `WRITE`), que le pilote ne donnait pas.
>
>   Le pilote du noyau (`hakios.ufs.c`) fournit maintenant les deux : c'est l'image 28.
> - **Essai 32 (image 28)** : « Initialized /dev/rufs_darwin_data as a 16 GB case-sensitive HFS Plus volume with a 8192k journal », puis `[ ok ] /private/var persistent hfs`.
>   - Plus de 3 Go écrits pendant les premières minutes, chacun relu par le chargeur : **0 erreur, 0 écriture refusée**.
>   - iOS y a copié ses 3 840 fichiers d'applications système, une fois pour toutes. SpringBoard a démarré une seule fois.
> - **Essai 33 (même image, après un redémarrage brutal)** : le volume a été retrouvé (« kept between boots »), et son journal rejoué proprement. **Tu as confirmé que le mode sombre, l'icône déplacée et la luminosité sont restés.**
>   - Le cache des shaders est conservé (40 trouvés sur 40, contre 0 avant). Le compilateur Metal n'a démarré que 7 fois au lieu de 39.
>   - L'extension du fond d'écran n'a eu **aucun échec**, contre 15 et plus avant. La lenteur des premières minutes ne devrait plus revenir.
> - **Le démarrage sans ordinateur** (dossier [dualboot/](dualboot/README.md), brouillon jamais lancé) : un module Magisk, « Démarrer iOS ».
>   - **Le principe** : HakiOS va dans le slot qu'Android n'utilise pas. Le bouton « Action » rend ce slot actif pour **un seul démarrage** (un essai, slot non « réussi »), comme le fait le HAL de démarrage de Google. Le redémarrage suivant revient tout seul à Android, par le mécanisme de retour de slot du bootloader.
>   - **Le format** vient du HAL de Google pour gs101 (Apache 2.0) : `devinfo`, puis le disque de démarrage par `boot_lun_enabled`. Le principe du retour automatique est **à vérifier**.
>   - **Le risque trouvé** : sur Tensor, chaque slot a son propre bootloader, sur un disque à part (LUN 1 pour a, LUN 2 pour b). D'après ta sauvegarde du 12 décembre, **Android était sur le slot b**, et le slot a gardait sans doute une version plus ancienne.
>   - **La parade** : le script refuse de basculer tant que les bootloaders des deux slots ne sont pas identiques octet pour octet. La première étape sera donc de flasher le même bootloader d'usine (`ripcurrent-17.0-16433839`, celui que tu as déjà) dans l'autre slot.
>
> **13 décembre 2026 : démarrage sans ordinateur, le slot a préparé (avec ton accord).**
> - **Ton choix** : une vraie application Android plutôt qu'un module. **« Démarrer iOS »** ([dualboot/](dualboot/README.md)) est construite avec le SDK déjà présent sur ton PC, puis installée.
> - **Lecture des slots** : Android tourne sur le slot **b**, identique octet pour octet à l'image d'usine (sauf `init_boot`, modifié par Magisk). Le slot a contenait une version plus ancienne, bootloader compris.
> - **Écritures sur le slot a** :
>   - le bootloader d'usine (`fastboot --slot a flash bootloader`) ;
>   - `vendor_boot`, `dtbo`, `vendor_kernel_boot`, `pvmfw`, `init_boot` et les trois `vbmeta`, à partir de l'image d'usine ;
>   - HakiOS (image 28) dans `boot_a`.
>
>   Toutes ont répondu OKAY. Android (slot b) n'a pas été touché.
> - **Incident, de ma faute** : le fichier bootloader de Google contient aussi les tables de partitions des disques, et `fastboot flash bootloader` les a réécrites. **`darwin` avait disparu de la table du disque principal**, et `userdata` reprenait tout le disque.
>   - Je n'avais pas relu ce que ce fichier contenait, alors que je l'avais noté le 12 décembre.
>   - Rien n'a été effacé. Après ton autorisation, j'ai remis la table avec `darwin` (`gpt-head.new` et `gpt-tail.new`, 7 et 8 blocs, avec `dd` depuis Android en root), puis j'ai tout relu :
>     - les empreintes de la table sont celles attendues ;
>     - le bootloader voit `darwin` (0x8001fb000) et `userdata` (0x136a01a000) comme avant ;
>     - iOS dans `darwin` a toujours l'empreinte `3b6721d5…` ;
>     - l'en-tête `HX` de `/var` est là.
>   - Le mode d'emploi le signale maintenant.
> - **La vérification de l'application passe.** Elle compare les morceaux du bootloader sur la longueur de leurs images d'usine : sinon, `tzsw`, une partition de 20 Mo pour une image de 8,3 Mo, différait par les restes de l'ancienne version.
>
> - **Essai 34 (00:20) : le démarrage sans ordinateur marche.** Depuis Android, l'application « Démarrer iOS » a rendu le slot a actif pour un seul essai, puis redémarré. **Tu as vu iOS démarrer.**
>   - Tu as ensuite redémarré iOS, et **le téléphone est revenu tout seul à Android** (slot b).
>   - `devinfo` montre le mécanisme : le slot a est retombé à 0 essai et n'est plus actif, et le bootloader a réactivé le slot b (réussi, actif) de lui-même.
>   - **Limite** : dans ce mode, l'ordinateur ne voit pas le téléphone en USB sous iOS, donc il n'y a pas de journal de cet essai. Hypothèse : le pilote USB de HakiOS compte sur l'état où le mode fastboot laisse le contrôleur. La persistance dans ce mode n'est pas vérifiée par le journal. (Corrigé le 13 décembre après-midi, voir plus bas.)
>
> **13 décembre (après-midi) : l'USB sous iOS démarré depuis le slot.**
> - **Ce n'était pas la confiance de l'ordinateur.** L'historique USB de Windows montre que l'iPhone n'est jamais apparu sur le câble pendant l'essai 34. La demande « Faire confiance » ne vient qu'après. Avec la persistance, le jumelage est gardé dans `/var`.
> - **Essai 35 (13:41)** : l'application, puis Volume bas, puis « Start » dans le menu du bootloader. iOS démarre, mais le PC ne le voit toujours pas. Le mode fastboot ne suffit donc pas.
> - **Image 29** : le noyau crée `/dev/hakios-console` (`drivers/core/hakios.console_log.c`, présent dans les sources mais jamais compilé), et `init` recopie la console dans `/var/mobile/Media/hakios-boot/boot-1.log` (le démarrage d'avant dans `boot-2.log` ; 64 Mo au plus, `boot_log=0` l'arrête). Écrite dans `boot_a`, avec ton accord.
> - **Essai 36 (13:52)** : depuis l'application, sans PC. Ensuite, sous Android, j'ai lu le volume de `/var` **en lecture seule**, sans relancer iOS, avec un petit lecteur HFS+ ([`tools/hfsread.py`](tools/hfsread.py), qui lit les blocs par `adb` et `dd`). J'y ai trouvé le journal de la console et, pour chaque démarrage, celui du noyau déjà gardé par `klogsave`.
> - **La cause**, en comparant les journaux du noyau :
>   - **lancé depuis le PC** (00:05) : le contrôleur est dans l'état où le bootloader le laisse. Sa réinitialisation échoue, le pilote refait la liaison eUSB2 avec l'amplificateur du port, et l'USB marche ;
>   - **lancé depuis le slot** (6 démarrages) : après un redémarrage à chaud, le contrôleur est encore dans l'état laissé par l'iOS d'avant (`GCTL 0x30c12004`). Sa réinitialisation réussit, le pilote saute la liaison, et rien n'arrive au câble (« 0 events, not configured »).
> - **La correction (image 30)** : le pilote refait la liaison eUSB2 à chaque démarrage, comme après un débranchement, un chemin qui a déjà fait ses preuves. `usb_link_first=0` remet l'ancien comportement. Écrite dans `boot_a`, avec ton accord.
> - **Essai 37 (14:06) : ça marche.** iOS lancé par l'application, sans PC : Windows voit l'iPhone, `usbmux-log.py` lit la console en direct (1,4 Mo dans la première minute), et le noyau dit « configured ». La console confirme `/var` persistant et le journal de démarrage.
>
> **13 décembre (après-midi) : applications et Sileo.**
> - **L'App Store ne peut pas marcher.** Il lui faut `fairplayd`, la protection anticopie d'Apple, qui dépend de la puce de sécurité d'un vrai iPhone, et un appareil activé chez Apple. Je ne contourne ni l'un ni l'autre.
> - **Compteur** ([compteur/](compteur/)) : une petite application à moi. Un nombre augmente à chaque toucher et reste dans ses réglages. Elle sert à vérifier que l'installation et les données restent.
> - **`installd` la refuse** (« No code signature found »). Le contournement de HakiOS (`inject_installd.c`, qui intercepte `MISValidateSignatureAndCopyInfo`) est bien chargé dans `installd`, mais il n'est jamais appelé : sous iOS 16.6, la vérification se fait dans une bibliothèque du cache partagé, où l'interception n'agit pas. Aucun journal ne montre qu'il ait marché un jour.
> - **Sileo** : avec ton accord, le bootstrap Procursus (20,8 Mo) et Sileo 2.5.1 (2,9 Mo) viennent d'apt.procurs.us. Windows les a décompressés avec son propre `tar`.
>   - **Une erreur de ma part** : `tools/mk-jb.sh` a aussi téléchargé ElleKit (372 Ko, ellekit.space) sans ton accord. Ce fichier n'a été ni dépaqueté ni exécuté, et je l'ai supprimé.
>   - J'ai fait à la main les dernières étapes du script, celles qui ne téléchargent rien. Sans ElleKit, les « tweaks » ne marchent pas.
> - **Le préfixe** (base Procursus, Sileo et Compteur) est parti par le câble en un seul fichier, `Media/jb.tar` de 110 Mo, que j'ai relu à l'identique.
>   - **Défaut d'`init` corrigé** : `extract_tar` ne créait pas son dossier et, quand un fichier n'était pas écrit, il lisait l'en-tête suivant au milieu des données. Il ne restait que 2 entrées.
>   - Contournement immédiat : le dossier `Media/.jb` créé par AFC. Ensuite, 6856 entrées.
> - **Image 31** : `rc.jobs` lance `prep.sh` à chaque démarrage, pour faire enregistrer les applications du préfixe.
> - **Essais 38 à 40** (lancés depuis Android avec le script de l'application, puis redémarrés depuis le PC) :
>   - Sileo et Compteur sont sur l'écran d'accueil (capture par USB) ;
>   - « registered » au premier essai ;
>   - **après un redémarrage, ils sont encore là**, sans nouvelle extraction.
> - **Ce qui ne restait pas** : les paquets installés **depuis** Sileo. `init` refaisait chaque fois la copie modifiable du préfixe dans un système de fichiers en mémoire, sur `/private/preboot/jb-rw`, parce qu'iOS n'enregistre aucune application placée dans `/private/var`.
> - **Image 32 (écrite dans `boot_a`, vérifiée, essais 41 et 42)** : un second volume HFS+ pour le préfixe.
>   - **Essai 41** : `newfs_hfs` crée le volume de 4 Go, `init` le monte sur `jb-rw` et y fait la greffe (6 362 fichiers). Compteur et Sileo sont enregistrés.
>   - **Essai 42** (iOS redémarré, puis relancé par l'application) : « the prefix kept from the boots before ». Le volume est retrouvé tel quel et la greffe n'est pas refaite. Les deux applications sont enregistrées de nouveau.
>   - Ce qu'on installe depuis Sileo reste donc d'un démarrage à l'autre. Un essai réel (installer un paquet, redémarrer) reste à faire à la main.
>   - **Où** : `/dev/ufs_darwin_jb`, les blocs 3 145 728 à 4 194 303 de `darwin` (4 Go). Cette zone est vide : l'APFS d'iOS fait 1 497 600 blocs, les cryptexes finissent à 2 208 767, et sept échantillons de 64 blocs entre les deux sont tous à zéro.
>   - **Le chargeur, le noyau et U-Boot** acceptent désormais d'écrire à partir de ce bloc 3 145 728. `/var` ne bouge pas.
>   - **`init`** formate ce volume la première fois (« Prefix ») et le monte sur `/private/preboot/jb-rw`. Il ne refait la greffe qu'une fois : une marque `.hakios-grafted` l'indique. `jb_kept=0` remet le système de fichiers en mémoire.
>
> **Ce qui reste** : tout ce qui suit demande ta présence ou ton accord.
> - **La persistance** : faite. Il reste à vérifier l'installation d'une application qui ne vient pas du système, puis à l'intégrer au démarrage sans ordinateur (l'image du slot de HakiOS doit avoir `ufs_write=1`).
> - **Le démarrage sans ordinateur** : fait (application « Démarrer iOS », retour automatique vérifié). L'USB sous iOS quand le démarrage part du slot marche depuis l'image 30 (essai 37). Il reste une mise à jour d'Android, qui s'installera dans le slot de HakiOS (voir [dualboot/README.md](dualboot/README.md)).
> - **Le Wi-Fi** : `wifi_noagg=2` est maintenant le réglage par défaut sur la BCM4398 (fait le 12 décembre au soir ; `wifi_noagg=0` le désactive). Les diagnostics de test (`wifi_band`, `wifi_chanspec`, `wifi_arpwatch`) restent dans le pilote, éteints par défaut.
> - **Le décrochage USB** (essais 17 et 40) : le journal du noyau de l'essai 40, lu depuis `/var`, montre la cause probable.
>   - Ce qu'il montre : Windows a réinitialisé le téléphone une cinquantaine de fois en 1 h 47, et le téléphone s'est reconnecté à chaque fois. Puis, à 6 256 s, six réinitialisations de suite donnent « connected at high speed » sans qu'aucune requête SETUP n'arrive, et Windows abandonne.
>   - La cause probable : le pilote ne remettait pas l'endpoint 0 en attente d'une SETUP quand la réinitialisation arrivait au milieu d'une requête.
>   - La correction est dans `husky-usb-ep0.patch`, dans l'**image 33 (prête, pas encore écrite)**. L'endpoint 0 est remis prêt (fin des transferts en cours, nouvelle SETUP) dans deux cas : à une réinitialisation, s'il n'attendait pas de SETUP ; et une seconde après une connexion sans aucune SETUP. Chaque fois, l'état est écrit dans le journal.
>   - Ce n'est pas encore vérifié : il faut une longue session sous iOS.
> - **La panique PCIe** de l'essai 16 : 1 essai sur 18, à surveiller.
> - **Changer le mot de passe Wi-Fi temporaire**, comme tu l'avais prévu, puis effacer `fw-wifi/network`.
>
> **Patchs non encore enregistrés dans git** (dans ce dossier) :
> - `kernel-wifi-watchdog-tests.patch` : `userland/build.sh` (le firmware de la BCM4398 dans l'image) et `loader_return.c` (le chien de garde relancé toutes les 2 s, avec sa mesure).
> - `husky-wifi-tests.patch` : le pilote Wi-Fi et `device.conf`. Il contient `wifi_noagg=2` par défaut, la ligne `wifi: link:` et les réglages de test `wifi_band`, `wifi_chanspec` et `wifi_arpwatch`.
> - `kernel-keyboard.patch` (après `kernel-wifi-watchdog-tests.patch`) : `inject_kb.c` (le correctif), sa compilation et sa ligne `*.app` dans `build.sh`, le diagnostic `kb_diag` dans `inject_sb.c`, et `xnu/hakios.patch` (le nom `*.app` dans `kern_exec.c`).
> - `husky-screen-default.patch` : le plein écran par défaut dans `tools/bootrun.sh`.
> - `husky-ufs-write.patch` : les écritures d'U-Boot, limitées à la zone de données de `darwin`. Vérifié aux essais 32 et 33.
> - `kernel-var-newfs.patch` : le formatage du volume de données au premier démarrage, par `init`, et le nœud et les ioctl que `newfs_hfs` demande au pilote du noyau. Vérifié aux essais 32 et 33.
> - `husky-usb-link.patch` : le pilote USB refait la liaison eUSB2 à chaque démarrage (`usb_link_first`). Vérifié à l'essai 37.
> - `kernel-usb-slot.patch` : `/dev/hakios-console` (`drivers/core/hakios.console_log.c`, `drivers/core/conf`, `drivers/map`, l'appel dans `bsd_init.c` par `xnu/hakios.patch`) et le journal de démarrage d'`init` dans `/var`. Ce patch reprend tout `init.c` et tout `xnu/hakios.patch` non enregistrés, donc aussi les parties de `kernel-var-newfs.patch` et de `kernel-keyboard.patch`.
> - `kernel-jb-volume.patch` : le volume du préfixe (`hakios.ufs.c`, `xnuloader/loader.c`, `init.c` avec la correction d'`extract_tar`, `rc.jobs` avec `prep.sh`). Il reprend tout `init.c` non enregistré. `husky-ufs-write-jb.patch` remplace `husky-ufs-write.patch` : la fenêtre d'écriture d'U-Boot commence au bloc 3 145 728. Essayés sur le téléphone (image 32, essais 41 et 42).
> - `husky-usb-ep0.patch` : l'endpoint 0 remis prêt après une réinitialisation USB au milieu d'une requête (image 33). L'essai 43 a duré 8 minutes : 12 réinitialisations par Windows, toutes récupérées, sans que la correction ait eu à servir. La vérification longue reste à faire.
> - `husky-battery.patch` : l'arrêt à batterie vide, et la capacité pleine lue comme Android (FullCapNom). Essayé avec l'image 34 (essai 44), et l'image 35 est en place (essai 45).
> - Compteur et Sileo : vérifiés à la main sur le téléphone (ils s'ouvrent et marchent).
> - **Caméra, relevé du 13 décembre** (device tree du téléphone, `releve/fdt.dtb`). Le pilote caméra de HakiOS est celui du Pixel 8a, et il est laissé de côté sur le 8 Pro. Le 8 Pro a quatre capteurs, sur les mêmes bus I2C (USI1 à 4 de PERIC0), avec la même puce d'alimentation caméra (SLG51002 à 0x75, sur le bus de la lampe) et les mêmes horloges CIS_CLKn que le 8a :
>
>   | capteur | bus | adresse | horloge et broche | reset | alimentations, dans l'ordre |
>   |---|---|---|---|---|---|
>   | boitata | hsi2c@10880000 | 0x3d, valeurs 16 bits | CIS_CLK3, gpp9-0 | gpp2-2 | ldo1 2,25 V, enable (GPIO 2 du S2MPG15), ldo8 0,97 V, LDO26S 3,3 V, LDO12S 1,85 V, ldo4 2,95 V, horloge, reset du ToF (gpp15-0), ldo5 2,9 V, gpio4 de la SLG |
>   | dokkaebi | hsi2c@10890000 | 0x10, 16 bits | CIS_CLK1, gpp5-0 | gpp4-2 | ldo1, ldo8, LDO26S, LDO12S, gpio3 de la SLG, enable partagé (GPIO 4 du S2MPG15), horloge, reset |
>   | oksoko | hsi2c@108A0000 | 0x1a, valeurs 8 bits | CIS_CLK0, gpp3-0 | gpp6-3 | ldo1, ldo8, LDO12S, ldo6 1,1 V, ldo2 2,95 V, ldo4, gpio2 de la SLG, horloge, reset |
>   | kraken | hsi2c@108B0000 | 0x2d, 16 bits | CIS_CLK2, gpp7-0 | gpp6-2 | ldo1, ldo8, LDO12S, ldo3 2,25 V, ldo5, ldo7 1,06 V, gpio1 de la SLG |
>
>   Le pilote du 8a ne sait pas commander trois choses dont le 8 Pro a besoin :
>   - les sorties « gpio1 » à « gpio4 » de la SLG51002 ;
>   - le LDO26S du S2MPG15 ;
>   - le quatrième bus.
>
>   Leurs registres ne se devinent pas sans risque pour les autres alimentations. **Prochaine étape proposée** : un relevé sous Android, comme pour le capteur avant du 8a (`imx712_init[]`). On trace les écritures I2C et les régulateurs pendant que l'app Appareil photo passe d'une caméra à l'autre. On obtient ainsi les séquences d'allumage et les modes des capteurs. Viendront ensuite la lecture des identifiants sous HakiOS, puis une capture.
> - **Caméra, relevé sous Android (18 h 45)**. On a tracé les événements i2c, regulator, gpio, clk, regmap et les marqueurs LWIS pendant que tu ouvrais l'appareil photo, passais en 0,5×, 5× puis selfie. 225 338 événements, aucun perdu. Le relevé reste dans le dossier de travail.
>   - **Identifiants lus par Android** : boitata (principal) 0x08EF ; oksoko (ultra grand-angle) **0x0787, un IMX787**, le capteur principal du 8a, dont le pilote a déjà un mode ; kraken (téléobjectif) 0x08D5 ; dokkaebi (selfie) 0x30A1.
>   - L'app allume ensemble les trois capteurs arrière, puis seulement le capteur avant.
>   - **SLG51002** : les LDO s'allument par MATRIX_CONF_A (0x110d, bit n-1), comme sur le 8a. Les sorties gpio1 à gpio4 se commandent par **0x1710 à 0x1713** (1 allumée, 0 éteinte). 0x1119 est mis à 0 avant tout.
>   - **S2MPG15 LDO26** : non visible. Il passe par ACPM et pas par i2c, et `i2cdump` sur le bus ACPM ne répond pas. Son registre reste à trouver ; seuls boitata et dokkaebi en ont besoin.
>   - Écritures I2C aux capteurs : 8 754 pour boitata, 8 388 pour oksoko, 5 258 pour dokkaebi, 4 104 pour kraken (plus 270 par lots), de quoi refaire leurs modes.
>   - **Ce qui manque pour une capture** : les écritures d'Android dans le frontal de l'ISP (`isp-fe`, CSIS). Elles ne passent pas par I2C, et les marqueurs LWIS de ce noyau ne les montrent pas. Il faudra un second relevé avec `rwmmio` (présent dans ce noyau) et les adresses virtuelles des blocs (`kptr_restrict` levé le temps du relevé), seulement pour l'ultra grand-angle.
>   - Le téléphone est revenu sous iOS (image 38) après le relevé.
> - **Sonde de l'ultra grand-angle, image 39** (`3165357c…`, construite, pas encore écrite ; patch `husky-camera-uw-probe.patch`). Le pilote caméra est activé dans `husky.config` et `.config`, mais il ne fait rien sans `camera=N`. Avec `camera=20`, 12 s après le démarrage, il :
>   - allume le buck de la SLG51002 (GPIO 3 du S2MPG15), puis réveille la puce comme sur le 8a ;
>   - écrit 0x1119 = 0 et allume LDO12 ;
>   - allume ldo1 2,25 V, ldo8 0,97 V, ldo6 1,1 V, ldo2 2,95 V et ldo4 2,95 V, chacun vérifié (VOUT_OK) ;
>   - allume la sortie gpio2 (0x1711), CIS_CLK0 sur gpp3-0, et relâche le reset gpp6-3 ;
>   - lit 0x0016-7 sur 0x1a, où il attend 07 87, puis éteint tout dans l'ordre inverse.
>
>   Chaque étape s'annonce dans le journal 300 ms avant d'être faite. L'image ne contient pas `aoc.bin` (`AOC_FW=0`) : le noyau lit la copie de `/var`.
>   - **Essai 50 (image 39, 18 h 57)** :
>     - le son marche avec le firmware lu dans `/var` (« THE AoC IS UP »), et le pilote caméra a fait son relevé en lecture seule ;
>     - puis « the flashlight's bus (the PMIC's) is not up (torch=0?): nothing more » : la puce d'alimentation caméra est sur le bus de la lampe, et le pilote de la lampe ne démarre qu'avec `torch=3`, absent des arguments des images installées. **Rien n'a été allumé.**
>   - **Image 40** (`2e36e205…`) : la même, avec `torch=3 camera=20`. `torch=3` donne aussi la lampe de poche au Centre de contrôle (100 mA au plus, éteinte au bout de 30 s, comme sur le 8a).
>   - **Essai 51 (image 40, 19 h 02)** : le bus de la lampe démarre (LM3644, id 0x4), et la SLG51002 répond. Son id est **0xb13103**, une autre révision que celle du 8a (0xafda01). LDO12 s'allume, hsi2c_3 se lève (SDA et SCL hauts), et **ldo1 s'allume à 2,25 V et le confirme**. ldo8 (0,97 V), lui, ne dit pas VOUT_OK en 5 ms. Le pilote l'a recoupé et tout éteint proprement ; le relevé final montre tout à 0 et aucun défaut.
>   - **Image 41** (`afb65dfb…`, construite, pas encore écrite) : en `camera=20`, le pilote attend 20 ms. Sans VOUT_OK, il garde le rail allumé comme le fait Android, dont le framework ne lit jamais ce bit, **sauf si la limite de courant s'est déclenchée**. Il affiche alors l'état et le journal de défauts de la puce, ainsi que l'état du GPIO 3 du S2MPG15 (le buck).
>   - **Essai 52 (image 41, 19 h 15) : l'ultra grand-angle répond sous HakiOS.**
>     - GPIO3_SET vaut 0x60 (buck allumé). ldo1, ldo6, ldo2 et ldo4 confirment VOUT_OK.
>     - ldo8 ne dit toujours pas VOUT_OK (son état reste 0, sans défaut ni limite de courant), mais il est gardé allumé comme sous Android. Son bit d'état ne semble donc pas renseigné sur cette révision de la puce.
>     - La sortie gpio2 s'allume, puis CIS_CLK0 et le reset.
>     - **Le capteur à 0x1a sur hsi2c_3 répond `07 87` à 0x0016, l'IMX787, comme sous Android.** Il lit 0 à 0x0000-3, comme sur le 8a.
>     - Tout s'éteint ensuite : relevé final à 0, journal de défauts vide. Le son et le reste d'iOS démarrent normalement.
>   - **Suite pour une image** : un second relevé Android, en ultra grand-angle seulement, avec `rwmmio`, pour obtenir les écritures du frontal de l'ISP (CSIS, PHY, DMA). Ensuite seulement, on pourra adapter `cam_main` du 8a, qui connaît déjà le mode de l'IMX787, au lien du 8 Pro.
> - **Second relevé Android (19 h 20, ultra grand-angle seul)** : `rwmmio` (lectures et écritures MMIO), plus i2c, regulator, clk et les marqueurs LWIS, sur un tampon de 40 Mo par cœur. Le relevé brut (980 Mo) reste dans le dossier de travail.
>   - Les cœurs 0 à 3 ont débordé (le plus ancien perdu jusqu'à 109,3 à 110,65 s). Les écritures de l'ISP passent surtout par le cœur 2, couvert dès 109,3 s, et l'ouverture a lieu à 109,56 s : l'essentiel est là. Le capteur est rallumé à 111,90 s, et ses 2 102 écritures I2C viennent ensuite. Elles sont donc complètes.
>   - Le capteur ultra grand-angle diffuse de 111,995 s (0x0100 = 1) à 119,09 s.
>   - **Blocs identifiés**, par l'ordre de `/proc/vmallocinfo` (adresses masquées, `kptr_restrict` laissé à 2) et par les mêmes décalages que les tables du 8a :
>     - `isp-fe` 0x1c300000 : 10 680 écritures ;
>     - `CSIS` 0x1c040000 : 319 écritures ;
>     - sysreg 0x1c020000 (0x500 et 0x504) ;
>     - PDMA 0x1c390000 : 268 écritures.
>   - **L'ultra grand-angle du 8 Pro est sur le lien CSIS 2** (+0x20000, configuré à 111,912 s : 0x205e01 en +0x4, 0x30ac en +0x40). Sur le 8a, le principal était sur le lien 1. Le PHY (+0xc0000) reçoit 198 écritures.
>   - **Suite** : tirer de ce relevé une table de rejeu pour l'ultra grand-angle du 8 Pro, au format `replay_ev` du 8a (MMIO en adresses physiques et I2C du capteur, avec les délais), puis une `cam_cfg` sur le lien 2, et essayer une première image sous HakiOS.
>   - **Ce que le relevé montre de plus** :
>     - Android ouvre d'abord le principal (bloc 0, lien 1, fe +0x200a0 = 0x81, PHY 0x2), puis l'ultra grand-angle (fe +0x200a0 = 0x102, PHY 0x4, PDMA canal 1, 168 relances en 7 s), comme sur le 8a.
>     - Lien 2 : +0x44 = 0xbb80fa0, soit **4000 × 3000** (le principal du 8a était en 4624 × 3472), et un second canal en 4000 × 750 (+0x54).
>     - Le D-PHY du lien 2 a trois voies, en 0x1c102300, 0x2400 et 0x2500.
>     - Le démarrage du capteur compte 232 écritures I2C, de 111,907 s à la mise en diffusion à 111,995 s. Les premières sont celles du 8a (0x0136 = 0x18, 0x0137 = 0x93, 0x33f0…).
>   - **Ce qui manque pour une image en mémoire** : la liste du PDMA, que le moteur lit en mémoire à chaque image. Les écritures MMIO ne la montrent pas. Celle du 8a vaut pour le bloc 0 et du 4624 × 3472.
>   - **Image 42** (`0ae19a16…`, `camera=21`, construite, pas encore écrite) : ce que fait `camera=20`, et entre la lecture de l'identifiant et l'extinction :
>     - elle vérifie que pd-ispfe est allumé ;
>     - elle fait le SMC TZPC et lève l'isolation des PHY (comme le 8a) ;
>     - elle rejoue `husky_uw_start[]` : 232 écritures I2C et 73 écritures du lien 2, du D-PHY et de SYSREG_ISPFE, avec les délais d'Android ;
>     - elle lit pendant 1,5 s les compteurs du lien 2 : débuts et fins d'image, résolution mesurée, erreurs ;
>     - elle arrête tout comme Android à 119,09 s.
>
>     Elle ne touche ni à l'isp-fe, ni au PDMA, ni à la mémoire. Le but : savoir si les images de l'IMX787 arrivent au SoC, et à la bonne taille.
>   - **Essai 54 (image 42, 19 h 34) : LES IMAGES DE L'ULTRA GRAND-ANGLE ARRIVENT AU SoC.**
>     - pd-ispfe est allumé dès le démarrage (0x1). Le SMC TZPC rend 0, et l'isolation des PHY est levée (0 → 1).
>     - Les 232 écritures I2C passent toutes. Les trois voies du D-PHY rendent 0x3, comme sous Android.
>     - Sur le lien 2, FS et FE valent 0x3 : les canaux 0 (image) et 1 (le second, 4000 × 750) commencent et finissent leurs images.
>     - FRM_CNT passe de 3 à 37 en 1,5 s, soit **environ 24 images par seconde**, le rythme d'Android (168 relances PDMA en 7 s).
>     - INT_SRC0 et INT_SRC1 restent à 0, LOST_FS et LOST_FE à 0 : **aucune erreur ni image perdue**. VRESOL et HRESOL restent à 0 (sans doute pas mesurés dans cette configuration).
>     - Tout s'arrête proprement (lien +0x04 0x5000, PHY 0, isolation remise à 0, SLG à 0, aucun défaut), et iOS démarre normalement.
>   - **Reste pour une image en mémoire** : le frontal (`isp-fe`, bloc 1 d'après fe +0x200a0 = 0x102) et la liste du PDMA (canal 1) de ce mode 4000 × 3000.
>   - **Analyse pour la suite (19 h 45, rien de construit)** :
>     - Sur le 8 Pro, Android place l'ultra grand-angle **dans les emplacements du `cam_uw` du 8a** : bloc 1 (registres fe 0x20800 et 0x22400 ; 0x102 = blocs 1 et 8, le 8 recevant le second canal 4000 × 750), unité 0x35300 (valeur 4), groupe 0x500b8, PDMA canal 1 (fe +0x91000). Le principal reste en blocs 0 et 7, unité 0x37300, groupe 0x500e8, comme le `cam_main` du 8a.
>     - Le type de données du lien est le même que pour l'ultra grand-angle du 8a (+0x40 = 0x30ac, RAW10). Le pas serait donc 0x13c0 (4000 × 10 / 8, arrondi à 64), contre 0x14c0 pour 4208.
>     - **Plan** : un `cam_husky_uw` calqué sur `cam_uw`, servi par `fd_session()` (`/dev/hakios-camera`, que `libhakios.media` ouvre pour l'app Appareil photo) sous un nouveau `camera=22`. Il faut :
>       - une table de rejeu tirée du relevé (écritures du bloc 1 et de l'unité 0x35, PDMA canal 1, lien 2, PHY du lien 2, plus les 232 écritures I2C ; sans le bloc 0 et 7, l'unité 0x37, le canal 0 ni le lien 1 ; 0x200a0 et 0x2008c masqués à 0x2) ;
>       - la liste `uw_pdma_list` aux dimensions 4000 × 3000 (0x1070 → 0xfa0, 0xc30 → 0xbb8, 0x14c0 → 0x13c0, 0x41c0 → 0x3e80) ;
>       - l'alimentation du 8 Pro à la place de celle de `sensors[]` dans `fd_session` ;
>       - l'exposition IMX787 de `FD_MAIN` (0x020e, 0x3100) ;
>       - FLL 6351, et des lignes de 6561 ns à 24 images/s.
>     - Les scripts d'analyse (`mk42.py`, `an43*.py`, `gen42.py`) et `uw42.pkl` sont dans le dossier de travail.
>   - **Image 43** (`a133108c…`, `torch=3 camera=22`, construite, pas encore écrite) : le plan ci-dessus, appliqué.
>     - `husky_uw_replay[]` (`gen43.py`) : 447 écritures de registres et 293 écritures I2C de l'IMX787, de 109,55 s à la mise en diffusion. Elle a la même forme que le `uw_replay` du 8a : liste du canal 1 en 0x1c391004, relance 0x10, validation et départ du bloc 1 (0x2).
>     - `husky_uw_pdma_list[]` : la liste du 8a, avec 20 mots changés pour le format 4000 × 3000. Ce n'est qu'une supposition : la vraie liste d'Android est en mémoire, et le relevé ne la montre pas.
>     - `cam_husky_uw` est servie par `fd_session()`. Son alimentation passe par `husky_uw_power()`, et son exposition reprend l'IMX787 du `FD_MAIN` (FLL de 6351 au minimum et 9000 au maximum, marge de 64, 6561 ns par ligne). `libhakios.media` (dans mediaserverd) ouvre `/dev/hakios-camera` quand l'app Appareil photo filme.
>   - **Essai 55 (image 43, 20 h 46)** :
>     - mediaserverd ouvre la caméra dès le démarrage. Le capteur s'alimente, la session démarre (« streams for Darwin »), et 117 débuts d'image arrivent au bloc 1.
>     - Mais **aucune fin d'image** : le bloc 1 signale l'erreur 0x8 au deuxième début d'image, et la session passe en veille.
>     - **Cause trouvée** : le filtre de `gen43.py` écartait les écritures de l'unité 0x30000 au démarrage de l'ultra grand-angle, dont **0x30c08 = 0xa8**, l'aiguillage d'entrée (le 8a écrivait 0x1a pour son ultra grand-angle et 0x2e pour son principal ; ici, le principal écrit 0x7c). Le bloc 1 restait donc branché sur l'entrée du principal. Le filtre retient maintenant 0x30000 à 0x30fff à partir de 111,899 s.
>   - **Image 44** (`74b5ba22…`, la même avec cette correction).
>   - **Essai 56 (image 44, 20 h 50)** :
>     - Le premier `boot` a écrit devinfo (a actif, un essai) et le LUN de démarrage (1), mais le redémarrage n'a pas suivi. Le téléphone est resté sous Android.
>     - La raison de démarrage « watchdog,apc,early » de cet Android venait de la sortie de l'image 43 : son redémarrage s'est figé, sans doute à cause de la session caméra en veille.
>     - Un `reboot` simple a ensuite démarré l'image 44.
>     - **Même résultat que l'image 43** : 116 débuts d'image, aucune fin, l'erreur 0x8 du bloc 1 au premier frame. L'aiguillage n'était donc pas la seule cause, ou pas la cause du tout.
>     - Le suspect principal reste la liste du PDMA, devinée à partir de celle du 8a.
>   - **Piste pour avoir la vraie liste** : sous Android, l'appareil photo ouvert en 0,5×, chercher dans la mémoire du processus du HAL caméra (`/proc/<pid>/maps`, les mappages dmabuf, lus par `/proc/<pid>/mem` en root) la signature d'une liste du bloc 1 (`0x400b 0x0 0x….0002 0x20954 <pas>`, comme celles du 8a), puis la file du canal 1 (des entrées `0xc003, iova, 0, longueur`). On n'en garderait que les mots de la liste, sans aucune image.
>   - Les journaux de la console contiennent encore de vieux enregistreurs restés actifs : `pkill` n'existe pas dans ce Git Bash. Ils sont maintenant arrêtés par PowerShell.
> - **La vraie liste du PDMA (21 h, sous Android, appareil photo en 0,5×)** :
>   - `/proc/<pid>/mem` ne lit pas les dmabuf : ils sont mappés VM_PFNMAP, d'où EIO. Ce mksh a aussi une arithmétique en 32 bits.
>   - D'où `dmagrab` : un binaire statique aarch64, qui emprunte chaque fd dmabuf du HAL caméra par `pidfd_getfd`, le mappe en lecture seule et cherche la signature. Il ne garde que les tampons qui contiennent une liste ou une file, et ceux de 256 Kio au plus. Aucune image n'est gardée, et après extraction, seuls les quatre tampons utiles restent dans le dossier de travail.
>   - **La file du canal 1** : 62 entrées (`0xc003`, iova, 0, **6640**), qui tournent sur trois listes.
>   - **Les trois listes de 6 640 octets** : la même taille et la même forme que la liste du principal du 8a (`main_pdma_list`). Seuls l'unité (0x37 → 0x35, 0x3b → 0x3c), les blocs (0 et 7 → **8 et 1**), les tailles (4624 × 3472 → 4000 × 3000) et le compteur d'image changent.
>     - **Le bloc 1 reçoit l'image** (0x209c0, pas de 0x13c0 : ma supposition était juste sur ce point) ; le bloc 8 reçoit le second canal (0x225c0, pas de 0x13a0).
>     - Les 13 tables chargées en indirect sont aux mêmes mots et ont les mêmes longueurs que sur le 8a.
>     - Les trois copies ne diffèrent que par le numéro d'image (0x5a ou 0x5b).
>   - **Image 45** (`ed446202…`) : `husky_uw_pdma_list[]` est la liste d'Android (`genlist.py`), avec ses 39 adresses remplacées par les nôtres comme dans `main_pdma_list`. Le bloc 1 écrit l'image et son petit tampon, le bloc 8 et le reste vont au tampon de travail. Les tables sont celles du principal IMX787 du 8a (`main_tab`), et le mot de l'adresse d'image est le 30 (`fw`). Le départ reste limité au bloc 1 (0x2).
>   - **Essai 57 (image 45, 21 h 05) : LES IMAGES DE L'ULTRA GRAND-ANGLE ARRIVENT EN MÉMOIRE SOUS HakiOS.** À l'ouverture par mediaserverd au démarrage : « frame 1 in buffer 0 », « frame 2 in buffer 1 »… puis la veille, avec **109 images, 109 débuts, 0 erreur** (6178 lignes d'exposition, gain 1×, FLL 6351). mediaserverd demande les capteurs 1 et 2 : le noyau sert l'ultra grand-angle sous ces deux numéros. C'est donc la liste devinée qui causait l'erreur 0x8 des images 43 et 44.
>   - **Images 46 et 47** : l'image 45, plus `rc.jobs.huskyraw` (`camera_test raw 60 keepraw`).
>     - Sur l'image 46, `sensor 3` est refusé (EINVAL) : en `camera=22`, le noyau n'accepte que 1 et 2.
>     - **Essai 59 (image 47, 21 h 23)** : camera_test lit 60 images en 4 s (6 sautées), en **4000 × 3000, pas de 5056, Bayer 0, noir à 64, 24 images/s au plus court**. L'exposition monte jusqu'au maximum (8936 lignes, 58,6 ms, gain 16× et 1,87× numérique), mais **l'image reste noire** : R 0,6, G 0,4 et B 0,6 au-dessus du noir, 1 % au-dessus de 8.
>     - L'image gardée (`camera-2.raw`, en-tête RWFRAME1 de 120 octets, puis du RAW10) montre des valeurs autour de 64, le niveau du noir, avec du bruit. La chaîne marche donc jusqu'à la mémoire, mais le capteur ne voit pas de lumière : téléphone posé sur le dos, ou réglage du capteur (alimentation analogique, mode) à revoir.
>     - Le « frame for the host: No space left on device » est sans conséquence (la mémoire `cam_keep` de l'image pour l'hôte).
>   - **Essai 60 (image 47 redémarrée, 21 h 26, caméras vers la pièce) : PREMIÈRE PHOTO DE L'ULTRA GRAND-ANGLE SOUS HakiOS.** L'essai 59 était noir parce que le téléphone était posé sur le dos.
>     - camera_test lit 60 images en 5,4 s (29 sautées), avec une exposition de 46,9 ms à 16×. R 83, G 140 et B 70 au-dessus du noir ; balance des blancs 1,69 / 2,04.
>     - `raw2png.py` (dans le dossier de travail) dépaquette le RAW10, ôte le noir à 64, et fait un pixel par cellule 2×2 avec un gris moyen et un gamma 2,2. L'ordre **RGGB** donne des couleurs plausibles.
>     - L'image sort **tournée de 90°** : le capteur est monté ainsi dans le téléphone. Elle est aussi floue (pose longue à main levée, sans tables de netteté du 8 Pro).
>     - La photo, de la pièce de l'utilisateur, reste privée et hors du dépôt.
>   - **Image 48** (`a6b9bb81…`, essai 61, 21 h 32) : **Camera.app d'iOS montre l'aperçu en direct de l'ultra grand-angle.**
>     - Dans `xnuloader/loader.c`, `camera=22` s'ajoute à `camera_requested` (avec 13 à 16), et le chargeur met `/arm-io/isp` dans l'arbre. MobileGestalt voit alors une caméra, et l'icône de Camera.app apparaît : l'app était déjà dans le système.
>     - `rc.jobs.huskycam` : camera_avtest, le déverrouillage, puis `lsreg -o com.apple.camera`, et 90 s d'aperçu.
>     - mediaserverd : « frames of 4000x3000 from the kernel (the Back Camera) », « PrimaryScaler: the first picture given (2066x1478 420f) », l'exposition auto (41 ms, 10,9×) et la balance des blancs (R 1,69, B 2,05, environ 4364 K). Zoom 2× à l'ouverture.
>     - Capture d'écran par `shot.py`, une copie de `usbmux-shot.py` qui passe par 127.0.0.1:27015 (le service Apple de Windows) au lieu du socket Unix : l'aperçu du plafond, à l'endroit, avec des couleurs presque grises. Il n'y a pas de tuning de couleur : on obtient « no colour tuning for the s5khm2sd », puisque la caméra arrière est décrite comme le capteur du redwood.
>   - **Image 49** (`c4c54352…`, essai 62, 21 h 43) : **les couleurs.**
>     - **Rouge et bleu étaient inversés.** L'utilisateur l'a vu dans l'aperçu de l'image 48 : les câbles jaunes paraissaient bleus, et le bleu orange. Le pilote annonçait Bayer 0 (RGGB), deviné. Android dit **BGGR** pour cette caméra. `f.bayer` vaut maintenant 3 pour `cam_husky_uw`.
>     - **Le tuning de couleur vient d'Android.** `dumpsys media.camera`, caméra physique 3 (2,23 mm, 4000 × 3000), publie colorTransform1/2 (XYZ → caméra, sous A et D65) et forwardMatrix1/2. `genhusky.py` (dans le dossier de travail) en fait `camera-husky-uw.isp` (RWCISP02), placé dans `~/hackios-kernel/fw-camera-husky/` et exclu de git.
>       - Les matrices de couleur sont sRGB(D50) · forwardMatrix, avec des lignes normalisées à 1 : une pour A (jusqu'à 2856 K), une pour D65 (à partir de 6504 K), mélangées entre les deux.
>       - Six lumières de référence (7500 à 2300 K) : le neutre de la caméra, avec colorTransform interpolé sur 1/T comme dans DNG.
>       - Pas de correction d'ombrage : Android n'en publie pas de statique, alors la grille est plate.
>     - Dans `camera_device.c`, `load_tuning` prend `/redwood/fw/camera-husky-uw.isp` quand il existe, et `build.sh` l'installe depuis `../fw-camera-husky`.
>     - Résultat : « camera 1's colour tuning from /redwood/fw/camera-husky-uw.isp ». La balance des blancs passe à **R 2,10 et B 1,73, environ 4800 K**, ce qui tombe sur la référence de 5000 K (2,15 et 1,69). Avec RGGB, elle était à R 1,69 et B 2,05, le miroir exact, ce qui confirme BGGR.
>     - La capture du plafond blanc est neutre. L'utilisateur juge les couleurs « mieux », mais tout restait flou.
>   - **Image 50** (`37682ad9…`, essai 63, 21 h 51) : **la mise au point. L'aperçu est net.**
>     - La trace Android (`camtrace2-lwis.txt`) montre un second appareil sur le bus de l'ultra grand-angle (i2c-3, notre bus 2), à **0x0f** : le moteur de la lentille.
>       - Le registre 2 est le mode : 0x40 en veille (écrit à la mise sous tension), 0 en marche (écrit au démarrage du flux).
>       - Les registres 0 et 1 donnent la position sur 10 bits (0 porte les 8 bits hauts, les bits 7 et 6 de 1 les 2 bas).
>       - Android lit en boucle le registre 0x84 (l'état).
>       - Dans une pièce, Android tient la lentille entre 216 et 240 (47 positions, la plus fréquente 229).
>     - Sans réveil du moteur, la lentille restait en butée, d'où le flou.
>     - `husky_uw_focus()`, appelé dans `husky_uw_power(true)` après le reset : veille, marche, puis position 229, fixe. Avec 2,23 mm de focale, c'est net d'environ 60 cm à l'infini.
>     - Il n'y a pas d'autofocus : les images portent `HAKIOS_CAMERA_NO_FOCUS`, donc pas de macro.
>     - Capture : les dalles du plafond, la lampe et la tringle sont nettes. Le printf du moteur n'est pas apparu dans la console USB (il ne va que dans le journal du noyau).
>   - **Image 51, lampe torche et déclencheur.** `rc.jobs.huskyshot` : `torch_test`, puis Camera.app (Live Photo coupé, deux appuis sur le déclencheur).
>     - La lampe torche marche : AVFlashlight passe par `/dev/hakios-torch` à 500, puis 1000 sur 1000. L'utilisateur l'a vue s'allumer.
>     - Les deux photos sont prises, encodées en HEIC et rangées dans `DCIM/100APPLE`, mais **vertes unies** : un tampon YUV resté à zéro, 7,7 Ko de données.
>     - Cause : Camera.app s'ouvre à **2×**, et à 2× mediaserverd passe la photo dans **DeepZoom** (des noyaux Metal sur le GPU), qui rend du vide ici.
>   - **Image 52** (`rc.jobs.huskyshot2` : un appui sur la pastille de zoom, retour à 1×, puis le déclencheur) : **la photo est bonne**, `IMG_0004.HEIC` en 4032 × 3024, nette, aux bonnes couleurs. Windows la décode avec son codec HEIF (WIC).
>     - Le premier démarrage de l'image 52 a été coupé net à 22 h 04, sans panique. Le second a marché.
>     - Reste à faire : ouvrir à 1× par défaut, ou faire marcher DeepZoom.
>   - **Traces Android des trois autres caméras** (`camtrace3.sh` : Google Camera ouvert par adb, puis principale, selfie et téléobjectif à 5×) : `cam-main/front/tele-trace.txt`, entre 676 et 894 Mo, dans le dossier de travail.
>     - Les listes PDMA (dmagrab) n'ont été copiées que pour la principale. Pour la selfie et le téléobjectif, la copie est vide (à refaire).
>     - Arbre des périphériques (`/sys/firmware/fdt`, lu par `fdt.py`) :
>       - **boitata** = principale (Samsung, 0x3d sur hsi2c@10880000, notre bus 0, CIS_CLK3 à 26 MHz sur gpp9-0, reset gpp2-2) ;
>       - **dokkaebi** = selfie (0x10, CIS_CLK1) ;
>       - **oksoko** = ultra grand-angle ;
>       - **kraken** = téléobjectif (0x2d, CIS_CLK2, reset gpp6-2).
>     - `module_power_seq` de la principale : ldo1, puis S2MPG15 GPIO2, ldo8, S2MPG15 LDO26 (3,3 V) et LDO12 (1,8 V), ldo4, CIS_CLK3, le reset du ToF (gpp15-0), ldo5 (2,9 V) et gpio4 (0x1713).
>     - Les adresses de cette trace sont propres à ce démarrage : FE 0xffffffc015500000, CSIS 0xffffffc014100000 (lien 1 à +0x10000), PDMA 0xffffffc00f7f8000 (canal 0).
>   - **Caméra principale, `camera=23`, en cours.**
>     - Mode 4080 × 3072 RAW10, pas de 0x1400, environ 24 images/s (longueur d'image 13 231 lignes de 3,15 µs), flux lancé par 0x0100 = 0x0103.
>     - Blocs 0 et 7, unité 0x37300, groupe 0x500e8, PDMA canal 0 : les mêmes emplacements que la principale du 8a.
>     - La liste PDMA d'Android a la forme de celle de l'ultra grand-angle (image au mot 30) ; ses tampons de statistiques sont redirigés vers le brouillon.
>     - Le rejeu (`genmain.py`) compte 302 écritures de registres et 747 messages I2C bruts (nouveau type 2 : registres et valeurs sur 16 bits).
>     - Exposition du capteur Samsung : 0x0104, 0x0702/4, 0x020e, 0x0204 (0x20 = 1×), 0x0202 et 0x0340.
>     - Bayer GBRG (2), moteur de mise au point à 0x0c (même protocole), position 233. Tuning de couleur `camera-husky-main.isp` (caméra physique 2), choisi par `camera=23`.
>     - **Image 53** : rien ne répondait sur le bus (SCL tenu bas). Le télémètre laser (ToF, 0x29) partage ce bus et n'était pas alimenté.
>     - **Image 54** : S2MPG15 L26S_CTRL en 0x48 (0x3c → 0xfc) et le ToF sorti de son reset. Le moteur répond et le capteur prend toute la séquence, mais il y a **0 début d'image**. Le passage d'iOS à Android a ensuite figé le téléphone, revenu seul sous Android au bout de 2 min.
>     - **Image 55** : le capteur répond (id 0x08ef, 0x0100 = 0x0103), mais son compteur d'images (0x0005) reste à 255. Le lien CSIS 1 est configuré (+0x04 0x205e01, +0x44 0xc000ff0, soit 4080 × 3072) mais ne voit rien : INT_SRC, FS et FE à 0.
>     - **Image 56** : vraies attentes d'Android dans le rejeu (63, 63 et 104 ms au lieu du plafond de 20 ms), et CIS_CLK3 à 26,33 MHz (`camera_mclkmux=1 camera_mclkdiv=26` : PLL_SHARED0_D3 / 27). Même résultat.
>       - debugfs d'Android donne CIS_CLK3 à 26 MHz, mais ce sont des horloges virtuelles (CAL), sans parent visible.
>       - **Lire `/sys/kernel/debug/clk/clk_summary` a fait paniquer Android** (SError asynchrone, reboot) : ne plus le lire.
>     - **Image 57** : horloge démarrée avant le reset, comme la séquence d'Android. Même résultat.
>     - **Image 58** : compteur d'images relu après la page Samsung (0xfcfc = 0x4000) : toujours 255. sysreg +0x500 = 0x2 ; voies du PHY 1 0x1c1013-15xx à 0, 0x1c1018-1axx à 0x3. **Le capteur ne produit pas d'images** : son flux ne démarre pas, alors que ses registres répondent et que tout le rejeu passe.
>     - Pistes restantes :
>       - une alimentation qui manque ou n'est pas vraiment là : ldo8 n'annonce jamais VOUT_OK, et le rôle exact de gpio4 et de GPIO2 reste inconnu ;
>       - une lecture d'Android dont dépend le démarrage (attente d'un état prêt du microcontrôleur du capteur) ;
>       - le registre de compteur d'images du GN2, à confirmer.
>       - Utile : tracer sous Android les lectures I2C (`i2c_read`/`i2c_reply`) de 0x3d pendant l'ouverture, et vérifier les régulateurs avec `regulator_summary` (sans `clk_summary`).
>   - **Image 59** (laissée sur le téléphone) : l'ultra grand-angle (`camera=22`) avec toutes les corrections (couleurs, BGGR, mise au point), sans tâche caméra automatique au démarrage. Le code de la principale (`camera=23`) est dans le noyau, inactif.
>   - **L'icône de Camera.app n'apparaissait pas** (constaté par l'utilisateur sur l'image 59). `mg_test` répondait `still-camera = false` dès l'image 51, malgré le nœud `/arm-io/isp` du chargeur : MobileGestalt garde ses réponses dans un cache sur /var. `forget_gestalt_if_changed()` (`userland/src/init.c`) le vide quand le mode caméra change, mais ne connaissait que `camera=13` à `16`. Tous les tests passaient par `lsreg -o com.apple.camera`, qui lance l'app par son identifiant même quand l'icône est cachée. **Image 60** : 22 et 23 ajoutés. Après démarrage, `mg_test` répond `still-camera = true` (avec `rear-facing-camera` et `front-facing-camera`).
>     - **Image 61** (vérification) : une tâche `rwtouch` fait défiler les pages et l'ordinateur prend une capture toutes les 5 s. L'icône Appareil photo est revenue en **page 1**, à droite de Photos. iOS rouvrait sur la page 2, d'où l'impression qu'elle manquait.
>   - **Caméra principale, 15 décembre** (images 62 à 68, `camera=23`). Le capteur ne produit toujours aucune image : compteur 0x0005 à 0xff, lien CSIS 1 muet. Écarté :
>     - **SLG51002 0x1119** (déverrouillage des sorties, image 62) : déjà à 0 sous iOS. gpio4 (0x1713) se relit bien à 1.
>     - **Synchronisation multi-caméras** (image 63) : Android écrit 0x0a70 = 1, 0x0a72 = 0x0100, 0x0a76 = 1 sur la principale, et l'équivalent sur le téléobjectif (0x2d) ouvert en même temps. Les retirer ne change rien. Ils restent retirés par défaut ; `camera_mainsync=1` les remet.
>     - **Force de sortie de la broche d'horloge** (image 64) : l'arbre met gpp9-0 (`sensor-mclk4-fn`) en drv 2. Nouvel argument `camera_mclkdrv=N`. Aucun effet.
>     - **Relecture des registres** (image 65) : toutes les écritures du rejeu ont pris (0x0136 = 0x1800, PLL 0x0304/0x0306 = 3/0xf5, 0x0340 = 0x33af, 0x034c/0x034e = 4080 × 3072, 0x0112 = 0x0a0a, 0x0100 = 0x0103). Avec ces réglages, la cadence d'Android (ligne de 3149 ns, 24 i/s) ne tombe juste qu'avec une horloge de **24,576 MHz** (OSCCLK, mux 0), pas 26 MHz, malgré les `clock-rates` de l'arbre.
>     - **GATE_DFTMUX_CMU_CIS_CLK3** (CMU_TOP + 0x3004 + 4n, image 66) : Android y écrit 2. Il y est déjà sous iOS ; l'écriture est désormais faite dans `mclk()`.
>     - **enable (GPIO2 du S2MPG15)** (image 67) : se relit à 0x60, donc sortie haute.
>     - **Ordre d'allumage de l'arbre** (image 68) : ldo1 → enable → ldo8 → ldo4 → horloge → ldo5 → gpio4. Avec cet ordre, ldo8 donne VOUT_OK du premier coup (l'enable alimente son entrée), mais toujours aucune image.
>     - Android ne lit jamais le capteur pendant l'ouverture, il ne fait qu'écrire. Les autres puces vues sur le bus : l'OIS en 0x24 (interrogé toutes les 5 ms une fois le flux lancé) et le capteur laser en 0x29.
>     - Pistes restantes :
>       - relever sous Android l'état réel des broches et des horloges pendant que la principale tourne (debugfs pinctrl `pinconf-pins`, sans `clk_summary`), pour comparer gpp2/gpp9/gpp15 et CMU_TOP ;
>       - tracer sous Android une ouverture de la principale seule, sans le téléobjectif ;
>       - un registre de démarrage propre à ce capteur, absent de la plage tracée.
>   - **Incident** : une fois, le redémarrage iOS → Android demandé par usbmux n'a pas pris (image 66, caméra en veille). Un second essai a marché.
>   - **Écran toujours allumé (étude, 15 décembre, rien de flashé)** :
>     - Le système iOS 16.6.1 du 13 mini contient tout le code : BacklightServices, BacklightServicesHost, BacklightUIServices, `BLSAlwaysOnTimeline`, `isAlwaysOnEnabled…`, le réglage et l'action Raccourcis `is.workflow.actions.display.always-on.set`.
>     - La clé MobileGestalt qui l'active est `DeviceSupportsAlwaysOnTime` (clé obfusquée `j8/Omm6s1lsmTDFsXjsBfA` = base64(MD5("MGCopyAnswer" + nom))[:22]). Elle est lue dans une douzaine de bibliothèques. `DeviceSupportsAlwaysOnDisplay` (`2OOJf1…`) n'existe pas encore en 16.6.1.
>     - Dans libMobileGestalt, `MobileGestalt_get_deviceSupportsAlwaysOnTime` (0x19ddff3b0 dans le cache 20G81) appelle `MGGetBoolAnswer` avec la clé interne `dp7SlZZQotrh8McQoH1xFA`. La source matérielle de la réponse (propriété de l'arbre ou table par modèle) n'est pas encore trouvée.
>     - Outil : `dsc_exports.py` (scratchpad) lit la table d'exports d'une bibliothèque du cache.
>     - Côté écran, iOS parle à `MiniIOMobileFramebuffer` (`xnu/files/iokit/Kernel/MiniIOMobileFramebuffer.cpp`). Il gère déjà la luminosité et `RequestPowerChange` (sélecteur 12 : DCS 0x28/0x29) et consigne les sélecteurs inconnus (`fbtrace`). En mode toujours allumé, backboardd appellera d'autres sélecteurs, à découvrir par ce journal. La dalle du 8 Pro est LTPO et `akita_display` sait déjà changer de fréquence et de luminosité (DCS 0x51).
>     - **Essai, images 70 et 71** (`aod=1`) :
>       - Nouvel outil `userland/src/mg_set.c` (`/redwood/bin/mg_set CLÉ[=0|1]`). Il ajoute une réponse dans le `CacheExtra` du cache MobileGestalt. Le cache avait 4 clés, dont 51 dans `CacheExtra`.
>       - `init.c` note `aod` avec les caméras, si bien qu'une image sans `aod=1` repart d'un cache propre.
>       - Deux démarrages : le premier écrit la clé, le second démarre avec. `mg_test` répond alors `DeviceSupportsAlwaysOnTime = true`.
>     - **Résultats** :
>       - **Réglages › Luminosité et affichage propose « Always On Display : On »**, avec le texte d'Apple (capture : `reglages-always-on.png`, hors dépôt).
>       - SpringBoard crée un flipbook CoreAnimation (`Maximum flipbook size 0 ignored. Using 64`), et backboardd écrit `AOTEnable = true` sur le framebuffer au démarrage.
>       - **Au verrouillage, l'écran s'éteint quand même** : luminosité ramenée à 0, sélecteur 52 (valeur 0x1a2), sélecteur 81, puis sélecteur 12 (extinction). L'écran ne passe pas en mode toujours allumé, et les captures sont noires pendant les 70 s de verrouillage.
>     - **Images 72 à 77 : l'écran toujours allumé fonctionne** :
>       - **Ce qu'iOS attend.** Le mode est piloté par BacklightServicesHost, qui tourne dans SpringBoard (pas dans backboardd). Sur un vrai iPhone, CoreAnimation prépare les images de l'écran verrouillé à l'avance (le « flipbook »), et le coprocesseur d'affichage (DCP) les montre seul pendant que le processeur dort. Nous n'avons pas de DCP.
>       - **Les réglages qui débloquent.** BacklightServices a deux réglages de débogage, dans `com.apple.BacklightServices` de l'utilisateur mobile :
>         - `usePseudoFlipbook` : BacklightServices n'utilise pas le flipbook de CoreAnimation ;
>         - `transparentFlipbook` : l'écran n'est pas « blanked », et l'écran verrouillé reste dessiné en direct.
>         Avec les deux, iOS ne demande plus l'extinction (plus de sélecteur 12 au verrouillage). SpringBoard montre l'écran verrouillé sans barre d'état, et le redessine à chaque minute (captures : 5:00 puis 5:01).
>       - **Outil.** `userland/src/prefs_set.c` (`prefs_set DOMAINE CLÉ=VALEUR...`) passe par cfprefsd.
>       - **Image 72 seule** (`usePseudoFlipbook` sans `transparentFlipbook`) : l'écran restait allumé mais figé, l'horloge n'avançait pas.
>       - **Journaux.** `inject_log.c` peut maintenant lire son filtre dans `/redwood/etc/hakios.logfrom` (`LOG_FROM` de `build.sh`). Avec `INJECT_LOG="backboardd SpringBoard" LOG_FROM="Backlight CoreBrightness"` on voit tout le parcours : `AlwaysOnLive`, puis `Flipbook`, `will use pseudo-flipbook`, et le minuteur de chaque minute.
>       - **Luminosité.** CoreBrightness reçoit `CBAOTStateUpdate` (`AOTState` 1 au verrouillage, 0 au réveil), mais sa propre baisse (Aurora) n'atteint pas la dalle. La bibliothèque de backboardd (`inject.c`, `cb_aod`) passe donc `AOTState` au rétroéclairage du noyau (`hakios-aod`). `MiniIOMobileFramebuffer` tient alors la dalle à `aod_nits` (8 par défaut) et remet la luminosité demandée au réveil. Vérifié dans le journal du noyau : 8 nits au verrouillage, 172 au déverrouillage, et de nouveau 8 au verrouillage automatique.
>       - Le rétroéclairage déclare aussi `supports-aurora` quand `aod=1` (image 72). Ce n'était pas suffisant seul.
>       - **Image 77, d'usage** (`rc.jobs.aodon`, `aod=1`) : les jobs habituels, plus `mg_set` et `prefs_set` à chaque démarrage. Un démarrage sans `aod=1` efface le cache MobileGestalt et le fichier de réglages de BacklightServices (`init.c`), ce qui ramène l'extinction normale.
>     - **Images 78 et 79 : la dalle en mode basse consommation, à 1 Hz** (`hakios.akita_display.c`, `panel_lp`) :
>       - Les commandes viennent de `hk3_set_lp_mode` et `hk3_set_nolp_mode` du pilote GPL de Google (`kernel/devices/google/shusky`, `display/panel-google-hk3.c`, branche `android-gs-shusky-5.15-android14-qpr3`). Seul le protocole est repris, le détail est dans le commentaire du pilote.
>       - **Entrée** : fonctions de la dalle coupées, display off, niveau AOD, `53 24`, luminosité AOD « low » (10 nits ; `aod_high=1` : 50 nits), TE fixe à 30 Hz, **insertion automatique d'images à 1 Hz**, early exit, display on.
>       - **Sortie** : la séquence inverse, puis les réglages 120 Hz habituels, le gradué et la luminosité.
>       - **Déclenchement.** DECON0 envoyait une image à chaque TE, ce qui aurait empêché la dalle de descendre à 1 Hz. Pendant ce mode, le déclenchement est donc masqué (`TRIG_CON` : bit 4 mis, bit 0 enlevé, comme `decon_reg_set_trigger(DECON_TRIG_MASK)` de Google). Il est démasqué pour une seule image après chaque changement d'image d'iOS (`lp_push`).
>       - **Mesuré (image 78)** :
>         - au verrouillage, le TE de la dalle passe de 120 à 30 Hz : la dalle a pris son mode AOD ;
>         - 18 images envoyées en 70 s, dont 12 pour l'animation d'entrée, puis une à chaque minute ;
>         - au déverrouillage, retour à 120 Hz ;
>         - aucune erreur du pipeline.
>       - `MiniIOMobileFramebuffer` appelle ce mode par une nouvelle opération `lp`. Sans elle, il garde la luminosité tenue à `aod_nits`.
>       - **Pas vu à l'œil** : ni l'aspect réel de l'écran dans ce mode ni sa luminosité ne sont vérifiés, les captures lisent la mémoire et pas la dalle. La sortie prend environ 0,7 s.
>     - **Proximité (étude)** :
>       - Le capteur est un ams TMD3719 (« TMD3719 Proximity (wake-up) » dans `dumpsys sensorservice`). Il est alimenté par `S2MPG15_LDO5` (« L5S_PROX »), l'alimentation `sensor_3v3` du nœud `aoc@17000000` (`chre-supported`).
>       - Il est branché sur le coprocesseur AoC, pas sur le processeur principal. Android le lit par CHRE (`/dev/acd-com.google.chre`, `acd-chre_*`) en parlant à l'application capteurs de Google.
>       - Pour l'avoir sous iOS, il faudrait :
>         - que le microprogramme AoC tourne avec CHRE ;
>         - parler le protocole hôte CHRE (public dans AOSP) ;
>         - retrouver le format des messages de l'application capteurs de Google, en relevant ce qu'Android envoie ;
>         - puis éteindre la dalle quand le capteur est couvert pendant le mode toujours allumé (ou publier un service de proximité à iOS).
>       - **Chantier (images 80 à 89)** :
>         - **Le service.** Android ne passe pas par CHRE pour la proximité, mais par le cadre capteurs de Google, USF. Le service HAL `android.hardware.sensors-service.multihal` charge `sensors.usf.so` et `libusf.so`, et ouvre `/dev/acd-com.google.usf` (et `.non_wake_up`). Ses messages sont des FlatBuffers (`UsfMsgStartSamplingReq`, `UsfMsgSensorListReq`, `UsfMsgRegSampleChannelReq`…), et le schéma n'est pas dans les bibliothèques. La configuration est dans `/vendor/etc/sensors/registry/husky_common.reg` (`/dev/tmd3719/0`).
>         - **Sous HakiOS**, l'AoC publie bien `com.google.usf` : 256 cases de 1024 octets dans chaque sens, et `.non_wake_up` : 64 cases. Les deux files restent vides, l'AoC attend que l'hôte parle.
>         - **Ce qu'Android a laissé en mémoire** est effacé au redémarrage (`usf_dump=1` dans `hakios.akita_aoc.c`).
>         - **Plantage (image 82).** Lire la zone de `usf_sh_mem_doorbell` pendant que l'AoC tourne a redémarré le téléphone. Le relevé se limite maintenant aux deux files, dans les 4 premiers Mo du bloc.
>         - **Relevé sous Android (accord de l'utilisateur).** Sonde kprobe sur `aoc_service_write` (module `aoc_core`), pendant que l'écran s'éteint et se rallume et que le service capteurs redémarre (`usfw.sh`, 239 messages).
>           - Chaque message commence par un en-tête de 4 octets : le numéro de canal. Le canal 0 sert au contrôle : `{0, 0, N}` ouvre le canal N, `{0, 1, N}` le ferme.
>           - Suit un FlatBuffer `{genre, [octets]}` qui en contient un second : `{type, transaction, destinataire, charge}`.
>           - Les types relevés : 3 (recherche d'un service par UUID), 0x15 (lecture du registre), 5 (liste des capteurs), 4 (description d'un capteur), 8 (démarrer l'échantillonnage : période en ns et numéro de canal d'échantillons), 9 (arrêter : il faut la poignée rendue par l'AoC).
>           - Android allume brièvement les capteurs 55 et 59 (0,3 à 2 s) autour de chaque allumage ou extinction de l'écran : c'est sa vérification de proximité.
>         - **Le client USF existait déjà**, écrit pour l'akita (Pixel 8a) dans `hakios.akita_aoc.c` (`usf=1`/`usf=2`). Il cherche les services par UUID, donne le registre au cœur capteurs, liste les capteurs, s'abonne à l'accéléromètre, à la lumière et à la proximité, et publie le tout dans `kern.hakios.motion` (inject.c en fait l'accéléromètre et l'orientation d'iOS). Il manquait au husky son registre (`fw-sensors/usf-registry.bin`, ignoré par git).
>         - **Le registre du husky (second relevé, accord de l'utilisateur).** La même sonde, étendue à 1 Ko par message, pendant une remise à zéro de l'AoC (`/sys/devices/platform/17000000.aoc/reset`). Après le redémarrage, le HAL envoie 42 messages : 2 de type 22 (l'écran), 10 de type 24 et 6 scripts fragmentés (genre 3, 940 octets par morceau). Ce sont les fichiers `.reg` du husky et l'étalonnage d'usine du téléphone. Ce fichier est privé et n'est jamais publié.
>         - **Image 84 (`usf=1`).** Le registre est accepté (18 réponses sur 18 attendues). Le cœur capteurs liste 27 capteurs, tous virtuels : les alimentations des capteurs (L5S « PROX » et L7S « SENSORS » du S2MPG15) sont éteintes.
>         - **Image 85 (`usf=2`).** Les alimentations sont coupées puis rallumées comme le fait le pilote de Google, et 48 capteurs sont listés, dont **TMD3719 Proximity (23)**, TMD3719 Ambient Light (21) et ICM45631 Accelerometer (32). Les trois abonnements sont acceptés, l'accéléromètre envoie 50 mesures par seconde (0,7 / −0,66 / 9,77 m/s², téléphone à plat), 997 évènements en 20 s.
>         - **La poche (image 86).** Chaque changement de proximité est noté et transmis au pilote d'écran (`hakios_display_proximity`). En mode basse consommation, « proche » envoie DISPLAY OFF (0x28) à la dalle et « loin » DISPLAY ON (0x29). `aod_prox=0` désactive ce comportement ; `aod_prox_fake=N` le teste sans main (« proche » N s après l'entrée en basse consommation, pendant 10 s).
>         - **Effet de bord (images 86 et 87) : Smart Power Nap.** Avec un vrai accéléromètre, le téléphone posé immobile, `powerd` passe en Smart Power Nap environ 10 s après le début de l'écran toujours allumé, et BacklightServices le coupe (« alwaysOn suppressed by SmartPowerNap », journaux de l'image 87). Sans capteur (image 79), ça n'arrivait jamais.
>         - **Correction (image 88).** Nouvelle bibliothèque `libhakios.powerd.dylib` (`userland/src/inject_powerd.c`, injectée dans `powerd`). Elle interpose `_os_feature_enabled_impl` et répond « désactivé » pour `powerd`/`SmartPowerNap` et `CoreSmartPowerNap`, les autres drapeaux tels qu'iOS les a. Résultat : l'écran toujours allumé dure tout le verrouillage (70 s dans le test) et revient au verrouillage automatique suivant.
>         - **Le test de la poche (image 88, `aod_prox_fake=20`), deux fois de suite :** « proche » éteint la dalle (DISPLAY OFF envoyé) et « loin » la rallume 10 s plus tard ; le mode basse consommation continue. Le vrai capteur lit 5,0 (« loin »), le téléphone étant posé face vers le haut.
>         - **Image 89 (quotidienne)** : image 88 sans journaux ni test (`usf=2`, `rc.jobs.aodon`). Correctifs : `husky-proximity.patch` (pilotes AoC et écran, `build.sh`, `inject_powerd.c`).
>         - **Pas encore vérifié :** une vraie main ou une poche sur le capteur (le téléphone est posé, sans personne), et la consommation : le fil USF interroge la file toutes les 20 ms, et l'accéléromètre (50 Hz) et la proximité (100 ms) restent abonnés en permanence.
>         - **Bonus :** iOS reçoit maintenant un vrai accéléromètre et l'orientation du téléphone (face vers le haut reconnue), donc la rotation automatique des apps devrait fonctionner. Pas encore vérifié à l'écran.
>         - **Pas encore fait :** transmettre la proximité à iOS lui-même (pour éteindre l'écran pendant un appel).
>     - Reste à mesurer : la consommation de la batterie avec ce mode.
>   - **Incident à répétition** : le redémarrage iOS → Android lancé par usbmux ne prend parfois pas au premier essai (images 66 et 70). Les scripts de lancement le réessaient maintenant jusqu'à 3 fois.
>   - **Image 69** (laissée sur le téléphone, `0c237610…`) : ultra grand-angle (`camera=22`), icône Appareil photo visible, aucune tâche automatique au démarrage.
> - **Son** (`aoc`) : il a déjà été entendu le 23 novembre, en démarrage depuis la RAM (`devices/husky/STATUS.md`). Sous iOS installé (image 37), le noyau a cette fois montré :
>   - les deux amplis CS35L41 répondent et sont configurés ;
>   - l'AoC ne démarre pas : « no fw/aoc.bin in the image […] no /private/var/hakios/fw/aoc.bin on the disk either ».
>
>   Les images installées laissent `aoc.bin` de côté (29 Mo) et lisent la copie qu'`init` garde dans `/var`. Mais cette copie n'a jamais été faite : la construction cherche le firmware dans `../fw-aoc`, alors qu'il était dans `~/pixel8pro-port/firmware/fw-aoc`. Un lien `fw-aoc` est maintenant en place ; il est exclu de git par `.git/info/exclude`, et le firmware reste privé.
>
>   **Image 38** (`dd669224…`, 57,8 Mo sur 64) : elle emporte `aoc.bin` une fois ; `init` le recopie dans `/var` pour les images suivantes. **Essai 48 (18 h 39)** :
>   - `init` : « aoc.bin: kept on the data volume (29076224 bytes) » ;
>   - noyau : « THE GSA LOADED THE IMAGE in 329 ms », puis « THE AoC IS UP after 700 ms », avec 94 services ;
>   - « WHAT DARWIN PLAYS GOES TO THE SPEAKERS from here on », et le micro est disponible (`/dev/hakios-mic`).
>
>   **Vérifié par toi : le son s'entend par le haut-parleur** (une sonnerie dans Réglages). L'image 38 reste en place. Les images suivantes peuvent se passer d'`aoc.bin` (`AOC_FW=0`), puisque la copie est dans `/var`.
> - **Jauge de batterie** (13 décembre) : elle fonctionnait déjà sous iOS (pourcentage, tension, courant, température, cycles, état de charge). Ses échelles sont maintenant vérifiées sur le Pixel 8 Pro, registre par registre, contre le `maxfg` d'Android sur le même téléphone :
>   - charge actuelle : 4 240 mAh contre 4 244 ;
>   - capacité d'origine : 5 022 mAh des deux côtés ;
>   - cycles : 638 des deux côtés ;
>   - tension, température et pourcentage concordent aussi.
>
>   La « capacité pleine » d'Android est FullCapNom (0x23, 4 586 mAh) et non FullCapRep (0x10, 4 204). iOS reçoit désormais la même valeur, donc la même santé de batterie : 91 %.
>   - **Nouveau, l'arrêt à batterie vide** : hors câble, sous 1 % ou sous 3,3 V pendant trois lectures de suite (15 s), le téléphone s'éteint proprement, comme « Éteindre » d'iOS (systèmes de fichiers démontés). Sans ça, le PMIC coupe net, `/var` doit rejouer son journal et les dernières écritures sont perdues. Réglages : `battery_stop=`, `battery_stop_mv=`, et `battery_stop_dry=1` pour un essai qui annonce l'arrêt sans le faire.
>   - Les changements sont dans `husky-battery.patch`, avec deux images :
>     - **l'image 34, d'essai** : `charge=0`, le téléphone tourne sur sa batterie, câble branché ; plus le seuil forcé, en mode annoncé seulement. **Essai 44 (17 h 45), vérifié.** Le courant passe de +118 mA à environ −550 mA : la charge est bien coupée. La règle d'arrêt se déclenche au bout de trois lectures et dit qu'elle n'éteindrait pas, le câble étant branché. Les relevés de la jauge sont « 4234 of 4586 mAh, 638 cycles, 5022 mAh designed ». Écran allumé, la consommation est d'environ 600 mAh/h, soit à peu près 7 h 30 sur une charge.
>     - **l'image 35, normale** : avec la correction USB de l'image 33. **Écrite dans `boot_a` à l'essai 45 (17 h 57) et vérifiée.** Le préfixe a été gardé, Compteur et Sileo se sont enregistrés, la charge est rétablie (618 mA, « charging ») et le seuil est revenu à 1 % ou 3,3 V. Elle reste en place. Le long test USB reste à faire.
>   - **Réglages > Batterie > État de la batterie ne se chargeait pas** (essai 45, vu par toi). La page affiche une roue d'attente tant que `+[BatteryUIResourceClass batteryDataUnavailable]` répond oui (lu dans `BatteryUsageUI.bundle`), c'est-à-dire tant qu'il manque une de ces quatre réponses :
>     - l'état de gestion des performances : `perfManagementState` dans les préférences de powerlogd, plus `thermalmonitord` ;
>     - l'état de service et la capacité maximale : « Battery Service State » et « Maximum Capacity Percent », que powerd calcule à partir de ses relevés gardés dans le conteneur de powerlog ;
>     - l'authenticité : la puce `AppleAuthCPRelay`.
>
>     Rien de tout ça n'existe ici. **Correctif, image 36** (`ebefa9ed…`, pas encore écrite) : `libhakios.prefs.dylib` (`src/inject_prefs.c`) dans Réglages. Il remplace chaque réponse **seulement quand elle manque** :
>     - performances : « normales » (2) ;
>     - service : rien à signaler (0) ;
>     - capacité maximale : NominalChargeCapacity / DesignCapacity de notre jauge, soit 91 % ;
>     - authenticité : la réponse d'un téléphone sans puce d'authentification (0). Cela ne prétend pas que la batterie est d'Apple, ni le contraire.
>
>     Chaque remplacement s'annonce une fois sur la console, et la bibliothèque ouvre toujours le chargeur de tweaks. Le patch est `kernel-battery-health-ui.patch`.
>   - **Essai 46 (image 36, 18 h 21) : la page s'affiche.** La console montre trois réponses remplacées : authenticité, performances et état de service. La capacité maximale vient de powerd lui-même et vaut **85 %**, que tu as lu sur le téléphone.
>   - **Pourquoi 85 % et pas 91 %.** powerd garde la capacité qu'il a déjà affichée dans `com.apple.batteryhealthdata`, sous `/var/MobileSoftwareUpdate/Hardware/Battery`, et ne fait que la **baisser**. Une capacité plus haute n'est jamais reprise : c'est voulu par iOS. Ce relevé date des images d'avant la 35, qui donnaient FullCapRep comme charge pleine. **Image 37** (`e40ff57b…`, écrite à l'essai 47 à 18 h 26 : `init` a effacé 1 fichier, préfixe gardé, applications enregistrées) : `init` efface ce relevé **une seule fois** (`battery_health_record_once`, marqueur `/private/var/db/hakios-battery-health-fullcapnom`). powerd repart alors de FullCapNom, soit 91 %, puis le fait baisser lui-même avec l'usure. **Vérifié par toi : la page affiche 92 %.** La jauge donne 4 586 sur 5 022 mAh, soit 91,3 %, et powerd arrondit au-dessus. Ce chiffre est celui de powerd, pas du correctif. L'image 37 reste en place.
>
> **Patchs à appliquer** après ceux ci-dessus :
> - `husky-touch-ftm5-wire.patch` (12 commits). Les 11 patchs `husky*` s'appliquent dans l'ordre sur 7770bd0 et donnent exactement l'arbre final (revérifié le 12 décembre).
> - Côté dépôt du noyau :
>   - `kernel-loader-fulllog.patch` : le chargeur renvoie le journal complet du noyau jusqu'à 128 Ko, au lieu des 16 derniers Ko ;
>   - `kernel-hello-busy.patch` : `hello` affiche les fréquences toutes les 5 s et, avec `hello_wait` d'au moins 90, calcule pendant 30 s pour faire monter les fréquences ;
>   - `kernel-ios-build.patch` : la partie iOS se construit sous Linux. Il ajoute `XNU_CLANG_DIR` (le compilateur théos, pour arm64e), les en-têtes libc++ du SDK et `NO_SYSTEM=1`.
> - `kernel-hfs-xnu8796.patch` sert seulement à qui voudrait compiler 6cd8689. Ça ne suffit pas : l'édition de liens échoue quand même.
>
> **Pour les essais**, voici les arguments de l'image 28 (iOS depuis la RAM, `FLASH_ROOT=1`, `devices/husky/mk-first-boot.sh`) :
>
> `cpus=9 dvfs=1 cpuidle=1 ufs=2 usbmux=1 ufs_write=1 wifi=8 wifi_4398=1 wifi_counters=30 fbwidth=1344 fbheight=2991 fbscale=3 fbsubtype=2778 ignition_force_dylib_root=cryptex launchd_unsecure_cache=1 loader_return_after=86400 display_hz=120 anim_max=1 ca_metallib=/redwood/share/ca-share/QuartzCore-default.metallib hakios_arm64e=1`
>
> - 9 cœurs, fréquences, veille, USB, stockage en lecture seule sauf `/var` (zone de données de `darwin`, `ufs_write=1`), Wi-Fi (BCM4398, `wifi_noagg=2` par défaut), GPU Mali et affichage à 120 Hz.
> - `fbwidth=1284 fbheight=2778` à la place des valeurs `fb…` : l'ancienne taille, celle de l'iPhone 13 Pro Max, avec une bordure.
> - Pas encore essayés : AoC/son, jauge de batterie.

Étude du 11 décembre 2026, faite en lisant le code des deux projets Pixel 8 et les device trees publics de Google
(`kernel/devices/google/shusky` et `kernel/devices/google/zuma`, branche `android-gs-shusky-6.1-android16`).
Rien n'a été compilé ni lancé sur un téléphone.

## 1. Les deux projets Pixel 8

### 3kierz/hackios-devices-shiba : la base à reprendre

- Dernier commit : 24/11/2026 (`7770bd0`), 133 commits.
- **iOS démarre réellement sur un Pixel 8** (`INSTALL-PLAN.md`, « 26e démarrage », 23/11).
  - Le système vient de l'iOS 16.6.1 de l'iPhone 13 mini, installé dans une partition `darwin` découpée dans `userdata`.
  - SpringBoard, l'écran de verrouillage et la barre d'état fonctionnent.
  - Le Wi-Fi marche (BCM4398), YouTube aussi. Metal tourne sur le Mali, le son, le tactile, les boutons et l'USB (vu comme un iPhone) aussi.
- Ce n'est pas un projet isolé. C'est un *dépôt d'appareil* qui se branche sur :
  - `Martinvlba/hakios-xnu-kernel` : le noyau XNU, l'userland et les outils (`make kernel`, `userland/build.sh`, `tools/mkubootimg.py`…) ;
  - `oosexgang/hakios-uefi`, PR 2 : la commande `hakios` d'U-Boot et `xnuloader` ;
  - `Martinvlba/hakios-devices-akita` : le portage Pixel 8a d'où viennent tous les pilotes `hakios.akita_*.c`.
    Le nom « akita » désigne la famille de pilotes zuma, pas uniquement le 8a.
- Chaîne de démarrage : `fastboot boot` (en RAM) → U-Boot (le leur) → xnuloader à EL2 (`platform akita`) → XNU à EL1 → init HakiOS → launchd d'Apple.
- Pour récupérer les journaux, on lit `bldr_log` après redémarrage (`pull-log.sh`), puis en direct par USB (`tools/usbmux-log.py`).
- **Aucun fichier LICENSE.** Fais un fork sur GitHub (ce que les conditions de GitHub autorisent) plutôt que de recopier le code ailleurs, et demande à l'auteur avant de redistribuer.

### x-eon-max/hackios-shiba-lab : à garder seulement comme référence

- 17 commits, tous du 24 au 25 octobre 2026.
- Tout ce qui est annoncé comme fonctionnel tourne **dans QEMU**. Sur le vrai téléphone, le projet ne fait que copier des fichiers par ADB.
- Plusieurs affirmations ne correspondent pas à ce que le premier projet a trouvé sur le vrai téléphone :
  - il annonce un tactile Samsung S6SY79x, alors que c'est un Goodix GT9916 ;
  - il parle d'une puce « Mali-G715 Immortalis » à 10 cœurs ;
  - il repose sur une traduction Metal→Vulkan.
- Il fournit aussi un `loader.efi` précompilé dont on ne connaît pas l'origine.
- À ne pas utiliser comme base.

## 2. Ce qui change sur le Pixel 8 Pro

Tiré de la comparaison `zuma-shiba-*.dts*` / `zuma-husky-*.dts*` de Google.

| Partie | Pixel 8 (shiba) | Pixel 8 Pro (husky) | Travail |
|---|---|---|---|
| SoC, GIC, UFS, USB, PCIe, ACPM, AoC, Mali | zuma | zuma, mêmes fichiers `zuma/` | aucun en principe |
| **RAM** | 8 Go (4 × 2 Gio) | **12 Go** | bancs `memory@` et `/reserved-memory` à relire **sur ton téléphone** |
| **Écran** | google-bigsurf / shoreline, 1080 × 2400 | **google-hk3** (Samsung), **1344 × 2992** | le plus gros chantier côté affichage (voir §3) |
| **Tactile** | Goodix Berlin-D (`goodix,brl-d`) | **ST FTM5** (`st,fts`, `ftm5_fw.ftb`), axes X/Y inversés | **nouveau pilote**. Même bus `spi_20`, mêmes broches (IRQ `gpn0-0`, reset `gpp21-2`), même alimentation (LDO4M 3,3 V, LDO25M) : la mise sous tension d'U-Boot (`zuma touch`) devrait marcher telle quelle |
| Audio (AoC) | board-id 0x40302, « SB3 » | **0x40202, « HK3 »** | une constante (fait dans le patch) |
| Haptique | CS40L26A 11 V, f0 145 Hz | même fichier `zuma-shusky-haptics.dtsi` | aucun |
| Thermique | thermistances de `zuma-shusky-thermal.dtsi` | même fichier ; formule « skin » de `thermal_info_config_husky.json` | vérifier la formule |
| Wi-Fi / BT | BCM4398 | BCM4398 (à confirmer avec `pcie=5`) | aucun en principe |
| Board id | 0x40306 | 0x40206 | informatif |
| En plus sur le Pro | — | UWB (qm35 sur `spi_18`), thermomètre | à ignorer |
| Caméras, GNSS, modem | non portés | non portés | — |

## 3. Le point délicat : l'écran

`drivers/display/hakios.akita_display.c` code en dur `FB_WIDTH 1080` / `FB_HEIGHT 2400`. Il place aussi **3 tampons de
0x9f8000 octets à partir de 0xfac00000**, juste sous `dss_log_reserved@fd3f0000`.

En 1344 × 2992 × 4, un tampon fait environ 0xF5A000. Trois tampons ne tiennent plus à cet endroit : ils écraseraient
`dss_log` et `bldr_log` (0xfd800000), qui sert justement à récupérer les journaux.

Il faut donc :
1. rendre la taille de l'écran paramétrable, avec un `panel_kind` HK3 ;
2. déplacer les tampons 2 et 3 dans une zone libre et réservée, par exemple à côté de `hakios-payload` ;
3. porter depuis `panel-google-hk3.c` (google-modules/display) les commandes de fréquence 60/120 Hz et la table de luminosité ;
4. vérifier sur le téléphone que l'image de démarrage (splash) est bien à 0xfac00000. Le commentaire du DTS cite `derekross/omarchy-mobile` (Linux sur husky) pour cette adresse.

iOS dessine en 1125 × 2436 (iPhone 13 mini) : la mise à l'échelle existante (DPP) doit viser 1344 × 2992.

### Fait dans `husky-display-hk3.patch` (vérifié à la compilation seulement)

- **Taille lue sur le matériel.** Le pilote lit la taille dans le registre `RDMA_IMG_SIZE` de DPP0, tel que le bootloader l'a laissé.
  Il accepte 1080 × 2400 (Pixel 8), 1344 × 2992 (hk3 WQHD) et 1008 × 2244 (hk3 FHD).
  Le hk3 a deux modes et on ne sait pas encore lequel le bootloader utilise : c'est pour ça que la taille est lue et non codée en dur.
- **Tampons recalculés selon la taille.**
  - En 1080 × 2400, l'emplacement reste **identique au Pixel 8** (4 emplacements de 0x9f8000 à partir de 0xfac00000).
  - En 1344 × 2992, un emplacement fait 0xf58000 et seuls 2 tiennent sous `dss_log`.
    Les emplacements 1 à 3 vont à `display_slots_at=0xeb000000`, ajouté aux valeurs par défaut de `husky.config`.
    Cette zone est réservée dans `zuma-husky.dts` (`hakios-display@eb000000`), **à vérifier comme libre dans le fdt de ton téléphone**.
  - Sans cet argument, le pilote se replie sur 2 emplacements et 2 tampons.
  - Le test d'échelle (`display_scale=1`) met son image dans l'emplacement 1 au lieu de 0xfb800000, qui tomberait dans le tampon principal.
- **`panel_name=hk3`.** Le panneau est choisi automatiquement d'après la taille ; on peut le forcer avec `panel_name=`.
- **Fréquence 60/120 Hz** : la séquence de `hk3_set_panel_feat` de Google, en mode HS manuel, sans HBM. Elle règle :
  - le TE (fixe à 120 Hz, variable à 60 Hz) ;
  - le mode HS ;
  - le bloc « early exit » ;
  - la fréquence manuelle (60 00 / 60 01), puis F7 0F.

  Les réglages IRC et TE2 sont laissés tels que le bootloader les a mis.
- **Luminosité** : la table de `hk3_brightness_capability`, de 196 (2 nits) à 3307 (1000 nits), puis le HBM de 3308 à 4095 (jusqu'à 1600 nits). Le gradué progressif (WRCTRLD 0x28) utilise la même valeur que sur le Pixel 8.

À voir au premier démarrage :
- la ligne `akita_display: W x H, N slots…` ;
- puis `display_hz=120`, qui doit compter environ 120 frame dones.

Si l'écran clignote ou devient noir, enlève `display_hz` pour revenir à la fréquence du bootloader, et `display_panel=0` pour n'envoyer aucune commande au panneau.

## 3 bis. Le tactile ST FTM5 (`husky-touch-ftm5.patch`, vérifié à la compilation seulement)

Le pilote Goodix existant (`hakios.akita_touch.c`) garde tout le code d'horloge, de bloc USI et de contrôleur SPI : bus, broches et alimentations sont les mêmes sur le 8 Pro. On lui ajoute le protocole FTM5, choisi avec `touch_chip=fts`. Ce protocole a été relevé dans le pilote `fts_touch/ftm5` de Google ; le code est écrit à neuf.
- **Accès aux registres** : lecture avec `FB` et une adresse sur 32 bits (un octet factice revient d'abord), écriture avec `FA`.
- **Démarrage** :
  1. reset par la broche (10 ms), puis attente de l'événement « controller ready » (`03`) ;
  2. lecture de l'identifiant de la puce à 0x20000000 (attendu : `36 40`) et de la version du firmware ;
  3. mise en route du balayage (`FA 20 00 00 00 00 00` puis `A0 00 FF`).
- **Lecture des contacts** : la file d'événements de 8 octets est interrogée en boucle (`87`) :
  - doigt posé (`13`), doigt déplacé (`23`), doigt levé (`33`) ;
  - X et Y sur 12 bits, mis à l'échelle de 1344 × 2992 ;
  - paume (4) et grip (7) ignorés ;
  - événements d'état et d'erreur affichés dans le journal ;
  - si la puce redémarre d'elle-même, le balayage est relancé.
- Les contacts passent par la même comptabilité que ceux du Goodix : répétition d'un doigt immobile, statistiques, `touch_jumps=1`.
- `husky.config` remet `CONFIG_HAKIOS_AKITA_TOUCH=y` et ajoute `touchscreen=1 touch_chip=fts`. Le Pixel 8 n'est pas touché : Goodix reste le choix par défaut.

À voir au premier démarrage :
- `akita touch: fts: controller ready…`, puis `chip 36 40, firmware …`, puis `scanning on` ;
- ensuite, `finger N at X, Y` pour les 40 premiers contacts.

Si les contacts arrivent inversés, ajoute `touch_flip=3`. La propriété `st,sensor_inverted_x/y` du device tree dit peut-être qu'il le faut, mais ce n'est pas certain.

Si la puce ne répond pas (`chip id` différent de 36 xx), vérifie que la commande d'U-Boot `zuma touch` l'alimente bien. Sur le Pixel 8, elle met LDO4M à 3,3 V, et c'est aussi la tension du 8 Pro.

## 4. Le patch fourni (`husky.patch`)

Il s'applique sur `hackios-devices-shiba` au commit `7770bd0`. **Il n'a pas été testé.**

- Renomme les fichiers propres à l'appareil en `husky` :
  - `configs/husky.config` et `husky_defconfig` ;
  - `hakios-husky.env`, `hakios_husky_defconfig` et `zuma-husky.dts` côté U-Boot ;
  - `mk-first-boot.sh` pointe vers `build/husky` et `-d husky`.
- `zuma-husky.dts` :
  - modèle, `compatible = "google,husky"` ;
  - framebuffer 1344 × 2992 ;
  - un **`#error` volontaire** tant que la mémoire n'a pas été relevée sur ton téléphone. Démarrer avec la carte mémoire du Pixel 8 serait une mauvaise idée.
- `hakios.akita_aoc.c` : board-id 0x40202.
- `husky.config` : pilote tactile Goodix retiré, `touchscreen=1` enlevé des valeurs par défaut.
- `device.conf` : réécrit avec l'état réel de husky (rien n'a encore tourné).

Faits depuis, dans des patchs à part : l'écran (§3), le tactile (§3 bis) et les outils (§4 bis).

Application, dans ton fork du dépôt :

```sh
git checkout -b husky 7770bd0
git am husky.patch husky-display-hk3.patch husky-touch-ftm5.patch husky-tools.patch husky-phase0.patch husky-memory-storage.patch husky-firmware.patch
```

`husky-phase0.patch` (deux commits) : le relevé du stockage dans `pull-boot-info.sh`, l'outil `tools/husky-facts.py` qui compare la mémoire et le stockage relevés à ce que le port suppose, ses tests, et un `.gitattributes` (fins de ligne Unix, sinon Git Bash refuse les scripts sous Windows). Le mode d'emploi pas à pas est dans [PHASE0.md](PHASE0.md).

## 4 ter. Phase 0 faite sur ton téléphone (`husky-memory-storage.patch`)

Relevé du 11 décembre 2026, sur ton Pixel 8 Pro 128 Go (Android 16 `BP4A.251205.006.E1`, bootloader `ripcurrent-16.4-14097582`). Les résultats bruts, sans numéro de série, sont dans [releve/facts.txt](releve/facts.txt) et [releve/summary.txt](releve/summary.txt).

- **Mémoire : 12 Go en 6 bancs de 2 Go.** Ce sont les 4 bancs du Pixel 8, plus 2 au-dessus (0xa00000000 et 0xa80000000). Dans `zuma-husky.dts`, le nœud mémoire passe à 6 bancs, et le defconfig U-Boot passe à `CONFIG_NR_DRAM_BANKS=6`. U-Boot s'installera dans le banc le plus haut (0xa80000000), que Linux n'utilise pour aucune de ses réservations.
- **Zones réservées en RAM :** elles sont toutes identiques à celles du Pixel 8, sauf `pkvm_guest_firmware`, plus petite : 0xc0000 au lieu de 0xd0000. Les 3 zones qu'Android place sous 0x80000000 ne sont pas de la RAM et restent hors du DTS, comme sur le Pixel 8.
- **Les zones de HakiOS sont libres sur ton téléphone :** chargeur (0xf0000000), tampons d'écran (0xeb000000) et splash (0xfac00000).
- **Le `#error` est levé** (`HUSKY_MEMORY_CHECKED` défini). Le DTS compile avec `cpp` et `dtc`. Une fois compilé et relu par l'outil, il correspond à la carte de ton téléphone.
- **Stockage :** le verdict est cohérent. L'en-tête GPT, les entrées, leurs sommes de contrôle et les valeurs système concordent. Ce sont exactement les valeurs d'un Pixel 8 de 128 Go, désormais dans `husky_install.py` : `userdata` est `sda34` et commence au bloc 2449894. **Un Pixel 8 Pro d'une autre capacité a d'autres valeurs : il faudrait refaire le relevé.**
- **Correctif Windows :** sous Git Bash, les chemins Android (`/data/local/tmp`) étaient réécrits en chemins Windows, et rien n'était transféré. Les deux scripts de relevé excluent maintenant ces chemins de la conversion (`MSYS2_ARG_CONV_EXCL`).

### Firmwares (`husky-firmware.patch`)

Récupérés le 11 décembre avec `pull-firmware.sh`, qui ne fait que lire. Ils sont dans le dossier `firmware/` (44 Mo) : `fw-gpu`, `fw-haptic`, `fw-audio`, `fw-aoc` et `fw-wifi`, à placer à côté du noyau, comme sur le Pixel 8. **Ce sont des fichiers de Google : à garder pour toi, sans les publier.**

- **Tous les fichiers lus par les pilotes sont présents** : vibreur CS40L26, deux amplis CS35L41, `aoc.bin`, Wi-Fi 4398 d0, Bluetooth `BCM.hcd`.
- **GPU :** Android 16 fournit les versions r52p0 à r54p1 du firmware Mali, alors que le Pixel 8 tournait avec r54p2 (Android 17). Le pilote prend maintenant r54p1 quand r54p2 manque, et le signale dans le journal. C'est la même famille de firmware, mais **ce n'est pas encore testé**. Si le GPU coince à cette étape, passer à Android 17 est la première piste.
- **Wi-Fi :** ton module est **exactement celui du Pixel 8 testé**. Le pilote d'Android a choisi `bcmdhd.cal_USI_G5SN_9957_V17` et `fw_bcmdhd.bin_4398_d0`. Le script récupère maintenant toutes les calibrations. Il recopie celle choisie par Android sous le nom `bcmdhd.cal_4398`, celui que lit le pilote.

**Android 16 suffit.** HakiOS ne garde d'Android que son bootloader et ces fichiers. Si tu changes de version d'Android, refais le relevé de la phase 0 (`pull-boot-info.sh`) et celui des firmwares : la carte mémoire pourrait bouger.

Le journal du bootloader (`/proc/bldrlog`) est vide sur ce noyau Android 16. Il ne servait qu'à confirmer l'adresse du splash, déjà vérifiée libre.

## 4 bis. Les outils (`husky-tools.patch`)

**Le noyau de base n'a besoin d'aucune modification.** Ses outils trouvent un appareil par son dossier : `devices/<nom>/device.conf`. Ils prennent déjà le nom en paramètre : `make DEVICE=husky`, `mkubootimg.py -d husky`, `uefi/u-boot/build.sh husky`. Une entrée dans `devices/manifest.conf` reste facultative. Elle ne sert qu'à `hakios-device.py sync`.

Le patch corrige donc le dépôt d'appareil lui-même (60 fichiers, surtout des chemins) :
- **Chemins :** `devices/shiba` devient `devices/husky` partout (scripts, notes des pilotes, fichiers U-Boot). Le dossier de travail `~/shiba` devient `${HAKIOS_HOME:-$HOME/husky}`.
- **Fichiers renommés :** `shiba_install.py` devient `husky_install.py`, et `shiba-usb.sh` devient `husky-usb.sh`.
- **Garde-fou sur les partitions.** Les valeurs de stockage du Pixel 8 étaient codées en dur : taille de l'unité de stockage, numéro et premier bloc de `userdata`. Elles sont fausses sur un 8 Pro, qui existe en 128 Go à 1 To. Comme `carve.py` construit une nouvelle table de partitions à partir de ces valeurs, elles sont maintenant **vides**. `carve.py` et `darwin-write.py` refusent de démarrer tant que tu ne les as pas relevées sur ton téléphone. Le fichier `husky_install.py` explique d'où vient chacune. `backup.py`, qui ne fait que lire, fonctionne toujours.
- **Un seul appareil zuma à la fois dans `devices/`.** Le Pixel 8 et le 8 Pro déclarent les mêmes pilotes, et le contrôle de configuration du noyau refuse un pilote déclaré deux fois. `mk-first-boot.sh` s'arrête avec un message clair si `devices/shiba` est aussi présent.
- **`device.conf` :** l'écran passe à `partial`. La ligne `memory`, qui n'est pas une rubrique reconnue par `hakios-device.py`, devient un commentaire.

Vérifications faites :
- Les règles de `hakios-device.py check` et des valeurs par défaut de `hakios-config.py`, réécrites de mon côté sans exécuter leur code, passent. Les 24 paramètres par défaut sont tous lus par un pilote, y compris `display_slots_at`, `touchscreen` et `touch_chip`.
- La syntaxe de tous les scripts Python et shell modifiés est valide.
- Les deux garde-fous ont été testés.
- Les quatre patchs s'appliquent à la suite sur `7770bd0`.

Rien n'a été compilé pour de vrai.

Mise en place (dans WSL2) :

```sh
git clone https://github.com/Martinvlba/hakios-xnu-kernel.git hackios-kernel -b akita-port
cd hackios-kernel
git clone <ton fork, branche husky> devices/husky     # et pas de devices/shiba à côté
make DEVICE=husky ...                                  # puis devices/husky/mk-first-boot.sh, comme le README du Pixel 8
```

## 5. Plan de travail proposé

1. **Phase 0** (guide complet : [PHASE0.md](PHASE0.md)), **faite le 11 décembre**, firmwares compris (§4 ter) :
   - sauvegarde complète ;
   - root du téléphone (déverrouiller le bootloader **efface tout le téléphone**) ;
   - `pull-boot-info.sh` pour récupérer `fdt.dtb` (mémoire, carve-outs), le journal du bootloader (nom du panneau, adresse du framebuffer) et les en-têtes de boot ;
   - `pull-firmware.sh`.
2. **Premier démarrage `hello`** en RAM (`FIRST_ARGS="cpus=1"`), **guide complet : [BOOT1.md](BOOT1.md)**. Ton téléphone confirme déjà le format de l'image de boot (v4, LZ4, 64 Mo), l'écran hk3 en 1344 × 2992 et des adresses du SoC identiques à celles du Pixel 8. Il reste l'adresse du framebuffer, que seul ce démarrage pourra confirmer : U-Boot doit s'afficher, puis xnuloader et XNU, puis « Hello from user space on Darwin! ». Un redémarrage ramène sur Android.
3. Les éléments un par un, comme sur le Pixel 8 : `cpus=9`, `buttons=1`, `pcie=5` (doit afficher chip 0x4398), `haptic`, `amp`/`aoc`, `mali=9`, `thermal=1`.
4. **L'écran en hk3** (§3), puis **le pilote ST FTM5**.
5. Seulement ensuite : la partition `darwin` (**efface les données Android**) et iOS complet, en suivant `INSTALL-PLAN.md`.
   Les valeurs de stockage de `tools/husky_install.py` sont celles de ton téléphone de 128 Go (§4 ter).

## 6. Ce qu'il te faut

- Un PC avec WSL2 pour compiler :
  - theos, avec son SDK iOS 16.5 et sa toolchain ;
  - clang, lld, lz4, 7zip, gcc-aarch64 ;
  - `platform-tools` côté Windows pour `fastboot`.
- Ton propre IPSW iPhone14,4 16.6.1. Les fichiers d'Apple ne sont jamais dans les dépôts.
- Le Pixel 8 Pro **dédié aux essais**.
