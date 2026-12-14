#!/system/bin/sh
# Magisk's "Action" button: the checks, then one start of HakiOS (hakios-ios.sh, beside this file)
MODDIR=${0%/*}
sh "$MODDIR/hakios-ios.sh" status || { echo; echo "Rien n'a été écrit."; exit 1; }
echo
echo "Redémarrage vers iOS dans 5 secondes..."
sleep 5
exec sh "$MODDIR/hakios-ios.sh" boot
