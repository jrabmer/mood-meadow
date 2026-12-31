# PictureFace

Custom picture watch face for the Garmin Forerunner 165, 165 Music and 745. See [PLAN.md](PLAN.md) for the full plan and current status.

## Setup

1. Install the Connect IQ SDK Manager, then use it to install the latest SDK and the **Forerunner 165** and **Forerunner 745** devices.
2. Install the **Monkey C** extension in VS Code.
3. Create a developer key outside the repo (once): `tools/gen_key.sh` → `~/.garmin-keys/developer_key.der`.
   Back this key up. Store updates must be signed with the same key.
4. Put the SDK `bin/` folder on your `PATH` (or set `MONKEYC=/path/to/monkeyc`).

## Build and run

```sh
./build.sh                          # -> bin/PictureFace.prg
connectiq &                         # start the simulator
monkeydo bin/PictureFace.prg fr165  # load into the simulator

DEVICE=fr745 ./build.sh             # -> bin/PictureFace-fr745.prg
./build.sh iq                       # -> bin/PictureFace.iq, all watches, for the store
```

There are two apps with the same code, see `variants/`: the private beta "PictureFace" (default) and
the public store app "Mood Meadow", which has its own app id, name and settings:

```sh
VARIANT=store ./build.sh iq         # -> bin/Store.iq, never contains private pictures
```

`store/listing.md` has the store texts, images and both app ids.

Use `CIQ_KEY=/path/to/key.der ./build.sh` if your key is elsewhere.

## Watches

`source/` and `resources/` are shared, with sizes given for the 390 px screen of the Forerunner 165
and scaled to other screens. What depends on the watch is separate (see `monkey.jungle`):

* `source-amoled/Device.mc`: Forerunner 165, colors and Connect IQ 5 functions
* `source-mip/Device.mc`: Forerunner 745, colors from its 64-color palette and Connect IQ 3.3 functions
* `resources-fr745/`: 240 px skies (`tools/make_sky.py`) and pictures (`tools/prepare_images.py`)
  in those 64 colors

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

The face uses four pictures, found by file name: `energetic`, `okay` and `tired` are shown during
the day for Body Battery 70+, 35–69 and below 35, and `night` during the sleep time set on
the watch (21:00 to 5:00 if it reports none). The script
regenerates the resources and `source/PictureList.mc`. Only use images you own.

`tools/make_placeholders.py` recreates the bundled placeholder pictures.

## Custom pictures from your own server

Anyone can run a picture server for the watch face. No server is built into the app.

1. Run the one in [server/](server/README.md) (FastAPI, with a Dockerfile), or write your own:
   [server/openapi.json](server/openapi.json) describes the one request it must answer. A plain web
   host with ready-made JSON files is enough.
2. In the watch face settings (Connect IQ app on the phone) set **Pictures** to **Custom**, and enter
   the **Picture server address** and the **Picture code**, which is the name of the picture set.

The watch then downloads four pictures (energetic, okay, tired, night) once and keeps them. It must
reach the server over HTTPS. In the private beta the settings are called "Picture server URL" and
"Picture set name".

What the watch face does with data is in [PRIVACY.md](PRIVACY.md).

## License

[MIT](LICENSE), code and drawn pictures alike. Not affiliated with Garmin.
