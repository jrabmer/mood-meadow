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

## Pictures

The pictures built into the watch face (the "Standard" setting) are the default pictures in
`assets/source/`. Your own photos are best served from the picture server (the "Custom" setting,
see `server/README.md`), so one build works for everyone.

To build your own pictures into the face instead, put them in `assets/private/` (PNG/JPG) and run
`PICTURES=private ./build.sh`. That folder is ignored by git, and so are the generated picture
files, so personal photos never end up in the repository. `build.sh` runs the image script
automatically. You need Python 3 with Pillow (`pip install pillow`). To run it by hand:

```sh
python3 tools/prepare_images.py            # options: --private --size 220 --colors 128 --shape circle|rounded|square
```

This regenerates the resources, the settings list and `source/PictureList.mc`. File order sets the
order in the settings; a leading `1_` etc. is dropped from the displayed name. For the time-of-day
mode, include `morning`, `day`, `evening` or `night` in a file name; for the Body Battery mode,
`energetic`, `okay`, `tired` and `night`. Only use images you own.

`tools/make_placeholders.py` recreates the bundled placeholder pictures.

## Custom pictures from your own server

Set **Pictures** to **Custom (from server)** in the watch face settings and
enter your **Picture server URL** and **Picture set name**. The watch then
downloads four pictures (energetic, okay, tired, night) once and keeps them.
See [server/README.md](server/README.md) for the FastAPI server and Dockerfile.
