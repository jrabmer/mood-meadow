# Store listing: Mood Meadow

Upload at https://apps.garmin.com/developer/upload

| Field | Value |
| --- | --- |
| File | `bin/Store.iq` from `VARIANT=store ./build.sh iq` |
| Title | Mood Meadow |
| Beta app | No |
| Price | Free |
| App icon | `store/icon_500.png` |
| Hero image | `store/hero_1440x720.png` |
| Screenshots | `store/screenshots/` |
| Privacy policy | https://github.com/jrabmer/mood-meadow/blob/main/PRIVACY.md (the repo must be public first) |

## Description

A calm, friendly watch face with a little creature that feels the way you do.

Its picture follows your Body Battery: it beams when you are full of energy, looks content in between, and droops when you need a break. During the sleep times set on your watch it sleeps on its hill under the stars (from 9 pm to 5 am if your watch reports none).

What you see:
• Time and date, 12 or 24 hours as set on your watch
• Body Battery as an arc along the edge
• Heart rate, steps and watch battery
• A pixel art sky that changes in the morning, during the day, in the evening and at night

On watches without a Body Battery value the arc shows the watch battery instead. On the Forerunner 165 the screen goes dark when you lower your arm.

No ads, no account, no tracking, and the source code is open. Your health data never leaves the watch.

Your own pictures (optional, for tinkerers): run a small picture server yourself, set "Pictures" to Custom and enter its address and your picture code. The server and its description are in the open source project: https://github.com/jrabmer/mood-meadow. Without a server the watch face connects to nothing.

## What's new (first version)

First release.

## Permissions, if asked

- Sensor history and complications: Body Battery and heart rate, shown on the watch only.
- Background: also notes when your sleep time begins and ends, to show the night picture. Stays on the watch.
- Background and communications: download four pictures, once, from the picture server someone entered. Not used without one.

## Note for the reviewers

Garmin asks that features aren't hidden from review. If there is a field for notes, give them the address of a server and the picture code of a set without photos. Don't write the address in this file.

## App ids

| App | Manifest | Id |
| --- | --- | --- |
| Public store app | `manifest-store.xml` | `646905107ea54d59b19da0f3b1bc5a64` |
| Private beta (PictureFace) | `manifest.xml` | `d5d582092dca4cb091d43810185a55b3` |

Both must be signed with the same developer key as before; without that key no update is possible.
