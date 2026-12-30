#!/bin/sh
# Regenerates every asset, then checks the result. Order matters: menus and store art reuse cards, chips and avatars.
set -e
cd "$(dirname "$0")"
python3 build_cards.py
python3 build_avatars.py
python3 build_table.py
python3 build_brand.py
python3 build_ui.py
python3 build_truce.py
python3 build_audio.py
python3 verify_assets.py
