# Premier démarrage du Pixel 8 Pro : `hello` en RAM

**Ce que teste ce démarrage :** tout ce qui est propre au 8 Pro avant le noyau, c'est-à-dire :
- U-Boot avec le nouveau DTS (12 Go, 6 bancs) ;
- l'adresse du framebuffer ;
- le chargeur ;
- puis un noyau XNU qui affiche « Hello from user space on Darwin! ».

**Rien n'est flashé.** `fastboot boot` lance l'image depuis la RAM. Un redémarrage ramène le téléphone sous Android, avec le root et toutes tes données.

Pour ce premier essai, on suit la méthode du Pixel 8 et on prend le **noyau précompilé** du dépôt de base (sans les pilotes zuma, inutiles ici). Ça évite d'installer theos et le SDK iOS, qui ne serviront qu'après. Ce qui est construit depuis les sources : U-Boot, le chargeur et l'image de boot.

---

## 1. Les outils (WSL Ubuntu, une seule fois)

Il te manque `lld`, `lz4`, `7zip` et un compilateur AArch64 (vérifié dans ton Ubuntu 24.04 ; `clang`, `make`, `bison`, `flex`, `dtc` et `python3` sont déjà là) :

```sh
sudo apt update
sudo apt install lld lz4 7zip gcc-aarch64-linux-gnu bc libssl-dev python3-pyelftools
```

## 2. Le noyau de base et le U-Boot de HakiOS

```sh
cd ~
git clone -b akita-port https://github.com/Martinvlba/hakios-xnu-kernel.git hackios-kernel
cd ~/hackios-kernel
tools/hakios-device.py sync hakios-uefi
git -C uefi fetch origin pull/2/head:pr2 && git -C uefi checkout pr2
```

Le dernier point est la commande `hakios` de la pull request 2 d'oosexgang/hakios-uefi. Sans elle, U-Boot ne trouve pas le chargeur.

## 3. Le dépôt du Pixel 8 Pro

Commence par copier le dossier `pixel8pro-port` dans ton WSL. Tu peux le glisser dans `\\wsl$\Ubuntu\home\<utilisateur>\` depuis l'Explorateur. Puis :

```sh
cd ~/hackios-kernel
git clone https://github.com/3kierz/hackios-devices-shiba.git devices/husky
cd devices/husky
git checkout -b husky 7770bd0
P=~/pixel8pro-port
git am $P/husky.patch $P/husky-display-hk3.patch $P/husky-touch-ftm5.patch $P/husky-tools.patch \
       $P/husky-phase0.patch $P/husky-memory-storage.patch $P/husky-firmware.patch
