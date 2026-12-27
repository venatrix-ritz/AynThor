#!/system/bin/sh
# Lets DroidDeck use Armada's Windows Steam games without a second copy. Usage: droiddeck-links.sh /storage/<drive>
# Every file is its own link, so updates, mods and uninstalls in DroidDeck change only the links, never Armada's files.
R=$1/home/armada; S=$R/.local/share/Steam/steamapps; L=$R/DroidDeck/steamapps
[ -d "$S/common" ] || { echo "no Armada Steam folder on $1"; exit 1; }
mkdir -p $L/common; n=0
for m in $S/appmanifest_*.acf; do
  a=${m##*/}; g=$(sed -n 's/^[[:space:]]*"installdir"[[:space:]]*"\(.*\)"/\1/p' $m)
  case "$g" in ""|Proton*|SteamLinuxRuntime*|"Steamworks Shared"|FEX-Emu) continue;; esac
  cmp -s $m $L/../made/$a && continue # this version is linked already
  [ -n "$(find "$S/common/$g" -maxdepth 5 -iname '*.exe' 2>/dev/null | head -n 1)" ] || continue
  [ -n "$(find "$S/common/$g" -maxdepth 3 \( -name '*.x86_64' -o -name '*.x86' -o -name 'UnityPlayer.so' \) | head -n 1)" ] && continue # Linux build
  [ -d "$L/common/$g" ] && find "$L/common/$g" -type l -exec rm {} +
  mkdir -p "$L/common/$g" $L/../made; cp -Rsn "$S/common/$g/." "$L/common/$g/" 2>/dev/null
  cp $m $L/$a; cp $m $L/../made/$a; n=$((n+1)); echo "$g"
done
echo "$n games linked"
