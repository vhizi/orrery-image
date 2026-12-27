# Orrery branding, first set (22 Dec 2026)

Designed by the project lead. The boards on the design canvas (Brand page: Logo system, Wallpapers,
System screens) show every file here in context. This folder is the source of truth for the files;
the boards are the source of truth for how they should look.

Everything uses **Calm companion** colours, because these screens appear before a theme is loaded.
Wallpapers are the exception: there is one for each of the 14 themes.

| Name | Hex |
|---|---|
| Background | `#0B0D1A` |
| Orbit 1 | `#A9BCFF` |
| Orbit 2 | `#C9B6FF` |
| Orbit 3 / accent | `#FFB38A` |
| Text | `#ECEFF7` |
| Dim text | `#9AA1B6` |

## What's here, and where it goes

These are suggestions for where each file lands. Check each against what Fedora 45, KDE Plasma and this
Anaconda version actually read, and record what you used in `docs/base-image.md`.

| Folder | What it is | Where it goes (check) |
|---|---|---|
| `logo/` | The mark, the wordmark (text already turned into outlines, so no font is needed), lockups, a one-colour version and a symbolic 16 px version that takes the panel's text colour. `png/` has the app icon at 16 to 512 px. | Icon theme (`hicolor`), KDE's start button and About page, the Welcome Center. |
| `wallpapers/` | All 14 themes, each at 3840×2160, 3840×2400 (16:10), 2560×1440 and 1920×1080, JPEG quality 94. File names use the theme names from the design canvas. | A KDE wallpaper package, e.g. `/usr/share/wallpapers/Orrery/` with `metadata.json` and `contents/images/<W>x<H>.jpg`, one package per theme. Calm companion is the default for new users. Existing users keep their own. |
| `sign-in/` | Calm companion, dimmed and softened so the clock and password box read clearly. | The sign-in screen's and lock screen's background. |
| `plymouth/orrery/` | The start-up screen: a Plymouth **script** theme, plus its images (drawn at 2x; the script halves them on screens under 1800 px tall). Includes the disk password prompt. | `/usr/share/plymouth/themes/orrery/`, set as the default theme. It must end up in the initramfs, so check how the base builds the initramfs and rebuild it after setting the theme. |
| `installer/` | Side panel background, side panel logo, top bar. | Anaconda's pixmaps. Match the file names and sizes this Anaconda version expects. Your installer work already removes Fedora's name. |
| `boot-menu/` | A background only. | **Park it.** Don't touch the boot menu's files (our rule). Use it only if bootupd has a supported way to set a background. |
| `terminal/motd.txt` | The terminal banner. `{version}` is filled in. | Main image: replaces Bazzite's banner. Bespoke: a small `orrery-motd` of our own, which `orrery-motd off` turns off for that user. |
| `preview/` | Pictures of the start-up screen and password prompt, built from the real images using the script's own layout. | Compare against your VM screenshots. |
| `source/` | The scripts that made all of this. | Keep in the repo, so any file can be remade. |

## Fedora's leftover logos

Fedora's own logo files come from the `fedora-logos` package. Fedora provides `generic-logos` for remixes like
ours. Check whether swapping one for the other is the clean way to remove Fedora's logo, and then put Orrery's
files where the generic ones go. Don't hand-edit files that a package owns.

## Not tested

- **The Plymouth script has never run.** There was no Plymouth here to run it. Its layout was checked by
  rebuilding the screen from its own images and numbers (`preview/`). Test it in the VM: the start-up screenshots
  should match `preview/splash-mock.png`. Also check that the planets move, that a long start doesn't stall it, and,
  if cheap, that the disk password prompt works on an encrypted test disk.
- Nothing here has been seen on the real gaming PC's monitors.

## Licences

The wordmark is Manrope ExtraLight (SIL Open Font License 1.1), turned into outlines. Everything else was drawn for
Orrery and belongs to the project.

## KDE themes (`kde/`)
Added 23 December 2026 by the project lead. One complete KDE look-and-feel package per Orrery theme, so choosing an
Orrery theme can switch KDE with it, and so a theme's splash beats any system-wide splash setting.

| Folder | What | Installs to |
|---|---|---|
| `kde/look-and-feel/org.orrery.<id>.desktop/` | Splash (QML, after sign-in), defaults, previews | `/usr/share/plasma/look-and-feel/` |
| `kde/color-schemes/Orrery<Name>.colors` | Colours for apps, window frames and selections | `/usr/share/color-schemes/` |
| `kde/wallpapers/Orrery<Name>/` | Wallpaper packages; the pictures are copied in at install | `/usr/share/wallpapers/` |

- Install at image build time with `sh branding/source/install-kde.sh <root>`. It copies the wallpaper pictures from
  `wallpapers/` into each wallpaper package.
