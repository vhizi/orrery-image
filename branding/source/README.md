# Remaking the brand files

Run from anywhere; each script works relative to the `branding/` folder it sits in.

    pip install numpy opencv-python-headless cairocffi cairosvg fonttools pillow
    python3 branding/source/logo.py        # logo/  (needs source/fonts/Manrope.ttf, included)
    python3 branding/source/wallpaper2.py  # wallpapers/ for all 14 themes; big PNG masters go to branding/.build/
    python3 branding/source/system.py      # plymouth/, installer/, sign-in/, boot-menu/, terminal/ (run after wallpaper2)
    python3 branding/source/mock.py        # preview/ pictures of the start-up screen

Add `branding/.build/` to `.gitignore`. One theme only: `python3 branding/source/wallpaper2.py reef`.
Theme settings for the wallpapers live at the top of `wallpaper2.py` and match `design/themes.json`.
Manrope is under the SIL Open Font License (`source/fonts/OFL-Manrope.txt`).
