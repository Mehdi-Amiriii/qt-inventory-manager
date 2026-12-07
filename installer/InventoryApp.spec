# -*- mode: python ; coding: utf-8 -*-
# PyInstaller spec for the Windows 64-bit installer build.
# Build:  installer\build_installer.ps1   (runs PyInstaller, then NSIS)
#
# Unlike main.spec this does NOT collect_all("PySide6") (which bundles every
# Qt module, incl. WebEngine, ~650 MB). PyInstaller's own PySide6 hooks pull
# in what the app imports, and the large unused Qt modules are excluded.

from pathlib import Path

ROOT = Path(SPECPATH).parent

UNUSED_QT = [
    "QtWebEngineCore", "QtWebEngineWidgets", "QtWebEngineQuick", "QtWebChannel",
    "QtWebSockets", "QtWebView", "QtPdf", "QtPdfWidgets",
    "Qt3DCore", "Qt3DRender", "Qt3DInput", "Qt3DLogic", "Qt3DAnimation", "Qt3DExtras",
    "QtQuick3D", "QtCharts", "QtDataVisualization", "QtGraphs", "QtGraphsWidgets",
    "QtMultimedia", "QtMultimediaWidgets", "QtSpatialAudio", "QtTextToSpeech",
    "QtLocation", "QtPositioning", "QtSensors", "QtBluetooth", "QtNfc",
    "QtSerialPort", "QtSerialBus", "QtRemoteObjects", "QtScxml", "QtStateMachine",
    "QtSql", "QtTest", "QtDesigner", "QtHelp", "QtUiTools", "QtHttpServer",
    "QtNetworkAuth", "QtCanvasPainter", "QtAxContainer", "QtDBus", "QtVirtualKeyboard",
]

a = Analysis(
    [str(ROOT / "main.py")],
    pathex=[str(ROOT)],
    binaries=[],
    datas=[
        (str(ROOT / "qml"), "qml"),
        (str(ROOT / "assets"), "assets"),
    ],
    hiddenimports=[],
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=["tkinter", "pytest", "unittest"] + ["PySide6." + m for m in UNUSED_QT],
    noarchive=False,
)

# PyInstaller's QtQml hook collects *every* QML module (and the DLLs they
# need). Drop the ones this app never imports to cut the size roughly in half.
UNUSED_QML_DIRS = [
    "Qt3D", "Qt5Compat", "QtCharts", "QtDataVisualization", "QtGraphs", "QtLocation",
    "QtMultimedia", "QtPositioning", "QtQuick3D", "QtRemoteObjects", "QtScxml",
    "QtSensors", "QtTest", "QtTextToSpeech", "QtWebChannel", "QtWebEngine",
    "QtWebSockets", "QtWebView",
    "QtQuick/Controls/Material", "QtQuick/Controls/Universal",
    "QtQuick/Controls/Imagine", "QtQuick/Controls/FluentWinUI3",
    "QtQuick/VirtualKeyboard", "QtQuick/Scene3D", "QtQuick/Scene2D", "QtQuick/Pdf",
]
UNUSED_DLL_PREFIXES = [
    "qt6webengine", "qt6pdf", "qt63d", "qt6quick3d", "qt6charts", "qt6datavisualization",
    "qt6graphs", "qt6multimedia", "qt6spatialaudio", "qt6location", "qt6positioning",
    "qt6sensors", "qt6remoteobjects", "qt6scxml", "qt6statemachine", "qt6test",
    "qt6texttospeech", "qt6webchannel", "qt6websockets", "qt6webview", "qt6virtualkeyboard",
    "qt6bluetooth", "qt6nfc", "qt6serialport", "qt6serialbus", "qt65compat",
    "qt6quickcontrols2material", "qt6quickcontrols2universal", "qt6quickcontrols2imagine",
    "qt6quickcontrols2fluentwinui3", "qt6labsanimation", "qt6quicktest",
    "avcodec", "avformat", "avutil", "swresample", "swscale",
]


def is_needed(entry):
    dest = entry[0].replace("\\", "/")
    lower = dest.lower()
    if "webengine" in lower:
        return False
    for qml_dir in UNUSED_QML_DIRS:
        if ("pyside6/qml/" + qml_dir.lower() + "/") in lower:
            return False
    name = lower.rsplit("/", 1)[-1]
    return not any(name.startswith(prefix) for prefix in UNUSED_DLL_PREFIXES)


a.binaries = [entry for entry in a.binaries if is_needed(entry)]
a.datas = [entry for entry in a.datas if is_needed(entry)]

pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    [],
    exclude_binaries=True,
    name="InventoryApp",          # keep this name: it decides the AppData folder of the database
    icon=str(ROOT / "assets" / "app.ico"),
    version=str(Path(SPECPATH) / "version_info.txt"),
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=False,
    console=False,
)

coll = COLLECT(
    exe,
    a.binaries,
    a.datas,
    strip=False,
    upx=False,
    name="InventoryApp",
)
