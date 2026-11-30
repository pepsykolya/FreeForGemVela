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

# the model (1.19 GB, not in the package): one copy per rig in /hive/miners/custom/vela-model, checked by sha256.
# An explicit  --model FILE  in "Extra config arguments" wins: nothing below is downloaded or passed then.
MODEL_ARGS=()
EXPLICIT_MODEL=0
[[ " $CFG " == *" --model "* || " $CFG " == *" --model="* ]] && EXPLICIT_MODEL=1
MODEL_DIR=/hive/miners/custom/vela-model
MODEL=$MODEL_DIR/sd-turbo-int.poisd
MODEL_SHA=ba38ab96b3398e22ea631d8a457350f91833e57463199d063663308513651f36
MODEL_URLS="https://huggingface.co/valereseach/vela-sd-turbo-int-v2/resolve/main/sd-turbo-int.poisd https://dl.ariabrain.com/vela-dl/sd-turbo-int.poisd"
# Fork-M (PoI v4, block 15,000): the VIR form of the same weights, next to the .poisd. v2 works with it too (the same engine call), so when it is
# there and its size and sha256 are right it is the model; if it cannot be had, the .poisd and v2 only (the miner then pauses at the first v4 job)
VIR=$MODEL_DIR/sd-turbo-int.vir
VIR_SHA=80c548386b613378cd6377319e28c38e8881487551ea6606611ed189381ddf17
VIR_BYTES=1187715968
VIR_URLS="${FFGV_VIR_URL:-https://vela.suprnova.cc/dl/sd-turbo-int.vir}"
mkdir -p "$MODEL_DIR"
if [[ $EXPLICIT_MODEL == 1 ]]; then
  echo "ffgv: --model given in the flight sheet: using it as it is"
else
if [[ ! -f $MODEL.ok ]] || [[ ! -f $MODEL ]]; then
  ok=0
  if [[ -f $MODEL ]] && [[ $(sha256sum "$MODEL" | cut -c1-64) == $MODEL_SHA ]]; then ok=1; fi
  for u in $MODEL_URLS; do
    [[ $ok == 1 ]] && break
    echo "ffgv: downloading the model (1.19 GB) from $u"
    rm -f "$MODEL.part"
    if wget -q --show-progress -O "$MODEL.part" "$u" && [[ $(sha256sum "$MODEL.part" | cut -c1-64) == $MODEL_SHA ]]; then
      mv -f "$MODEL.part" "$MODEL"; ok=1
    else
      echo "ffgv: download from $u failed or sha256 differs"
    fi
  done
  [[ $ok == 1 ]] || { echo "ffgv: no model - put sd-turbo-int.poisd (sha256 $MODEL_SHA) into $MODEL_DIR"; sleep 60; exit 1; }
  touch "$MODEL.ok"
fi
MODEL_ARGS=(--model "$MODEL")
# the VIR file: checked once (size + sha256, then a .ok marker with the size and mtime), downloaded with resume (wget -c); never fatal
vir_ok() { [[ -f $VIR && -f $VIR.ok && $(stat -c %s "$VIR") == $VIR_BYTES && $(stat -c %Y "$VIR") == $(cat "$VIR.ok" 2>/dev/null) ]]; }
if ! vir_ok; then
  rm -f "$VIR.ok"
  ok=0
  if [[ -f $VIR && $(stat -c %s "$VIR") == $VIR_BYTES && $(sha256sum "$VIR" | cut -c1-64) == $VIR_SHA ]]; then ok=1; fi
  for u in $VIR_URLS; do
    [[ $ok == 1 ]] && break
    echo "ffgv: downloading the Fork-M model sd-turbo-int.vir (1.19 GB, for PoI v4 at block 15,000) from $u"
    wget -q --show-progress -c -O "$VIR.part" "$u" || echo "ffgv: wget stopped (the part file is kept and continued next time)"
    if [[ -f $VIR.part && $(stat -c %s "$VIR.part") == $VIR_BYTES && $(sha256sum "$VIR.part" | cut -c1-64) == $VIR_SHA ]]; then
      mv -f "$VIR.part" "$VIR"; ok=1
    elif [[ -f $VIR.part && $(stat -c %s "$VIR.part") -ge $VIR_BYTES ]]; then
      echo "ffgv: the downloaded VIR file has the wrong size / sha256: deleted"; rm -f "$VIR.part"
    fi
  done
  if [[ $ok == 1 ]]; then stat -c %Y "$VIR" > "$VIR.ok"; else echo "ffgv: no VIR model - mining PoI v2 only (put sd-turbo-int.vir, sha256 $VIR_SHA, into $MODEL_DIR)"; fi
fi
vir_ok && MODEL_ARGS=(--model "$VIR")
fi

# tee -i: `miner stop` sends SIGINT to the whole pipeline; tee must outlive the miner so that its shutdown (the owner's
# offsets/clocks put back) is logged
./ffgv "${MODEL_ARGS[@]}" --api-port "$FFGV_API_PORT" $CFG 2>&1 | tee -i --append "${CUSTOM_LOG_BASENAME}.log"