- Remake with `python3 source/kde.py && python3 source/kde_previews.py` (previews need PySide6). `kde.py` reads
  `source/themes.json`, a copy of `design/themes.json` from the orrery repo, and prints a contrast check for every
  colour scheme. All 14 pass: text on windows and title bars at least 7:1, dim text, links and selected text at least 4.5:1.
- Each package sets: Orrery's colour scheme, Breeze widgets and window frames (coloured by the scheme), Breeze's Plasma
  style, the theme's own splash, its wallpaper, its body font and its cursors. Icons are `Orrery` or `Orrery-dark`
  (`kde/icons/`): Breeze's, with Orrery's mark on the start button in the panel's own text colour.
- Fonts named in the defaults must be in the image: Manrope, IBM Plex Mono, JetBrains Mono, Sora, Outfit, Space
  Grotesk, Space Mono, Inter Tight, Share Tech Mono. A missing font falls back without breaking anything.
- The splash follows the theme because it comes after sign-in. The start-up screen and sign-in stay Calm companion.
- New users get `org.orrery.calm.desktop` as the default look-and-feel.
- Checked: every splash loads and renders in Qt 6.12 (offscreen) at 1920x1080; not yet in a real Plasma session.

## Lock screens, marks and Konsole colours
Added 23 December 2026 by the project lead (build order item 1). Remake with `python3 source/lockscreen.py --fonts <dir>`
(the dir holds IBMPlexMono-Light.ttf and JetBrainsMono.ttf, which come from Fedora) and `python3 source/kde.py`.

| Where | What |
|---|---|
| `logo/themes/orrery-mark-<id>.svg` | The mark in each theme's colours: start button, Helm, About page, lock screen. The app icon stays Calm everywhere outside Orrery |
| `preview/lockscreen/<id>.png`, `calm-idle.png`, `all-themes.jpg` | **The lock screen design**, one per theme, 1920x1080. This is the source of truth for the QML |
| `kde/lockscreen-theme/<id>.json` | The values the lock screen reads for each theme: colours, fonts, weight, case, letter spacing, corner radius, glow, how much to dim the wallpaper |
| `kde/konsole/Orrery<Name>.colorscheme` | A Konsole colour scheme per theme. `install-kde.sh` installs them |

**The lock screen design** (all themes, only the values change):
- The theme's wallpaper, dimmed by the theme's `dim_wallpaper` towards its background colour. Before a key is pressed:
  the clock (display font and weight, 168 px at 1080p) and the date, centred at 36% height; "Press any key to unlock" near
  the bottom; the theme's mark, 44 px, top left. Nothing about games or Juno: the lock screen shows the sky's shape only.
- After a key: the wallpaper softens (blur about 6 px), the clock moves up to 27% and shrinks to 132 px; below it, the
  user's initial in a circle, their name, and the password box (420 x 56 px, the theme's corner radius, a pill when the
  theme's buttons are pills; accent outline; a glow for themes with glow) with the unlock button inside on the right.
  One message line under the box: "Caps Lock is on" or "That password didn't work. Try again." in the alert colour.
  Sleep, Switch user and the keyboard layout along the bottom in dim text. Text is upper case where the theme says so.
- **It's one lock screen for all 14 themes:** `kde/lockscreen/`, a KDE "shell" package called `org.orrery.lockscreen`.
  KDE 6.8 doesn't look for a lock screen in look-and-feel packages, so one placed in their `contents/lockscreen/` would
  never be used. `install-kde.sh` installs it with the marks, and puts every `kde/lockscreen-theme/<id>.json` into its
  code, because KDE doesn't let a lock screen open files.
- **How KDE finds it:** a setting for KWin only (`plasma-kwin_wayland.service.d/10-orrery-lockscreen.conf`) names the
  package. No file that belongs to KDE is changed, and if ours can't load, KDE shows a plain one of its own.
- It starts from Breeze's own for everything that talks to the screen locker (signing in, fingerprint and smart card
  prompts, on-screen keyboard, switching user). Breeze's media controls are left out: they'd show a game's name.
- It picks its theme from KDE's settings each time the screen locks.
- Tests: `tests/branding/lock.sh`, in a virtual machine, in Calm companion and Riso print.

## Cursors (`kde/cursors/`)
Added 23 December 2026 by the project lead (build order item 2). Remake with `python3 source/cursors.py` (needs
rsvg-convert). One Xcursor theme per Orrery theme, `Orrery<Name>`, installed to `/usr/share/icons/` by
`install-kde.sh`, and chosen by each look-and-feel package (`cursorTheme` in its defaults).
- **The shapes are the canvas's own** (the Foundations boards' seven-cursor set: pointer, link, text, busy, move, resize,
  not allowed), drawn by the same code. Two additions for real use: a thin halo in the theme's background colour so every
  cursor stays visible on any page, and "progress" (busy but still clickable) is the pointer with a small turning ring.
