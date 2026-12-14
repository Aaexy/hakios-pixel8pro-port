# Phase 0 sur le Pixel 8 Pro : relever la mémoire et le stockage

**But :** lire sur ton téléphone deux séries de valeurs que le port ne peut pas deviner :

- **La carte mémoire (12 Go).** Ce sont les blocs de RAM et les zones que le bootloader réserve. Sans elle, le build U-Boot s'arrête exprès (`HUSKY_MEMORY_CHECKED`).
- **Le stockage.** Ce sont la taille de l'unité et la position de la partition `userdata`. Sans ces valeurs, `carve.py` et `darwin-write.py` refusent de tourner.

**Le relevé lui-même ne fait que lire.** Il ne modifie rien sur le téléphone. Mais il faut le root, donc un bootloader déverrouillé :

> ⚠️ **Déverrouiller le bootloader efface tout le téléphone** : photos, applis, comptes, eSIM comprise selon les opérateurs. Ça ne se fait qu'une fois. HakiOS en aura besoin de toute façon, car `fastboot boot` est refusé sur un bootloader verrouillé.

Ce que tu as déjà sur ton PC : `adb` et `fastboot` (dans `C:\adb`), Python 3 et Git Bash.

---

## Étape 1 : sauvegarder

- Sauvegarde Google (Paramètres → Système → Sauvegarde), photos, messages.
- **Applis d'authentification à deux facteurs** (Google Authenticator, applis bancaires) : transfère-les ou note les codes de secours **avant**.
- eSIM : vérifie auprès de ton opérateur comment la réinstaller.

## Étape 2 : déverrouiller le bootloader

1. Paramètres → À propos du téléphone → touche 7 fois « Numéro de build ».
2. Paramètres → Système → Options pour les développeurs :
   - **Déverrouillage OEM** : activé. S'il est grisé, ton modèle est verrouillé par l'opérateur (certains Pixel américains) et on s'arrête là.
   - **Débogage USB** : activé.
3. Branche le téléphone et accepte l'empreinte du PC sur l'écran. Puis, dans PowerShell :

```powershell
C:\adb\adb.exe reboot bootloader
```

```powershell
C:\adb\fastboot.exe flashing unlock
```

4. Sur le téléphone, choisis « Unlock the bootloader » avec les touches de volume, puis valide avec le bouton d'alimentation. **C'est ici que tout est effacé.**
5. Le téléphone redémarre sur Android neuf. Refais l'étape 2.1 et 2.2 (Débogage USB).

Au démarrage, un avertissement orange s'affiche désormais : c'est normal.

## Étape 3 : rooter avec Magisk

1. Note ton numéro de build exact (Paramètres → À propos du téléphone → Numéro de build).
2. Télécharge **l'image d'usine officielle « husky »** correspondant exactement à ce build sur le site de Google (developers.google.com/android/images). Extrais-en `init_boot.img` : il est dans le zip `image-husky-….zip`, lui-même dans le zip principal.
3. Installe l'application **Magisk** depuis son dépôt officiel (github.com/topjohnwu/Magisk, onglet Releases) et rien d'autre.
4. Copie `init_boot.img` sur le téléphone. Dans Magisk : Installer → « Sélectionner et patcher un fichier » → `init_boot.img`. Récupère sur le PC le fichier `magisk_patched-….img` créé dans Téléchargements.
5. Flashe-le :

```powershell
C:\adb\adb.exe reboot bootloader
```

```powershell
C:\adb\fastboot.exe flash init_boot magisk_patched.img
```

```powershell
C:\adb\fastboot.exe reboot
```

6. Vérifie le root : la commande suivante doit afficher `uid=0(root)`. Accepte la demande de Magisk qui apparaît sur l'écran du téléphone.

```powershell
C:\adb\adb.exe shell su -c id
```

**Pour annuler le root plus tard :** flashe `init_boot.img` d'origine (non patché) avec la même commande `fastboot flash init_boot`.

## Étape 4 : le relevé

Dans **Git Bash** (pas WSL, qui ne voit pas l'USB), depuis ton clone du fork, branche `husky`, avec les 5 patchs appliqués. Le dossier doit s'appeler `devices/husky`, comme dans le noyau.

Ton Git convertit les fins de ligne au format Windows (`core.autocrlf=true`), et bash refuse alors les scripts avec l'erreur `$'\r': command not found`. Clone donc avec la conversion coupée :

```sh
git clone -c core.autocrlf=false <ton fork> devices/husky
cd devices/husky && git checkout -b husky 7770bd0
git am ../../husky.patch ../../husky-display-hk3.patch ../../husky-touch-ftm5.patch ../../husky-tools.patch ../../husky-phase0.patch
cd ../..
```

(adapte les chemins des patchs). Le dernier patch ajoute un `.gitattributes` qui règle aussi le problème pour les prochains clones. Puis :

```sh
export PATH=/c/adb:$PATH
devices/husky/pull-boot-info.sh
```

Le script lit seulement. Il copie les fichiers dans `/data/local/tmp`, les rapatrie, puis les efface. Il écrit dans `devices/husky/boot-info/` :

| Fichier | Contenu |
|---|---|
| `summary.txt` | bootloader, slot, format de l'image de boot, lignes du journal sur l'écran |
| `facts.txt` | **mémoire et stockage**, comparés à ce que le port suppose, avec un verdict |
| `fdt.dtb`, `iomem.txt`, `bldrlog.txt`, `boot.head`, `vendor_boot.head` | les données brutes |
| `storage.txt`, `gpt-sda-head.bin` | le stockage brut (la table de partitions) |

Ensuite, pour les firmwares (Wi-Fi, GPU, audio), qui serviront plus tard :

```sh
devices/husky/pull-firmware.sh
```

## Étape 5 : m'envoyer le résultat

Colle-moi le contenu de **`facts.txt`** et de **`summary.txt`**. Ils ne contiennent ni numéro de série ni identifiant du téléphone.

**N'envoie pas** `props.txt`, `fdt.dtb`, `gpt-sda-head.bin` ou `bldrlog.txt` tels quels : ils contiennent le numéro de série et les GUID du stockage. Le dossier `boot-info/` est déjà exclu de git.

Avec ces deux fichiers, je :
- remplace la carte mémoire de `zuma-husky.dts` (bancs, zones réservées, `CONFIG_NR_DRAM_BANKS`) ;
- vérifie que nos zones (chargeur, écran, splash) tombent bien sur de la RAM libre, et les déplace sinon ;
- remplis `husky_install.py` si le verdict « stockage » est bon ;
- active `HUSKY_MEMORY_CHECKED`.

Après ça, la prochaine étape sera le premier démarrage `hello` en RAM : `fastboot boot`, sans rien flasher.

---

### Vérifié de mon côté (sans ton téléphone)

- `tools/husky-facts.py` a été testé sur des données fabriquées (`tests/husky-facts-test.py`, 4 cas). Il trouve la carte du DTS identique à elle-même. Il détecte les bancs en plus, une zone déplacée, une zone nouvelle et un chevauchement avec nos zones. Il redonne exactement les valeurs de stockage relevées sur le Pixel 8 à partir d'une table construite avec elles. Il refuse une table où `userdata` n'est pas la dernière partition.
- `pull-boot-info.sh` : la syntaxe est vérifiée, mais il n'a **pas** été lancé, car aucun téléphone n'est branché.
