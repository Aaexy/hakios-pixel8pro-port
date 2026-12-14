# Démarrer iOS sans ordinateur

**L'application « Démarrer iOS »** (`app/`, construite par `app/build.sh` avec le SDK Android, sans Gradle) fait le travail.
- Elle lance `hakios-ios.sh` en root (Magisk) : « Vérifier » ne fait que lire.
- Le bouton « Redémarrer sous iOS » ne s'active que si toutes les vérifications passent, et il redemande confirmation.
- Le module Magisk (`module.prop`, `action.sh`) reste une autre façon de lancer le même script.

**État au 13 décembre** :
- Le slot a contient le bootloader, `vendor_boot`, `dtbo`, `vendor_kernel_boot`, `pvmfw`, `init_boot` et `vbmeta*` d'usine, identiques à ceux d'Android (slot b), et HakiOS (image 28) dans `boot_a`.
- La vérification passe. Le démarrage lui-même n'a pas encore été essayé.

**Après une mise à jour d'Android** : Android s'installe dans l'autre slot (là où est HakiOS), puis bascule dessus. HakiOS devra alors être réécrit dans le nouveau slot libre, avec le bootloader correspondant.


**Le principe.** Android occupe l'un des deux slots du téléphone (a ou b). HakiOS s'installe dans l'autre.

- **Pour aller d'Android à iOS** : un module Magisk, `Démarrer iOS`, avec son bouton « Action ».
  - Il rend actif le slot de HakiOS pour **un seul démarrage** : un essai, slot non marqué « réussi ».
  - Il redémarre ensuite le téléphone.
- **Pour revenir d'iOS à Android** : HakiOS ne marque jamais son slot comme réussi. Au démarrage suivant, le bootloader voit qu'il ne reste aucun essai et revient de lui-même au slot d'Android.
  - Donc n'importe quel redémarrage d'iOS ramène à Android, y compris un appui long sur le bouton marche.
  - Rien dans HakiOS n'écrit l'état des slots.

## Pourquoi cette méthode plutôt qu'un menu au démarrage

**Un menu dans U-Boot** devrait lui-même rendre la main à Android. Pour ça, HakiOS devrait écrire `devinfo` et l'unité de démarrage UFS, depuis un code qui n'est pas celui de Google. C'est plus risqué.

**Avec le module**, c'est Android, en root, qui fait le changement, exactement comme le fait le HAL de démarrage de Google. Une seule différence : il donne 1 essai au lieu de 3.

## Ce qu'il faut savoir

Sur les Pixel à puce Tensor, changer de slot change aussi **tout le bootloader**. Chaque slot a sa propre chaîne (`bl1`, `pbl`, `bl2`, `abl`, `tzsw`…), sur un disque à part :
- slot a : LUN 1 ;
- slot b : LUN 2.

Le 12 décembre au matin, `devinfo` donnait :
- **Android sur le slot b** ;
- **le slot a** avec l'ancienne version, sans doute avec un bootloader plus ancien.

Démarrer sur un bootloader plus ancien peut échouer, et l'anti-retour pourrait même bloquer le téléphone. C'est pourquoi le script **refuse de basculer si les bootloaders des deux slots ne sont pas identiques octet pour octet**.

## Les étapes (chacune demande ton accord, à l'ordinateur)

1. **Lecture seule.** Copier le module sur le téléphone, puis lancer en root `sh hakios-ios.sh status`. Le script affiche :
   - le slot d'Android ;
   - l'état de `devinfo` ;
   - les empreintes des bootloaders des deux slots ;
   - ce qui empêcherait le démarrage.
2. **Le même bootloader dans l'autre slot**, avec le fichier d'usine de la version déjà installée :

   ```
   fastboot flash --slot=other bootloader bootloader-husky-ripcurrent-17.0-16433839.img
   ```

   Ça écrit le bootloader du slot inutilisé ; celui d'Android ne change pas.

   **Attention, constaté le 13 décembre** : le fichier bootloader de Google contient aussi les tables de partitions des disques (`partition:0` à `partition:3`), et `fastboot flash bootloader` les réécrit. La table du disque principal revient à celle d'usine : `darwin` en disparaît, et `userdata` reprend tout le disque. Les données ne sont pas effacées, mais il faut remettre aussitôt la table avec `darwin` (`gpt-head.new` et `gpt-tail.new`, avec `dd` depuis Android en root), avant que le téléphone ne serve. **Ne plus jamais lancer `fastboot flash bootloader` sans remettre la table juste après.**
3. **HakiOS dans le `boot` de l'autre slot** (par exemple `boot_a` si Android est sur b) :

   ```
   fastboot flash boot_a hakios-husky-flash.img
   ```

4. **Un premier essai avec l'ordinateur branché** : `fastboot set_active a`, puis `fastboot reboot`.
   - Ça vérifie qu'HakiOS démarre depuis le slot.
   - En cas de problème, `fastboot set_active b` ramène Android.
5. **L'essai du retour.**
   - Revenir à Android, puis lancer le bouton « Action » du module : le téléphone démarre sous iOS.
   - Redémarrer iOS : le téléphone doit revenir à Android tout seul.
   - Si le bootloader ne se comporte pas comme prévu (essais non décomptés, pas de retour), il suffit de garder le téléphone en mode fastboot (marche + volume bas), puis de lancer `fastboot set_active b` depuis l'ordinateur.

## Installation du module

Zipper les trois fichiers `module.prop`, `action.sh` et `hakios-ios.sh`, puis installer le zip depuis Magisk (Modules, puis « Installer depuis le stockage »). Le bouton « Action » apparaît sous le module.
