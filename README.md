# PictureFace

Custom picture watch face for the Garmin Forerunner 165. See [PLAN.md](PLAN.md) for the full plan and current status.

## Setup

1. Install the Connect IQ SDK Manager, then use it to install the latest SDK and the **Forerunner 165** device.
2. Install the **Monkey C** extension in VS Code.
3. Create a developer key outside the repo (once): `tools/gen_key.sh` → `~/.garmin-keys/developer_key.der`.
   Back this key up. Store updates must be signed with the same key.
4. Put the SDK `bin/` folder on your `PATH` (or set `MONKEYC=/path/to/monkeyc`).

## Build and run

```sh
./build.sh                          # -> bin/PictureFace.prg
connectiq &                         # start the simulator
monkeydo bin/PictureFace.prg fr165  # load into the simulator
```

Use `CIQ_KEY=/path/to/key.der ./build.sh` if your key is elsewhere.