- **11 cursors** with all their usual names (left_ptr, pointer/hand2, text/xterm, wait, progress, move/fleur, four
  resize directions, not-allowed and the old hash names), at 24, 30, 36, 48, 60, 72 and 96 px. Busy and progress turn
  in 12 frames. Anything else (crosshair, help, zoom, drag-and-drop) comes from Breeze (`Inherits=breeze_cursors`).
- Preview: `preview/cursors/all-themes.png`, each cursor on its theme's background and on light grey.
- Test in a VM: the hotspot of every cursor lands where it points (the dot and reticle pointers click at their centre,
  the drop at its tip), the busy ring turns, sizes follow KDE's cursor size setting, and resize cursors appear on
  window edges and corners.

## Unlock motifs (`motifs/`)
Added 23 December 2026 by the project lead (build order item 3). All nine motif IDs in all 14 themes: 126 SVG tiles,
`motifs/<motif>/<theme>.svg`, made by `node source/motifs.js` (the design canvas's own template). Preview:
`preview/motifs/all-motifs.png`.
- Strike, Edge, Wake, Lattice, Sigil and Night owl are the canvas's designs. **Comet** (a long-awaited game's release
  day), **Orbit** (the game you keep returning to) and **Eclipse** (pulling an Eclipse card) are new, from the same
  template, so each theme draws them in its own line, glow, cursor and texture.
- These tiles are the design: the cursor trail, card art, Helm trim and boot flash each draw the motif in QML from the
  same shapes when that feature is built. Nothing ships them as pictures in the image yet.

## Sound sets (`kde/sounds/`)
Added 23 December 2026 by the project lead (build order item 4). Remake with `python3 source/sounds.py` (numpy, scipy,
ffmpeg with libvorbis). Nine sound sets, one per Juno shell family, all synthesised from scratch: no samples, nothing
borrowed. Each is a freedesktop sound theme, `orrery-<set>`, installed to `/usr/share/sounds/` by `install-kde.sh` and
chosen by each look-and-feel package (`[Sounds] Theme`).

**KDE 6.8 ignores that line.** It never takes a sound set from a theme. Calm companion's is Orrery's default, set in
`system_files/usr/share/orrery/xdg/kdeglobals`. The others need the theme switcher (task 09) to write it.

| Set | Themes | Character |
|---|---|---|
| Soft pads | Calm companion | Warm detuned pads in a large soft room |
| Bright arpeggios | Spectrum holo, Spectrum holo classic | Bright plucked arpeggios with a ping-pong echo |
| Relays and clicks | Tactical bridge, Colour-coded bridge | Relay clicks and short square beeps, dry |
| Glass chimes | Aurora glass | Bell-like glass with long shimmering decay |
| Sonar | Abyssal, Reef | Soft, dark underwater pings with a gentle echo |
| Pop synth | Technicolour day, Technicolour night | Punchy filtered synth plucks |
| Paper and print | Riso print | Pencil taps and a brush of paper |
| Single tones | Monolith, Spectrum monolith | One pure tone per event (two for warnings and errors) |
| Machine shop | Industrial | Tuned steel bars struck with a soft mallet, a breath of air |

- **Events** (the same gesture in every set, so a sound means the same thing in any theme): notification, warning,
  error, complete, device plugged in and out, sign-in, plus Orrery's own: `orrery-juno` (Juno speaks up),
  `orrery-launch` (a game launches), `orrery-unlock`, `orrery-card` (a card is revealed). Anything else falls back to
  KDE's Ocean sounds.
- **Loudness:** every sound is levelled to about -20 dBFS RMS with peaks at -3 dBFS, and short events are capped
  (notifications 1.4 s, sign-in 4 s), so no set is louder or longer than another.
- Preview: `preview/sounds/<set>.oga` plays every event in the order above.
- Not done yet: the Deep space start-up score, Juno's own three-note motif (comes at the naming moment), and the
  in-game rule that only Juno and Interrupts make sound while a game runs.

## The Deep space boot score (`kde/sounds/orrery-deep-space/`)
Added 24 December 2026 by the project lead. Remake with `python3 source/bootscore.py`. The boot's own score, the same
in every theme, made from scratch: a deep pad swell, dry woody clock ticks, glass notes for the nine areas in a
large, slightly dulled room, and an open chord leaning hopeful as the map opens.
- It ships as **cues**, because the start-up changes every time (how many checks, which areas have something waiting).
  `cues.json` says when each plays: swell when audio comes up, a tick per check, the orbit chime, the waiting loop
  (first run only, seamless), the flash chord after one silent beat, one tone per area in the light-up order (fuller
  where something is waiting), and the unfold.
- The nine area notes are C major pentatonic, so any order sounds resolved. Each area keeps its note for later: gliding
  into it plays its quiet tone very softly.
- Previews of a whole start-up: `preview/sounds/deep-space-quiet.oga` (nothing new) and
  `deep-space-friend-and-deal.oga` (Comms and Store waiting).
- Release 1 boots straight to Classic, where boot audio is off by default (Classic rule). The score is for the Orrery
  layout and for anyone who switches it on.
