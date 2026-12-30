FreeForGemVela (ffgv) for Windows - GPU miner for VELA (Proof-of-Inference)
===========================================================================

1. Unpack the whole folder to a path without spaces, e.g. C:\FreeForGemVela
2. Right-click start.bat -> Edit: put YOUR vela1... address into WALLET, choose POOL (several = failover), WORKER.
3. Double-click start.bat. The first start downloads the model sd-turbo-int.vir (1.19 GB, size and sha256 checked; a break is continued; 0.5.2: the old sd-turbo-int.poisd is not needed).
   The console window is the log (no log files). Ctrl+C stops the miner; your GPU settings are put back.

Needs: NVIDIA RTX 30 series or newer, 6+ GB VRAM (8 GB recommended), a recent NVIDIA driver.
AMD (new in 0.4.4): a Radeon RX 6800 / 6800 XT / 6900 XT / 6950 XT (Navi 21; no other Radeon in 0.4.4), 8+ GB VRAM, the Adrenalin driver (OpenCL; nothing else to install). The AMD package
has velagpu_amd.dll, amduv.exe and adlx_mon.exe next to ffgv.exe; MODE / AUTO_UV / AUTO_LOCK work on a Radeon too (see README, 'AMD Radeon').
Clock / voltage settings of a Radeon need "Run as administrator"; your settings are put back on every exit.
Dev fee: 1% of the mining time (one 60 s slot every 100 minutes).

Ready modes: MODE=speed | balance | eco (clock presets per GPU family + the undervolt auto-tuner for them; your
LOCK_* / MOFFSET / PL values win over the preset). balance: about the speed for less power; eco: the least power.
Undervolt (MODE, AUTO_UV=1 / UV_OFFSET) and clocks (LOCK_CCLOCK, LOCK_MCLOCK, MOFFSET, PL) need "Run as administrator".
A GPU that hangs (no result for 40 s, e.g. memory pushed too far) is caught: the miner lowers what it tried and restarts.
On VELA a GPU that is pushed too far does not crash first - it computes a slightly different result, and the pool
rejects the share. So the miner checks every setting with consensus test inferences (known results, byte for byte),
keeps checking while mining, and steps the offset back 30 MHz when a check fails. Saved results (per GPU and per core
clock lock) are in uv.json next to ffgv.exe; --uv-reset in EXTRA forgets the one of the current clocks.

Stats: set API=4078 in start.bat and open http://127.0.0.1:4078/summary (also /gpus, /metrics for Prometheus).
Start with Windows: double-click install-autostart.bat (asks for Administrator once; remove-autostart.bat undoes it).
New version: the miner checks GitHub about every 12 h and says so in the log (nothing is installed; --no-update-check).
AUTO_LOCK=1: the miner picks the core clock lock per GPU itself (each lock checked by consensus inferences).
TEMP_LIMIT=80: laptops - keeps the GPU at or below 80 C by giving it less work.
