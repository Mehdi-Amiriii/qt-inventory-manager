<div align="center">

<img src="docs/icon.png" alt="Inventory Manager" width="96"/>

# Inventory Manager — سیستم مدیریت کالا

**A desktop inventory & point-of-sale app for a computer/laptop shop, built with Python, PySide6 and Qt Quick (QML).**

[![CI](https://github.com/Mehdi-Amiriii/qt-inventory-manager/actions/workflows/ci.yml/badge.svg)](https://github.com/Mehdi-Amiriii/qt-inventory-manager/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/Mehdi-Amiriii/qt-inventory-manager?logo=github)](https://github.com/Mehdi-Amiriii/qt-inventory-manager/releases/latest)
![Python](https://img.shields.io/badge/Python-3.13-3776AB?logo=python&logoColor=white)
![Qt](https://img.shields.io/badge/Qt%206-PySide6%20%2B%20QML-41CD52?logo=qt&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?logo=sqlite&logoColor=white)
![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11%20x64-0078D6?logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green.svg)

*The UI is Persian (right-to-left). A short فارسی summary is at the bottom.*

<img src="docs/screenshots/dashboard-dark.webp" alt="Dashboard" width="900"/>

</div>

---

## Features

- **Dashboard** — animated KPI cards (stock value, today's revenue, low / out-of-stock counts), a smooth 14-day sales chart with hover tooltips, and best-seller bars. KPI cards are clickable and jump to the filtered product list.
- **Products & laptops** — two catalogues with their own fields (laptops have CPU, RAM, storage, GPU, screen, touch, backlit keyboard…). Search, sort by any column, filters (low stock / out of stock / best sellers), pagination, photos.
- **Selling** — sell dialog with quantity stepper and live total; every sale is logged.
- **Sales history & daily report** — Jalali (Solar Hijri) dates, day grouping, product/laptop filter, CSV export of today's sales.
- **CSV import / export** for both catalogues, and **one-click backup / restore** (zip) of the whole database and images.
- **Polished UI** — right-to-left layout, Vazirmatn font, Material icons, dark / light theme (remembered), collapsible sidebar, page transitions, staggered list animations, toasts, floating-label inputs, keyboard shortcuts (`Ctrl+1…4`, `Ctrl+F`, `Ctrl+N`, `F5`).
- **Safe data handling** — SQLite in the per-user AppData folder, whitelisted `ORDER BY` columns, Persian/Arabic digit and thousands-separator normalisation for typed prices.
- **Installer** — a single 64-bit Windows setup `.exe` (PyInstaller + NSIS) with a Persian installer UI.

## Screenshots

| Products (light theme) | Products (dark theme) |
|---|---|
| ![](docs/screenshots/products-light.webp) | ![](docs/screenshots/products-dark.webp) |

| Sell dialog | Sales history |
|---|---|
| ![](docs/screenshots/sell-dialog.webp) | ![](docs/screenshots/sales-light.webp) |

## Download

Grab **`InventoryApp-Setup-x.y.z-x64.exe`** from the [latest release](https://github.com/Mehdi-Amiriii/qt-inventory-manager/releases/latest) and run it.
Requires Windows 10/11 **64-bit** (Qt 6 has no 32-bit Windows builds). The installer is not code-signed yet, so SmartScreen may ask you to confirm (*More info → Run anyway*).

## Run from source

```bash
git clone https://github.com/Mehdi-Amiriii/qt-inventory-manager.git
cd qt-inventory-manager
python -m venv .venv
.venv\Scripts\activate          # Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
python main.py
```

## Tests

```bash
pip install -r requirements-dev.txt
python -m pytest -q             # 115 tests: CRUD, sales, reports, CSV, backup/restore, migrations
```

## Build the Windows installer

```powershell
pip install -r requirements-dev.txt
# needs NSIS (https://nsis.sourceforge.io) for the setup .exe
powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1 -Version 1.0.0
```

The PyInstaller spec trims unused Qt modules (WebEngine, 3D, Multimedia…), taking the app from ~665 MB to ~150 MB (≈39 MB installer).

## Project structure

```
main.py                   app entry point (fonts, icon, QML engine)
managers/product_manager.py   all business logic + SQLite (exposed to QML as slots)
qml/
  main.qml                window, sidebar, header, page transitions, toasts
  Theme.qml  Icons.qml  NumberUtils.qml   design tokens, icon glyphs, number/Jalali helpers
  components/             buttons, inputs, cards, charts, dialogs, pagination…
  pages/                  Dashboard, Products, Laptops, SalesHistory
  fonts/                  Vazirmatn (OFL) + Material Icons Round (Apache 2.0)
tests/                    pytest suite
installer/                PyInstaller spec, NSIS script, build script
```

## Tech stack

Python 3.13 · PySide6 / Qt 6.11 · Qt Quick & QML · SQLite · pytest · PyInstaller · NSIS · GitHub Actions

---

<div dir="rtl">

## خلاصه‌ی فارسی

**سیستم مدیریت کالا** یک برنامه‌ی دسکتاپ برای مدیریت انبار و فروش فروشگاه لوازم کامپیوتر و لپ‌تاپ است:
داشبورد با نمودار فروش، مدیریت کالاها و لپ‌تاپ‌ها با جستجو و فیلتر، ثبت فروش، گزارش روزانه با تاریخ شمسی،
ورود و خروج CSV، پشتیبان‌گیری و بازیابی، تم تیره و روشن و رابط کاملاً راست‌چین با فونت وزیرمتن.
برای نصب، فایل Setup را از بخش [Releases](https://github.com/Mehdi-Amiriii/qt-inventory-manager/releases/latest) دانلود کنید (ویندوز ۱۰ و ۱۱، ۶۴ بیتی).

</div>

## License

[MIT](LICENSE) © Mehdi Amiri. Bundled fonts keep their own licenses (`qml/fonts/`).
