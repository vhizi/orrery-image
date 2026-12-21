# The workbench: `orrery-dev`

Development tools live in a Fedora container, never on the host. No `sudo` is needed on the host.
Set up and checked on 2026-12-21 with distrobox 1.8.2.5.

## Create it

    distrobox create --yes --name orrery-dev --image registry.fedoraproject.org/fedora-toolbox:45

Use the Fedora version the host is on (`VERSION_ID` in `/etc/os-release`).

## Install the tools

    distrobox enter orrery-dev -- sudo dnf install -y \
      git cmake ninja-build gcc-c++ gdb extra-cmake-modules \
      qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwayland-devel qt6-qtsvg-devel \
      qt6-qtshadertools-devel qt6-qtwebsockets-devel qt6-qttools-devel \
      kf6-kconfig-devel kf6-kcoreaddons-devel kf6-kwindowsystem-devel kf6-kglobalaccel-devel \
      kf6-ki18n-devel kf6-knotifications-devel kf6-kpackage-devel kf6-kirigami-devel \
      kf6-kcmutils-devel kf6-ksvg-devel \
      layer-shell-qt-devel kwin kwin-devel wayland-devel wayland-protocols-devel

This ends with `Transaction failed: Rpm transaction failed`. The logged script failure is `udisks2`,
which tries to refresh hardware devices and isn't allowed to in a container. The packages are installed.
Confirm with:

    distrobox enter orrery-dev -- sudo dnf check
    distrobox enter orrery-dev -- rpm -q kwin-devel qt6-qtdeclarative-devel cmake

## Check it builds a Qt 6 QML app

    cd ~/orrery/image/devbox-check
    distrobox enter orrery-dev -- cmake -S . -B build -G Ninja
    distrobox enter orrery-dev -- cmake --build build
    distrobox enter orrery-dev -- ./build/devbox-check

A "Hello from Orrery" window opens for three seconds. Exit code 0 means it drew a frame.

## Versions: the container can be ahead of the host

| | Container | Host (Bazzite 45.20261125) |
|---|---|---|
| Qt | 6.12.1 | 6.11.2 |
| KWin | 6.8.4 | 6.8.3 |
| KDE Frameworks | 6.33.0 | 6.32.0 |

Programs built in the container don't start on the host while its Qt is older (`version Qt_6.12 not
found`). Run them inside the container. Anything that ships, and any KWin plug-in above all, must be
built against the versions in the image it ships in.

## Test bench: a nested KWin

Opens a second KWin in a window, using the host's KWin. Run it on the host, inside the desktop session:

    ~/orrery/kwin/nested.sh                  # with a terminal inside
    ~/orrery/kwin/nested.sh some-command     # with that command inside
    WIDTH=1920 HEIGHT=1080 ~/orrery/kwin/nested.sh

Close the window to end it. To load a KWin script, run these in the terminal inside it:

    gdbus call --session --dest org.kde.KWin --object-path /Scripting \
      --method org.kde.kwin.Scripting.loadScript /full/path/to/script.js my-script
    gdbus call --session --dest org.kde.KWin --object-path /Scripting \
      --method org.kde.kwin.Scripting.start

To see a script's `print()` output, start the bench with
`QT_LOGGING_RULES='kwin_scripting.debug=true;js.debug=true'`.

It has its own D-Bus, settings and runtime folder. Don't start a nested KWin by hand without a private
`XDG_RUNTIME_DIR`: its Flatpak document portal then unmounts the real session's `/run/user/<uid>/doc`.
If that happens, `systemctl --user restart xdg-document-portal` brings it back.

Sound and screen capture don't work inside it, because PipeWire isn't connected.
