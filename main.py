import sys
from pathlib import Path

from PySide6.QtCore import Qt
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication, QIcon
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtQml import QQmlApplicationEngine

from managers.product_manager import ProductManager

APP_DIR = Path(__file__).resolve().parent
QML_DIR = APP_DIR / "qml"


def load_bundled_fonts():
    """Register the bundled Persian UI font (Vazirmatn) and icon font."""
    fonts_dir = QML_DIR / "fonts"
    for font_file in sorted(fonts_dir.glob("*.[ot]tf")):
        QFontDatabase.addApplicationFont(str(font_file))


if __name__ == "__main__":
    # Pin an explicit style before the QGuiApplication is created. This
    # keeps custom button backgrounds fully in control of hover/press
    # visuals everywhere; some native styles (Fusion/Windows) otherwise
    # layer their own hover overlay on top of custom-painted controls.
    QQuickStyle.setStyle("Basic")

    app = QGuiApplication(sys.argv)
    # NOTE: organizationName/applicationName are deliberately left unset.
    # ProductManager stores the database under QStandardPaths.AppDataLocation,
    # which is derived from them; changing them would point the app at a
    # different (empty) data folder. UI preferences use an explicit ini file
    # next to the database instead (see Settings in main.qml).
    app.setLayoutDirection(Qt.RightToLeft)

    load_bundled_fonts()
    app.setWindowIcon(QIcon(str(APP_DIR / "assets" / "app.png")))
    ui_font = QFont("Vazirmatn")
    ui_font.setPixelSize(14)
    ui_font.setHintingPreference(QFont.PreferNoHinting)
    app.setFont(ui_font)

    engine = QQmlApplicationEngine()

    # ProductManager resolves its own OS-standard app-data directory and
    # migrates a legacy CWD-based store.db into it automatically the first
    # time it's constructed (see ProductManager._migrate_legacy_database).
    product_manager = ProductManager()

    engine.rootContext().setContextProperty("productManager", product_manager)

    engine.load(str(QML_DIR / "main.qml"))

    if not engine.rootObjects():
        sys.exit(-1)

    exit_code = app.exec()
    # Tear the QML engine down while productManager is still alive, so
    # bindings don't evaluate against a destroyed context object on exit.
    del engine
    sys.exit(exit_code)
