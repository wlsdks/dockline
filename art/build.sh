#!/bin/bash
# Rebuilds every model from the Python sources, a few at a time.
cd "$(dirname "$0")/.." || exit 1
BLENDER="${BLENDER:-blender}"
mkdir -p assets/models assets/icons assets/textures
job() { "$BLENDER" -b --factory-startup --python-exit-code 1 -P "art/$1.py" -- "$2" 2>&1 | grep -E "BUILT|Error|error|line [0-9]+" || echo "FAILED $2"; }
export -f job; export BLENDER
WHAT="${*:-weapons:rifle weapons:smg weapons:shotgun weapons:shotgun_mag weapons:shotgun_bolt weapons:shotgun_fp weapons:sniper weapons:pistol weapons:knife weapons:grenade weapons:grenade_pin weapons:charge weapons:rifle_mag weapons:smg_mag weapons:sniper_mag weapons:pistol_mag weapons:sniper_bolt weapons:rifle_bolt weapons:smg_bolt weapons:rifle_fp weapons:smg_fp weapons:sniper_fp soldier:soldier soldier:zombie soldier:boss soldier:hand_r soldier:hand_l soldier:sleeve soldier:upper_arm world:container world:container_s world:crate world:barrel world:pallets world:crane world:ship world:mast world:vent world:lamp world:boxcar world:flatcar world:logs world:station_roof world:signal_cabin world:track world:bench world:semaphore world:pine world:barricade world:turret world:turret_head textures:all effects:all}"
printf '%s\n' $WHAT | xargs -P 5 -n 1 bash -c 'job "${0%%:*}" "${0##*:}"'
