#!/usr/bin/env bash
# FreeForGem-VELA — see LICENSE
cd "$(dirname "$0")"
. ./h-manifest.conf
[[ -f $CUSTOM_CONFIG_FILENAME ]] || { echo "No config file $CUSTOM_CONFIG_FILENAME"; exit 1; }
mkdir -p "$(dirname "$CUSTOM_LOG_BASENAME")"
# undervolt profiles, GPU fault records and the crash-recovery files live in /hive-config (survive miner updates and reboots)
[[ -d /hive-config ]] && export FFGV_STATE_DIR=${FFGV_STATE_DIR:-/hive-config/ffgv}
# GPU numbering in PCI bus order, the same as nvidia-smi and the HiveOS dashboard
export CUDA_DEVICE_ORDER=PCI_BUS_ID
[[ -z ${NO_COLOR:-} ]] && export FFG_COLOR=${FFG_COLOR:-1}

CFG="$(< "$CUSTOM_CONFIG_FILENAME")"

# Optional: install the CMP-unlock NVIDIA driver before mining when the flight sheet asks for it.
# NVIDIA CMP mining cards (50HX and the like) compute at about 1/32 under the stock driver; the unlock
# driver lifts that. To turn it on, add  --cmp-unlock-driver  to the flight-sheet field
# "Extra config arguments" (CUSTOM_USER_CONFIG); the same word without the dashes works too. It is NOT passed
# to the miner (it would stop with "unknown option"). `ffgv --cmp-driver`
# is idempotent and opt-in: on a rig that is not yet unlocked it verifies the pinned driver by SHA-256,
# installs it with the stock HiveOS nvidia-driver-update and reboots (mining starts on the next boot);
# on a rig already on the unlock driver, or without a CMP card / without root, it changes nothing and we
# keep mining on the current driver.
if [[ " $CFG " == *" --cmp-unlock-driver "* || " $CFG " == *" cmp-unlock-driver "* ]]; then
  CFG=" ${CFG} "
  CFG="${CFG// --cmp-unlock-driver / }"; CFG="${CFG// cmp-unlock-driver / }"   # drop the token from the miner arguments
  CFG="${CFG// --cmp-unlock-driver / }"; CFG="${CFG// cmp-unlock-driver / }"   # (twice: a repeated token shares its space)
  echo "ffgv: --cmp-unlock-driver requested — checking/installing the CMP-unlock driver"
  ./ffgv --cmp-driver || echo "ffgv: --cmp-driver returned $? — keeping the current driver, mining continues"
fi

# the model (1.19 GB, not in the package): one copy per rig in /hive/miners/custom/vela-model. 0.5.2: since Fork-M (block 15,000) only
# sd-turbo-int.vir is mined (it serves v2 and v4); the old sd-turbo-int.poisd is not needed and not downloaded (one left there from 0.5.1 can be
# deleted). ffgv downloads the .vir itself when it is missing: three sources, a slow one is left for the next, a break is continued, size and
# sha256 checked. An explicit  --model FILE  in "Extra config arguments" wins.
MODEL_ARGS=()
MODEL_DIR=/hive/miners/custom/vela-model
mkdir -p "$MODEL_DIR"
if [[ " $CFG " == *" --model "* || " $CFG " == *" --model="* ]]; then
  echo "ffgv: --model given in the flight sheet: using it as it is"
else
  MODEL_ARGS=(--model "$MODEL_DIR/sd-turbo-int.vir")
fi
[[ -n ${FFGV_VIR_URL:-} ]] && export FFGV_VIR_URLS="$FFGV_VIR_URL"

# tee -i: `miner stop` sends SIGINT to the whole pipeline; tee must outlive the miner so that its shutdown (the owner's
# offsets/clocks put back) is logged
./ffgv "${MODEL_ARGS[@]}" --api-port "$FFGV_API_PORT" $CFG 2>&1 | tee -i --append "${CUSTOM_LOG_BASENAME}.log"