mkdir -p prebuilt boot-info
cp $P/releve/fdt.dtb boot-info/fdt.dtb
cd ~/hackios-kernel
```

`releve/fdt.dtb` est l'arbre que ton téléphone a reçu de son bootloader. **Il contient ton numéro de série et ton IMEI : garde-le pour toi.** Git l'ignore déjà.

Le dépôt du Pixel 8 n'a pas de licence. Pour publier ton travail, **forke-le sur GitHub** et pousse ta branche `husky` sur ton fork, plutôt que de le recopier ailleurs.

Les firmwares (`pixel8pro-port/firmware/fw-*`) ne servent pas à ce démarrage. Ils seront utiles quand on construira l'espace utilisateur.

## 4. Le noyau et `hello` précompilés

```sh
cd ~/hackios-kernel
sha256sum -c prebuilt/SHA256SUMS --ignore-missing
cp prebuilt/hakios-kernel hakios-kernel
```

Tu dois voir `prebuilt/hakios-kernel: OK` et `prebuilt/userland/hello: OK`. L'avertissement « 2 lines are improperly formatted » est normal : il vient de l'en-tête du fichier. La somme de contrôle vérifie seulement que le fichier est arrivé intact. Ces binaires viennent du dépôt de base : tu les lances sur ton téléphone en connaissance de cause. Rien n'est écrit sur le stockage, mais c'est un code tiers.

`mk-first-boot.sh` prend tout seul `prebuilt/userland/hello`.

## 5. L'image de démarrage

```sh
cd ~/hackios-kernel
FIRST_ARGS="cpus=1" devices/husky/mk-first-boot.sh
cp build/husky/hakios-husky.img /mnt/c/Users/<utilisateur>/Downloads/
```

Le script :
1. télécharge U-Boot (v2026.07, la version officielle) ;
2. y applique les fichiers zuma du dépôt ;
3. le compile avec le DTS du 8 Pro ;
4. compile le chargeur ;
5. assemble l'image.

S'il s'arrête, colle-moi les dernières lignes.

## 6. Le démarrage (PowerShell sous Windows : WSL ne voit pas l'USB)

```powershell
adb reboot bootloader
```

```powershell
fastboot boot $HOME\Downloads\hakios-husky.img
```

Regarde l'écran du téléphone et note ou photographie ce qui s'affiche :

| Ce que tu vois | Si ça n'arrive pas |
|---|---|
| La bannière de U-Boot, en texte sur l'écran | **Écran noir dès le début :** l'adresse du framebuffer (0xfac00000) est fausse. C'est la seule valeur qu'on n'a pas pu lire sur ton téléphone. |
| `watchdog ... stopped`, puis `kept as a net` | Redémarrage tout seul au bout d'environ 2 minutes : les watchdogs. |
| `display: DECON0 trigger unmasked` | `TRIG_CON is not 0x3070` : ton bootloader laisse l'affichage dans un autre état que celui du Pixel 8. |
| `hakios: payload of ...`, puis `loader of ...` | `the boot image has no ramdisk` : le conteneur de l'image. |
| `== XNULOADER v3 ==`, `CurrentEL=2`, `platform akita` | `platform qemu-virt` : le DTS n'est pas arrivé jusqu'au chargeur. |
| `jumping to ...`, puis les lignes du noyau | Blocage juste après `jumping` : le passage au noyau. |
| **`Hello from user space on Darwin!`**, puis un redémarrage sous Android | Voir ci-dessous. |

`platform akita` est le nom que le chargeur donne à tous les téléphones zuma. C'est la ligne attendue sur ton 8 Pro aussi.

**Si le téléphone reste figé :** maintiens le bouton d'alimentation 10 à 15 secondes. Il redémarre sous Android.

## 7. Après l'essai

Une fois de retour sous Android, avec le root, récupère le journal de l'essai depuis Git Bash (là où `adb` voit le téléphone) :

```sh
devices/husky/pull-log.sh
```

Colle-moi ce qu'il affiche, ou le fichier `boot-info/run-….txt` qu'il crée, avec ce que tu as vu à l'écran.

---

### Calibration du vibreur (pour plus tard)

Ce sont les valeurs lues sur ton téléphone. Elles seront à ajouter à la ligne de commande quand on testera le vibreur :

```
haptic_f0=0x23c09a haptic_redc=0x6371b
```

### Vérifié de mon côté avant ce démarrage

- **Format de l'image :** ton bootloader attend un en-tête v4, un noyau LZ4 et une partition `boot` de 64 Mo (0x4000000). C'est exactement ce que `u-boot/boot-image` déclare.
- **Écran :** le bootloader annonce `google-hk3` en 1344 × 2992 (`goog,display-resolution`), ce qui correspond au DTS et au pilote.
- **Adresses du SoC :** les 15 blocs matériels relevés dans ton arbre sont identiques à ceux du Pixel 8 (`soc/zuma.addrs`).
- **Mémoire :** le DTS correspond à ton téléphone et se compile (§4 ter du rapport).
- **Scripts relus :**
  - Ils n'utilisent pas `sudo`, ne flashent rien et n'écrivent rien sur le téléphone.
  - Ce qu'ils téléchargent : U-Boot officiel et, plus tard pour `make kernel`, les sources XNU d'Apple (apple-oss-distributions), plusieurs outils sur GitHub et un SDK macOS hébergé par un tiers (joseluisq/macosx-sdks).
