# War House art

Everything in `assets/` (except the fonts), the launcher icons, the splash art and `art/store/` is generated from the
scripts in this folder. All drawings are original vector work, all sound is synthesised.

    art/build_all.sh            # rebuild everything and verify, about a minute
    python3 art/verify_assets.py

| Script | Makes |
|--------|-------|
| `whlib.py` | palette, suit glyphs, brand mark, house lettering, TrueType outline reader, renderer |
| `build_cards.py [faces] [backs]` | 52 faces, the four-colour set, four backs |
| `build_avatars.py [ids]` | 18 characters |
| `build_table.py [chips] [textures] [emblem]` | chips, felt, leather, emblem, dealer button |
| `build_brand.py [brand] [icons]` | logo, wordmarks, Android, iOS, web, Linux and Windows icons, splash |
| `build_ui.py [modes] [spots] [store]` | illustrations, store feature graphic |
| `build_truce.py [table] [enemies] [poster]` | cards, gloves, lamp, candle, enemies and poster of The Truce |
| `build_audio.py [names]` | one-shots and the lounge loop; prints duration, level, centroid and loop figures |

`src/` holds the generated SVG of each vector drawing. Edit the scripts, not the SVGs: they are overwritten.

Needs python3 with Pillow and numpy, google-chrome (headless SVG renderer), ffmpeg. Set `WH_TMP` to choose the scratch folder.

Using the files:

* `table/felt.webp` is grey around 50 %, for `BlendMode.overlay` or `softLight` on any cloth colour. It and `rail.webp` tile.
* `table/emblem.webp` is solid ivory. Draw it at 8 to 14 % opacity.
* `chips/tilt_*.webp`: offset each copy up by 14 px at native size (12.5 % of the height).
* `audio/lounge.mp3` is mastered quiet (peak about -9 dBFS). The loop point sits in a rest, so a player that is not
  gapless still loops without an audible hole.
