# Adds preview pictures to the KDE themes that kde.py wrote: what KDE's Settings shows when choosing a theme.
# Needs PySide6 (pip install PySide6). Run after kde.py:  python3 kde.py && python3 kde_previews.py
import os, sys, glob, json
os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
from PySide6.QtGui import QGuiApplication, QImage
from PySide6.QtQuick import QQuickView
from PySide6.QtCore import QUrl, QTimer, Qt

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KDE = os.path.join(BASE, 'kde')
THEMES = {t['id']: t for t in json.load(open(os.path.join(BASE, 'source', 'themes.json')))['themes']}
app = QGuiApplication(sys.argv)

def shoot(pkg, out):
    v = QQuickView(); v.setResizeMode(QQuickView.SizeRootObjectToView); v.resize(1920, 1080)
    v.setSource(QUrl.fromLocalFile(os.path.join(pkg, 'contents', 'splash', 'Splash.qml')))
    if v.status() != QQuickView.Ready:
        raise SystemExit(f'{pkg}: ' + '; '.join(e.toString() for e in v.errors()))
    v.show(); r = v.rootObject(); r.setProperty('stage', 1); r.setProperty('stage', 4)
    done = []
    QTimer.singleShot(1500, lambda: (done.append(v.grabWindow()), app.quit()))
    app.exec()
    img = done[0]
    img.scaled(600, 338, Qt.KeepAspectRatio, Qt.SmoothTransformation).save(out)
    v.close()

for pkg in sorted(glob.glob(os.path.join(KDE, 'look-and-feel', 'org.orrery.*.desktop'))):
    tid = os.path.basename(pkg).split('.')[2]
    prev = os.path.join(pkg, 'contents', 'previews'); os.makedirs(prev, exist_ok=True)
    shoot(pkg, os.path.join(prev, 'splash.png'))
    wall = os.path.join(BASE, 'wallpapers', THEMES[tid]['wallpaper']['file_stem'] + '-1920x1080.jpg')
    w = QImage(wall)
    w.scaled(600, 338, Qt.KeepAspectRatio, Qt.SmoothTransformation).save(os.path.join(prev, 'preview.png'))
    w.save(os.path.join(prev, 'fullscreenpreview.jpg'), quality=85)
    print('previews', tid)
