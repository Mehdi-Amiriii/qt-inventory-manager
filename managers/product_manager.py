"""
ProductManager
==============
Backend logic for the store-management app, exposed to QML via Qt slots.

Key design points:
- The SQLite database lives in the OS-standard per-user app-data folder
  (via QStandardPaths.AppDataLocation), not the current working directory.
  This means the app works the same whether launched from a shortcut,
  a different folder, or a packaged executable.
- Product images are copied into an app-managed "images" subfolder next to
  the database and referenced by filename only. The app never depends on
  the original file staying where the user picked it from.
- Sorting is done through a whitelist of column names, since QML/JS callers
  pass a plain string for the sort column; only whitelisted values are ever
  interpolated into SQL, so this is not a SQL-injection surface.
- Two distinct product kinds are modeled as two separate tables rather than
  one table with lots of nullable columns:
    * "products" - general goods (cables, mice, keyboards, etc.), matching
      the real inventory sheet: item_type/name (brand), sku (code),
      size, price, description, plus supplier/unit.
    * "laptops" - a structurally different item with its own spec fields
      (CPU, RAM, storage, VGA, monitor size, touch, backlit keyboard, etc.)
      that would otherwise sit as empty columns on every non-laptop row.
"""

from PySide6.QtCore import QObject, Slot, QUrl, QStandardPaths
from PySide6.QtGui import QDesktopServices
import csv
import os
import shutil
import sqlite3
import uuid
import zipfile
from datetime import datetime, timedelta


# ---------------------------------------------------------------------------
# Column whitelists — used to safely build ORDER BY clauses from user input.
# ---------------------------------------------------------------------------
PRODUCT_SORTABLE_COLUMNS = {
    "id": "id",
    "name": "name",
    "sku": "sku",
    "item_type": "item_type",
    "size": "size",
    "price": "price",
    "stock": "stock",
    "sold": "sold",
    "supplier": "supplier",
    "unit": "unit",
}

LAPTOP_SORTABLE_COLUMNS = {
    "id": "id",
    "brand": "brand",
    "model": "model",
    "cpu": "cpu",
    "ram_gb": "ram_gb",
    "storage_gb": "storage_gb",
    "price": "price",
    "stock": "stock",
    "sold": "sold",
}

DEFAULT_ITEM_TYPE = "عمومی"
DEFAULT_UNIT = "عدد"


class ProductManager(QObject):
    LOW_STOCK_LIMIT = 5

    def __init__(self, parent=None, app_data_dir=None, legacy_db_path=None):
        """
        app_data_dir: override for the app-data directory. Only meant to be
        used by tests (so tests never touch the real user's database). When
        None (the normal/production case), the OS-standard per-user app-data
        location is used.

        legacy_db_path: path to a pre-migration database (the old
        `store.db` that used to live in the current working directory).
        Only used for the one-time migration in _migrate_legacy_database().
        Defaults to "store.db" relative to the current working directory,
        matching where earlier versions of this app created it.
        """
        super().__init__(parent)

        if app_data_dir is None:
            app_data_dir = QStandardPaths.writableLocation(
                QStandardPaths.AppDataLocation
            )
            if not app_data_dir:
                # Extremely defensive fallback; AppDataLocation should always
                # resolve on a real desktop OS, but never crash if it doesn't.
                app_data_dir = os.path.join(os.path.expanduser("~"), ".store_app")

        self.app_data_dir = app_data_dir
        self.images_dir = os.path.join(self.app_data_dir, "images")
        self.backups_dir = os.path.join(self.app_data_dir, "backups")
        self.db_path = os.path.join(self.app_data_dir, "store.db")

        os.makedirs(self.app_data_dir, exist_ok=True)
        os.makedirs(self.images_dir, exist_ok=True)
        os.makedirs(self.backups_dir, exist_ok=True)

        if legacy_db_path is None:
            legacy_db_path = os.path.join(os.getcwd(), "store.db")
        self._migrate_legacy_database(legacy_db_path)

        self.conn = sqlite3.connect(self.db_path, check_same_thread=False)
        self.conn.execute("PRAGMA foreign_keys = ON")
        self.init_db()

    def _migrate_legacy_database(self, legacy_db_path):
        """
        One-time migration from the pre-app-data-folder version of this app.

        Older versions created store.db in whatever directory the app
        happened to be launched from, with image_path storing raw absolute
        paths. This copies that old database into the new app-data location
        (only if the new location doesn't already have one - so this never
        runs more than once and never overwrites newer data) and then
        converts any absolute image paths it finds into managed images.

        Safe to call even if there's nothing to migrate: it silently does
        nothing if legacy_db_path doesn't exist or a migrated DB already
        exists at self.db_path.
        """
        if os.path.isfile(self.db_path):
            return  # already migrated (or a fresh install) - nothing to do
        if not legacy_db_path or not os.path.isfile(legacy_db_path):
            return  # no legacy database found, nothing to migrate

        try:
            shutil.copyfile(legacy_db_path, self.db_path)
        except OSError:
            return  # if the copy fails, fall through to a fresh empty DB

        # Convert any absolute image_path values into managed images so the
        # migrated products display correctly regardless of where the old
        # image files physically live (as long as they still exist).
        try:
            temp_conn = sqlite3.connect(self.db_path)
            cursor = temp_conn.cursor()
            columns = {row[1] for row in cursor.execute("PRAGMA table_info(products)")}
            if "image_path" in columns:
                cursor.execute("SELECT id, image_path FROM products WHERE image_path IS NOT NULL AND image_path != ''")
                rows = cursor.fetchall()
                for product_id, old_path in rows:
                    if not old_path or not os.path.isabs(old_path) or not os.path.isfile(old_path):
                        continue
                    ext = os.path.splitext(old_path)[1].lower()
                    if ext not in (".jpg", ".jpeg", ".png"):
                        ext = ".png"
                    new_name = f"{uuid.uuid4().hex}{ext}"
                    dest = os.path.join(self.images_dir, new_name)
                    try:
                        shutil.copyfile(old_path, dest)
                        cursor.execute(
                            "UPDATE products SET image_path = ? WHERE id = ?",
                            (new_name, product_id),
                        )
                    except OSError:
                        # Leave this one product's image_path as-is; image_url()
                        # already has a legacy-absolute-path fallback for exactly
                        # this case, so the product just keeps working as before.
                        pass
                temp_conn.commit()
            temp_conn.close()
        except sqlite3.Error:
            # If anything goes wrong reading the legacy schema, leave the
            # copied database as-is; init_db()'s additive migrations plus
            # image_url()'s legacy-path fallback keep it functional.
            pass

    # ------------------------------------------------------------------
    # Schema
    # ------------------------------------------------------------------
    def init_db(self):
        cursor = self.conn.cursor()

        # -- General products (cables, mice, keyboards, accessories, ...) --
        cursor.execute('''
            CREATE TABLE IF NOT EXISTS products (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                price REAL NOT NULL,
                stock INTEGER NOT NULL,
                sold INTEGER NOT NULL,
                image_path TEXT
            )
        ''')

        # Additive migrations — safe to run every startup. Existing
        # databases created before this schema revision get these columns
        # added automatically; brand-new databases get them via the
        # CREATE TABLE above plus these same statements (all no-ops since
        # the columns already exist by the time PRAGMA table_info runs).
        columns = {row[1] for row in cursor.execute("PRAGMA table_info(products)")}
        if "item_type" not in columns:
            if "category" in columns:
                # Renaming an existing "category" column to "item_type".
                # SQLite (3.25+) supports RENAME COLUMN directly.
                cursor.execute("ALTER TABLE products RENAME COLUMN category TO item_type")
            else:
                cursor.execute(
                    f"ALTER TABLE products ADD COLUMN item_type TEXT NOT NULL DEFAULT '{DEFAULT_ITEM_TYPE}'"
                )
        if "supplier" not in columns:
            cursor.execute("ALTER TABLE products ADD COLUMN supplier TEXT NOT NULL DEFAULT ''")
        if "unit" not in columns:
            cursor.execute(
                f"ALTER TABLE products ADD COLUMN unit TEXT NOT NULL DEFAULT '{DEFAULT_UNIT}'"
            )
        if "sku" not in columns:
            cursor.execute("ALTER TABLE products ADD COLUMN sku TEXT")
        if "size" not in columns:
            cursor.execute("ALTER TABLE products ADD COLUMN size TEXT NOT NULL DEFAULT ''")
        if "description" not in columns:
            cursor.execute("ALTER TABLE products ADD COLUMN description TEXT NOT NULL DEFAULT ''")

        # sku is unique when present, but many rows legitimately have no
        # code at all, so this is a partial unique index rather than a
        # plain UNIQUE column constraint (which would only allow a single
        # NULL/empty value across the whole table in SQLite).
        cursor.execute(
            "CREATE UNIQUE INDEX IF NOT EXISTS idx_products_sku_unique "
            "ON products(sku) WHERE sku IS NOT NULL AND sku != ''"
        )
        cursor.execute("CREATE INDEX IF NOT EXISTS idx_products_name ON products(name)")

        # -- Laptops: separate table, its own spec fields --
        cursor.execute('''
            CREATE TABLE IF NOT EXISTS laptops (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                brand TEXT NOT NULL DEFAULT '',
                model TEXT NOT NULL,
                cpu TEXT NOT NULL DEFAULT '',
                ram_gb INTEGER NOT NULL DEFAULT 0,
                storage_gb INTEGER NOT NULL DEFAULT 0,
                storage_type TEXT NOT NULL DEFAULT '',
                vga TEXT NOT NULL DEFAULT '',
                monitor_size TEXT NOT NULL DEFAULT '',
                has_touch INTEGER NOT NULL DEFAULT 0,
                has_backlit_keyboard INTEGER NOT NULL DEFAULT 0,
                other_features TEXT NOT NULL DEFAULT '',
                price REAL NOT NULL,
                stock INTEGER NOT NULL DEFAULT 0,
                sold INTEGER NOT NULL DEFAULT 0,
                image_path TEXT
            )
        ''')
        cursor.execute("CREATE INDEX IF NOT EXISTS idx_laptops_model ON laptops(model)")

        cursor.execute('''
            CREATE TABLE IF NOT EXISTS sales_log (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                sale_date TEXT NOT NULL,
                product_id INTEGER NOT NULL,
                product_name TEXT NOT NULL,
                quantity INTEGER NOT NULL,
                unit_price REAL NOT NULL,
                total_amount REAL NOT NULL,
                item_kind TEXT NOT NULL DEFAULT 'product'
            )
        ''')
        sales_columns = {row[1] for row in cursor.execute("PRAGMA table_info(sales_log)")}
        if "item_kind" not in sales_columns:
            cursor.execute(
                "ALTER TABLE sales_log ADD COLUMN item_kind TEXT NOT NULL DEFAULT 'product'"
            )
        cursor.execute(
            "CREATE INDEX IF NOT EXISTS idx_sales_log_date ON sales_log(sale_date)"
        )
        self.conn.commit()

    # ------------------------------------------------------------------
    # Image handling (shared by products and laptops)
    # ------------------------------------------------------------------
    @Slot(QUrl, result=str)
    def process_image_url(self, file_url):
        """Convert a QML file URL (QUrl or string) to a real OS path."""
        if not file_url:
            return ""
        url = file_url if isinstance(file_url, QUrl) else QUrl(str(file_url))
        local_path = url.toLocalFile()
        return local_path if local_path else str(file_url)

    @Slot(str, result=str)
    def import_image(self, source_path):
        """
        Copy a user-picked image into the app-managed images folder and
        return the new filename (not a full path) to store in the DB.

        Returns "" if source_path is empty, doesn't exist, or copying fails.
        Never raises — image problems should never crash a save operation.
        """
        if not source_path:
            return ""

        path = source_path
        if path.startswith("file:"):
            path = QUrl(path).toLocalFile()

        if not path or not os.path.isfile(path):
            return ""

        # If this path is already inside our managed images folder (e.g. the
        # user is re-saving a product without picking a new image), just
        # keep the existing filename rather than re-copying it.
        try:
            if os.path.commonpath([os.path.abspath(path), os.path.abspath(self.images_dir)]) == os.path.abspath(self.images_dir):
                return os.path.basename(path)
        except ValueError:
            # commonpath raises ValueError on Windows when paths are on
            # different drives; that just means it's definitely not inside
            # images_dir, so fall through to copying it normally.
            pass

        ext = os.path.splitext(path)[1].lower()
        if ext not in (".jpg", ".jpeg", ".png"):
            ext = ".png"
        new_name = f"{uuid.uuid4().hex}{ext}"
        dest = os.path.join(self.images_dir, new_name)

        try:
            shutil.copyfile(path, dest)
            return new_name
        except OSError:
            return ""

    @Slot(str, result=str)
    def image_url(self, image_filename):
        """
        Return a valid file:// URL for a QML Image source, given either
        a bare filename (new-style, stored relative to images_dir) or a
        legacy absolute path (for products saved before this feature).
        Returns "" if the file can't be found, so QML can show a placeholder.
        """
        if not image_filename:
            return ""

        candidate = str(image_filename)
        if candidate.startswith("file:"):
            candidate = QUrl(candidate).toLocalFile()

        # New-style: bare filename living in images_dir.
        managed_path = os.path.join(self.images_dir, candidate)
        if os.path.isfile(managed_path):
            return QUrl.fromLocalFile(managed_path).toString()

        # Legacy: an absolute path stored directly (from before this change).
        abs_path = os.path.abspath(os.path.normpath(candidate))
        if os.path.isfile(abs_path):
            return QUrl.fromLocalFile(abs_path).toString()

        return ""

    @Slot(str, result=bool)
    def open_image(self, image_filename):
        """Open a product image with the operating system's default viewer."""
        url = self.image_url(image_filename)
        return bool(url) and QDesktopServices.openUrl(QUrl(url))

    @staticmethod
    def _normalize_number(value):
        digits = str(value or "").translate(str.maketrans(
            "۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789"))
        return digits.replace(",", "").replace("٬", "").replace("٫", ".").strip()

    # ------------------------------------------------------------------
    # Product CRUD (general goods: cables, mice, keyboards, etc.)
    # ------------------------------------------------------------------
    @Slot(str, float, int, int, str, str, str, str, str, str, str)
    def add_product(self, name, price, stock, sold, image_path, item_type, supplier, unit, sku, size, description):
        stored_image = self.import_image(image_path)
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            INSERT INTO products
                (name, price, stock, sold, image_path, item_type, supplier, unit, sku, size, description)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''',
            (
                name,
                price,
                stock,
                sold,
                stored_image,
                item_type or DEFAULT_ITEM_TYPE,
                supplier or "",
                unit or DEFAULT_UNIT,
                sku.strip() if sku else None,
                size or "",
                description or "",
            ),
        )
        self.conn.commit()

    @Slot(int, str, float, int, int, str, str, str, str, str, str, str)
    def update_product(self, product_id, name, price, stock, sold, image_path, item_type, supplier, unit, sku, size, description):
        stored_image = self.import_image(image_path)
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            UPDATE products
            SET name = ?, price = ?, stock = ?, sold = ?, image_path = ?,
                item_type = ?, supplier = ?, unit = ?, sku = ?, size = ?, description = ?
            WHERE id = ?
            ''',
            (
                name,
                price,
                stock,
                sold,
                stored_image,
                item_type or DEFAULT_ITEM_TYPE,
                supplier or "",
                unit or DEFAULT_UNIT,
                sku.strip() if sku else None,
                size or "",
                description or "",
                product_id,
            ),
        )
        self.conn.commit()

    @Slot(int)
    def delete_product(self, product_id):
        cursor = self.conn.cursor()
        cursor.execute('DELETE FROM products WHERE id = ?', (product_id,))
        self.conn.commit()

    def _row_to_product(self, row):
        return {
            'id': row[0],
            'name': row[1] or "",
            'price': row[2] or 0.0,
            'stock': row[3] or 0,
            'sold': row[4] or 0,
            'image_path': row[5] if row[5] else "",
            'item_type': row[6] or DEFAULT_ITEM_TYPE,
            'supplier': row[7] or "",
            'unit': row[8] or DEFAULT_UNIT,
            'sku': row[9] or "",
            'size': row[10] or "",
            'description': row[11] or "",
            'low_stock': (row[3] or 0) <= self.LOW_STOCK_LIMIT,
            'out_of_stock': (row[3] or 0) <= 0,
        }

    _PRODUCT_COLUMNS = (
        "id, name, price, stock, sold, image_path, item_type, supplier, unit, sku, size, description"
    )

    @Slot(str, str, bool, str, int, int, result='QVariantMap')
    def get_products_page(self, search_text, sort_column, sort_descending, filter_mode, page, page_size):
        """
        Unified, filterable, sortable, paginated product query.

        filter_mode: "" (all), "low_stock", "out_of_stock", or "best_selling"
        Returns {"items": [...], "total_count": N, "page": page, "page_size": page_size}
        """
        cursor = self.conn.cursor()

        where_clauses = []
        params = []

        if search_text:
            where_clauses.append(
                "(name LIKE ? OR item_type LIKE ? OR supplier LIKE ? OR sku LIKE ?)"
            )
            like = f"%{search_text}%"
            params.extend([like, like, like, like])

        if filter_mode == "low_stock":
            where_clauses.append("stock > 0 AND stock <= ?")
            params.append(self.LOW_STOCK_LIMIT)
        elif filter_mode == "out_of_stock":
            where_clauses.append("stock <= 0")
        # "best_selling" doesn't filter rows out; it just changes default sort
        # below (handled via sort_column fallback), so no WHERE clause here.

        where_sql = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""

        # If the caller passed an explicit, recognized sort column, always
        # respect it (and their chosen direction) even under best_selling -
        # e.g. the user clicked the "Price" column header while the
        # best-selling filter chip was active. Only fall back to a
        # sold-descending default when no explicit column was chosen.
        explicit_column_requested = sort_column in PRODUCT_SORTABLE_COLUMNS
        if filter_mode == "best_selling" and not explicit_column_requested:
            column = "sold"
            direction = "DESC"
        else:
            column = PRODUCT_SORTABLE_COLUMNS.get(sort_column, "id")
            direction = "DESC" if sort_descending else "ASC"

        count_sql = f"SELECT COUNT(*) FROM products {where_sql}"
        cursor.execute(count_sql, params)
        total_count = cursor.fetchone()[0]

        page = max(page, 0)
        page_size = max(page_size, 1)
        offset = page * page_size

        query = (
            f"SELECT {self._PRODUCT_COLUMNS} FROM products {where_sql} "
            f"ORDER BY {column} {direction}, id ASC LIMIT ? OFFSET ?"
        )
        cursor.execute(query, params + [page_size, offset])
        items = [self._row_to_product(row) for row in cursor.fetchall()]

        return {
            "items": items,
            "total_count": total_count,
            "page": page,
            "page_size": page_size,
        }

    @Slot(result='QVariantList')
    def get_products(self):
        """Kept for backward compatibility / CSV export / simple callers."""
        cursor = self.conn.cursor()
        cursor.execute(f"SELECT {self._PRODUCT_COLUMNS} FROM products ORDER BY id")
        return [self._row_to_product(row) for row in cursor.fetchall()]

    @Slot(str, result='QVariantList')
    def search_products(self, search_text):
        """Kept for backward compatibility with the previous simple search box."""
        cursor = self.conn.cursor()
        cursor.execute(
            f"SELECT {self._PRODUCT_COLUMNS} FROM products "
            "WHERE name LIKE ? OR item_type LIKE ? OR supplier LIKE ? OR sku LIKE ?",
            (f"%{search_text}%", f"%{search_text}%", f"%{search_text}%", f"%{search_text}%"),
        )
        return [self._row_to_product(row) for row in cursor.fetchall()]

    @Slot(result='QVariantList')
    def get_item_types(self):
        cursor = self.conn.cursor()
        cursor.execute(
            "SELECT DISTINCT item_type FROM products WHERE item_type IS NOT NULL AND item_type != '' ORDER BY item_type"
        )
        return [row[0] for row in cursor.fetchall()]

    @Slot(result='QVariantList')
    def get_suppliers(self):
        cursor = self.conn.cursor()
        cursor.execute(
            "SELECT DISTINCT supplier FROM products WHERE supplier IS NOT NULL AND supplier != '' ORDER BY supplier"
        )
        return [row[0] for row in cursor.fetchall()]

    @Slot(int, result=int)
    def get_stock(self, product_id):
        cursor = self.conn.cursor()
        cursor.execute('SELECT stock FROM products WHERE id = ?', (product_id,))
        row = cursor.fetchone()
        return row[0] if row else 0

    @Slot(str, result='QVariantMap')
    def find_product_by_sku(self, sku):
        """Look up a single product by its exact SKU (کد). Returns {} if not found or sku is blank."""
        if not sku:
            return {}
        cursor = self.conn.cursor()
        cursor.execute(f"SELECT {self._PRODUCT_COLUMNS} FROM products WHERE sku = ?", (sku.strip(),))
        row = cursor.fetchone()
        return self._row_to_product(row) if row else {}

    # ------------------------------------------------------------------
    # Laptop CRUD (separate structure: CPU/RAM/storage/VGA/etc.)
    # ------------------------------------------------------------------
    _LAPTOP_COLUMNS = (
        "id, brand, model, cpu, ram_gb, storage_gb, storage_type, vga, "
        "monitor_size, has_touch, has_backlit_keyboard, other_features, "
        "price, stock, sold, image_path"
    )

    def _row_to_laptop(self, row):
        return {
            'id': row[0],
            'brand': row[1] or "",
            'model': row[2] or "",
            'cpu': row[3] or "",
            'ram_gb': row[4] or 0,
            'storage_gb': row[5] or 0,
            'storage_type': row[6] or "",
            'vga': row[7] or "",
            'monitor_size': row[8] or "",
            'has_touch': bool(row[9]),
            'has_backlit_keyboard': bool(row[10]),
            'other_features': row[11] or "",
            'price': row[12] or 0.0,
            'stock': row[13] or 0,
            'sold': row[14] or 0,
            'image_path': row[15] if row[15] else "",
            'low_stock': (row[13] or 0) <= self.LOW_STOCK_LIMIT,
            'out_of_stock': (row[13] or 0) <= 0,
        }

    @Slot(str, str, str, int, int, str, str, str, bool, bool, str, float, int, int, str)
    def add_laptop(self, brand, model, cpu, ram_gb, storage_gb, storage_type, vga,
                   monitor_size, has_touch, has_backlit_keyboard, other_features,
                   price, stock, sold, image_path):
        stored_image = self.import_image(image_path)
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            INSERT INTO laptops
                (brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
                 has_touch, has_backlit_keyboard, other_features, price, stock, sold, image_path)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''',
            (
                brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
                int(bool(has_touch)), int(bool(has_backlit_keyboard)), other_features,
                price, stock, sold, stored_image,
            ),
        )
        self.conn.commit()

    @Slot(int, str, str, str, int, int, str, str, str, bool, bool, str, float, int, int, str)
    def update_laptop(self, laptop_id, brand, model, cpu, ram_gb, storage_gb, storage_type, vga,
                       monitor_size, has_touch, has_backlit_keyboard, other_features,
                       price, stock, sold, image_path):
        stored_image = self.import_image(image_path)
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            UPDATE laptops
            SET brand = ?, model = ?, cpu = ?, ram_gb = ?, storage_gb = ?, storage_type = ?,
                vga = ?, monitor_size = ?, has_touch = ?, has_backlit_keyboard = ?,
                other_features = ?, price = ?, stock = ?, sold = ?, image_path = ?
            WHERE id = ?
            ''',
            (
                brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
                int(bool(has_touch)), int(bool(has_backlit_keyboard)), other_features,
                price, stock, sold, stored_image, laptop_id,
            ),
        )
        self.conn.commit()

    @Slot(int)
    def delete_laptop(self, laptop_id):
        cursor = self.conn.cursor()
        cursor.execute('DELETE FROM laptops WHERE id = ?', (laptop_id,))
        self.conn.commit()

    @Slot(str, str, bool, int, int, result='QVariantMap')
    def get_laptops_page(self, search_text, sort_column, sort_descending, page, page_size):
        cursor = self.conn.cursor()

        where_clauses = []
        params = []
        if search_text:
            where_clauses.append("(brand LIKE ? OR model LIKE ? OR cpu LIKE ? OR vga LIKE ?)")
            like = f"%{search_text}%"
            params.extend([like, like, like, like])
        where_sql = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""

        column = LAPTOP_SORTABLE_COLUMNS.get(sort_column, "id")
        direction = "DESC" if sort_descending else "ASC"

        cursor.execute(f"SELECT COUNT(*) FROM laptops {where_sql}", params)
        total_count = cursor.fetchone()[0]

        page = max(page, 0)
        page_size = max(page_size, 1)
        offset = page * page_size

        query = (
            f"SELECT {self._LAPTOP_COLUMNS} FROM laptops {where_sql} "
            f"ORDER BY {column} {direction}, id ASC LIMIT ? OFFSET ?"
        )
        cursor.execute(query, params + [page_size, offset])
        items = [self._row_to_laptop(row) for row in cursor.fetchall()]

        return {"items": items, "total_count": total_count, "page": page, "page_size": page_size}

    @Slot(result='QVariantList')
    def get_laptops(self):
        cursor = self.conn.cursor()
        cursor.execute(f"SELECT {self._LAPTOP_COLUMNS} FROM laptops ORDER BY id")
        return [self._row_to_laptop(row) for row in cursor.fetchall()]

    @Slot(int, int, result=bool)
    def sell_laptop(self, laptop_id, quantity):
        if quantity <= 0:
            return False
        cursor = self.conn.cursor()
        cursor.execute('SELECT brand, model, price, stock, sold FROM laptops WHERE id = ?', (laptop_id,))
        row = cursor.fetchone()
        if not row or row[3] < quantity:
            return False

        brand, model, unit_price, stock, sold = row
        new_stock = stock - quantity
        new_sold = sold + quantity
        cursor.execute('UPDATE laptops SET stock = ?, sold = ? WHERE id = ?', (new_stock, new_sold, laptop_id))

        display_name = f"{brand} {model}".strip()
        total_amount = float(unit_price) * int(quantity)
        cursor.execute(
            '''
            INSERT INTO sales_log
                (sale_date, product_id, product_name, quantity, unit_price, total_amount, item_kind)
            VALUES (?, ?, ?, ?, ?, ?, 'laptop')
            ''',
            (datetime.now().strftime("%Y-%m-%d"), laptop_id, display_name, quantity, unit_price, total_amount),
        )
        self.conn.commit()
        return True

    # ------------------------------------------------------------------
    # CSV export / import (general products)
    # ------------------------------------------------------------------
    @Slot(result=bool)
    def export_to_csv(self):
        try:
            cursor = self.conn.cursor()
            cursor.execute(f"SELECT {self._PRODUCT_COLUMNS} FROM products")
            rows = cursor.fetchall()

            if not rows:
                return False

            column_names = [description[0] for description in cursor.description]
            file_path = os.path.join(self.app_data_dir, "export.csv")

            with open(file_path, mode='w', newline='', encoding='utf-8-sig') as file:
                writer = csv.writer(file)
                writer.writerow(column_names)
                writer.writerows(rows)

            return True
        except OSError:
            return False

    @Slot(str, result='QVariantMap')
    def import_products_from_csv(self, file_path):
        """
        Import products from a CSV file.

        Column headers are matched case-insensitively against both the
        app's internal English names (name, price, stock, sold, item_type,
        supplier, unit, sku, size, description) and the real-world Persian
        headers used in the original inventory sheet (name/برند, price,
        stock/count, item_type, sku/code, size, description), so a CSV
        saved directly from the original Excel sheet (with matching
        headers) can be imported without renaming columns by hand first.

        Upsert key: sku (product code), when present and non-empty, is
        unique per product and used to update an existing row rather than
        create a duplicate. Rows without a sku are always inserted as new
        products (there's no reliable way to match them to an existing row).
        """
        imported = 0
        skipped = 0
        errors = []
        cursor = self.conn.cursor()

        # Maps recognized header names (lowercased) to our internal field.
        # Persian header variants are included so a CSV exported directly
        # from the original Excel sheet can be imported without first
        # renaming columns by hand.
        header_aliases = {
            "name": "name", "\u0646\u0627\u0645": "name", "brand": "name",
            "price": "price", "\u0642\u06cc\u0645\u062a": "price",
            "stock": "stock", "\u0645\u0648\u062c\u0648\u062f\u06cc": "stock", "\u062a\u0639\u062f\u0627\u062f": "stock",
            "sold": "sold", "\u0641\u0631\u0648\u0634": "sold",
            "item_type": "item_type", "category": "item_type", "\u062c\u0646\u0633": "item_type",
            "supplier": "supplier",
            "unit": "unit", "\u0648\u0627\u062d\u062f": "unit",
            "sku": "sku", "\u06a9\u062f": "sku", "code": "sku",
            "size": "size", "\u0627\u0646\u062f\u0627\u0632\u0647": "size",
            "description": "description", "\u062a\u0648\u0636\u06cc\u062d\u0627\u062a": "description",
            "image_path": "image_path",
        }

        try:
            path = QUrl(str(file_path)).toLocalFile() if str(file_path).startswith("file:") else str(file_path)
            if not path or not os.path.isfile(path):
                return {"success": False, "imported": 0, "skipped": 0, "message": "CSV file was not found."}

            with open(path, mode="r", newline="", encoding="utf-8-sig") as file:
                reader = csv.DictReader(file)
                if not reader.fieldnames:
                    return {"success": False, "imported": 0, "skipped": 0, "message": "The CSV file has no header row."}

                # Detect the single most common failure mode up front: none
                # of the file's actual headers matched anything we know
                # about. Reporting "N invalid rows" with no further detail
                # in that case is useless - this tells the user exactly
                # which headers we saw and which we recognize.
                recognized_headers = [
                    h for h in reader.fieldnames
                    if h is not None and str(h).strip().lower() in header_aliases
                ]
                if not recognized_headers:
                    seen = ", ".join(str(h) for h in reader.fieldnames if h)
                    return {
                        "success": False, "imported": 0, "skipped": 0,
                        "message": (
                            "None of the column headers in this file were recognized. "
                            f"Headers found: {seen}. Expected at least 'name' or 'item_type', "
                            "and 'price' (or their Persian equivalents نام, جنس, قیمت)."
                        ),
                    }

                for line_number, raw_row in enumerate(reader, start=2):
                    row = {}
                    for key, value in raw_row.items():
                        if key is None:
                            continue
                        normalized_key = header_aliases.get(str(key).strip().lower())
                        if normalized_key:
                            row[normalized_key] = (value or "").strip()

                    name = row.get("name", "")
                    item_type = row.get("item_type", "") or ""
                    if not name and not item_type:
                        # Genuinely nothing to identify this row by - only
                        # then is it truly unusable and skipped.
                        skipped += 1
                        errors.append(f"row {line_number}: missing both name and item_type")
                        continue
                    if not name:
                        # Real-world sheets often have rows with an item
                        # type (e.g. "کابل hdmi") but no brand filled in.
                        # Falling back to the item type as the display name
                        # keeps the row instead of silently dropping it.
                        name = item_type
                    if not item_type:
                        item_type = DEFAULT_ITEM_TYPE

                    price_raw = row.get("price")
                    if not price_raw:
                        skipped += 1
                        errors.append(f"row {line_number} ({name}): missing price")
                        continue

                    try:
                        price = float(self._normalize_number(price_raw))
                    except (TypeError, ValueError):
                        skipped += 1
                        errors.append(f"row {line_number} ({name}): invalid price '{price_raw}'")
                        continue

                    try:
                        stock = int(self._normalize_number(row.get("stock") or "0") or "0")
                        sold = int(self._normalize_number(row.get("sold") or "0") or "0")
                        if price < 0 or stock < 0 or sold < 0:
                            raise ValueError("negative value")
                    except (TypeError, ValueError):
                        skipped += 1
                        errors.append(f"row {line_number} ({name}): invalid numeric value in stock/sold")
                        continue

                    image_path = row.get("image_path", "")
                    supplier = row.get("supplier", "") or ""
                    unit = row.get("unit", DEFAULT_UNIT) or DEFAULT_UNIT
                    sku = row.get("sku", "") or ""
                    size = row.get("size", "") or ""
                    description = row.get("description", "") or ""

                    existing_id = None
                    if sku:
                        cursor.execute("SELECT id FROM products WHERE sku = ?", (sku,))
                        existing = cursor.fetchone()
                        if existing:
                            existing_id = existing[0]

                    if existing_id is not None:
                        cursor.execute(
                            """UPDATE products SET name = ?, price = ?, stock = ?, sold = ?,
                               image_path = COALESCE(NULLIF(?, ''), image_path),
                               item_type = ?, supplier = ?, unit = ?, size = ?, description = ?
                               WHERE id = ?""",
                            (name, price, stock, sold, image_path, item_type, supplier, unit,
                             size, description, existing_id),
                        )
                    else:
                        cursor.execute(
                            """INSERT INTO products
                               (name, price, stock, sold, image_path, item_type, supplier, unit, sku, size, description)
                               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                            (name, price, stock, sold, image_path, item_type, supplier, unit,
                             sku or None, size, description),
                        )
                    imported += 1

            self.conn.commit()
            message = f"Imported {imported} product(s)."
            if skipped:
                message += f" Skipped {skipped} invalid row(s)."
                if errors:
                    shown = errors[:5]
                    message += " Details: " + "; ".join(shown)
                    if len(errors) > len(shown):
                        message += f"; (+{len(errors) - len(shown)} more)"
            return {"success": True, "imported": imported, "skipped": skipped, "message": message}
        except Exception as error:
            self.conn.rollback()
            return {
                "success": False, "imported": imported, "skipped": skipped,
                "message": f"Import failed: {error}",
            }

    # ------------------------------------------------------------------
    # CSV export / import (laptops)
    # ------------------------------------------------------------------
    @Slot(result=bool)
    def export_laptops_to_csv(self):
        try:
            cursor = self.conn.cursor()
            cursor.execute(f"SELECT {self._LAPTOP_COLUMNS} FROM laptops")
            rows = cursor.fetchall()

            if not rows:
                return False

            column_names = [description[0] for description in cursor.description]
            file_path = os.path.join(self.app_data_dir, "laptops_export.csv")

            with open(file_path, mode='w', newline='', encoding='utf-8-sig') as file:
                writer = csv.writer(file)
                writer.writerow(column_names)
                # has_touch / has_backlit_keyboard are stored as 0/1 ints in
                # the DB already (see _row_to_laptop / add_laptop), so the
                # raw row tuples export cleanly without extra conversion.
                writer.writerows(rows)

            return True
        except OSError:
            return False

    @Slot(str, result='QVariantMap')
    def import_laptops_from_csv(self, file_path):
        """
        Import laptops from a CSV file.

        Column headers are matched case-insensitively against internal
        English names (brand, model, cpu, ram_gb, storage_gb, storage_type,
        vga, monitor_size, has_touch, has_backlit_keyboard, other_features,
        price, stock, sold) and common Persian equivalents matching the
        original laptop inventory sheet (برند, مدل, رم, حافظه, قیمت,
        موجودی, لمسی, کیبورد نور دار).

        Upsert key: (brand, model) together, case-insensitively, since
        laptops don't have a separate SKU/code field in this schema - a
        matching brand+model pair updates the existing row rather than
        creating a duplicate.
        """
        imported = 0
        skipped = 0
        errors = []
        cursor = self.conn.cursor()

        header_aliases = {
            "brand": "brand", "\u0628\u0631\u0646\u062f": "brand",
            "model": "model", "\u0645\u062f\u0644": "model",
            "cpu": "cpu", "\u067e\u0631\u062f\u0627\u0632\u0646\u062f\u0647": "cpu",
            "ram_gb": "ram_gb", "ram": "ram_gb", "\u0631\u0645": "ram_gb",
            "storage_gb": "storage_gb", "storage": "storage_gb", "\u062d\u0627\u0641\u0638\u0647": "storage_gb",
            "ssd": "storage_gb", "hdd": "storage_gb", "capacity": "storage_gb",
            "storage_type": "storage_type", "type": "storage_type",
            "vga": "vga", "\u06af\u0631\u0627\u0641\u06cc\u06a9": "vga", "gpu": "vga",
            "monitor_size": "monitor_size", "monitor": "monitor_size", "\u0645\u0627\u0646\u06cc\u062a\u0648\u0631": "monitor_size",
            "screen": "monitor_size", "display": "monitor_size",
            "has_touch": "has_touch", "touch": "has_touch", "\u0644\u0645\u0633\u06cc": "has_touch",
            "has_backlit_keyboard": "has_backlit_keyboard", "backlit": "has_backlit_keyboard",
            "b.l key": "has_backlit_keyboard", "bl key": "has_backlit_keyboard", "b.l.key": "has_backlit_keyboard",
            "backlit keyboard": "has_backlit_keyboard", "\u06a9\u06cc\u0628\u0648\u0631\u062f \u0646\u0648\u0631 \u062f\u0627\u0631": "has_backlit_keyboard",
            "other_features": "other_features", "other": "other_features", "features": "other_features",
            "\u0633\u0627\u06cc\u0631 \u0627\u0645\u06a9\u0627\u0646\u0627\u062a": "other_features",
            "price": "price", "\u0642\u06cc\u0645\u062a": "price",
            "stock": "stock", "\u0645\u0648\u062c\u0648\u062f\u06cc": "stock", "qty": "stock", "quantity": "stock",
            "sold": "sold", "\u0641\u0631\u0648\u0634": "sold",
            "image_path": "image_path",
        }

        truthy_values = {"1", "true", "yes", "y", "\u0628\u0644\u0647", "\u062f\u0627\u0631\u062f", "*"}

        try:
            path = QUrl(str(file_path)).toLocalFile() if str(file_path).startswith("file:") else str(file_path)
            if not path or not os.path.isfile(path):
                return {"success": False, "imported": 0, "skipped": 0, "message": "CSV file was not found."}

            with open(path, mode="r", newline="", encoding="utf-8-sig") as file:
                reader = csv.DictReader(file)
                if not reader.fieldnames:
                    return {"success": False, "imported": 0, "skipped": 0, "message": "The CSV file has no header row."}

                # Detect the single most common failure mode up front: none
                # of the file's actual headers matched anything we know
                # about. Reporting "8 invalid rows" with no further detail
                # in that case is useless - this tells the user exactly
                # which headers we saw and which we could use.
                recognized_headers = [
                    h for h in reader.fieldnames
                    if h is not None and str(h).strip().lower() in header_aliases
                ]
                if not recognized_headers:
                    seen = ", ".join(str(h) for h in reader.fieldnames if h)
                    return {
                        "success": False, "imported": 0, "skipped": 0,
                        "message": (
                            "None of the column headers in this file were recognized. "
                            f"Headers found: {seen}. Expected at least 'model' and 'price' "
                            "(or their Persian equivalents مدل and قیمت)."
                        ),
                    }

                for line_number, raw_row in enumerate(reader, start=2):
                    row = {}
                    for key, value in raw_row.items():
                        if key is None:
                            continue
                        normalized_key = header_aliases.get(str(key).strip().lower())
                        if normalized_key:
                            row[normalized_key] = (value or "").strip()

                    model = row.get("model", "")
                    if not model:
                        skipped += 1
                        errors.append(f"row {line_number}: missing model")
                        continue
                    brand = row.get("brand", "") or ""

                    price_raw = row.get("price")
                    if not price_raw:
                        skipped += 1
                        errors.append(f"row {line_number} ({model}): missing price")
                        continue

                    try:
                        price = float(self._normalize_number(price_raw))
                    except (TypeError, ValueError):
                        skipped += 1
                        errors.append(f"row {line_number} ({model}): invalid price '{price_raw}'")
                        continue

                    try:
                        stock = int(self._normalize_number(row.get("stock") or "0") or "0")
                        sold = int(self._normalize_number(row.get("sold") or "0") or "0")
                        ram_gb = int(self._normalize_number(row.get("ram_gb") or "0") or "0")
                        storage_gb = int(self._normalize_number(row.get("storage_gb") or "0") or "0")
                        if price < 0 or stock < 0 or sold < 0 or ram_gb < 0 or storage_gb < 0:
                            raise ValueError("negative value")
                    except (TypeError, ValueError):
                        skipped += 1
                        errors.append(f"row {line_number} ({model}): invalid numeric value in stock/sold/ram/storage")
                        continue

                    cpu = row.get("cpu", "") or ""
                    storage_type = row.get("storage_type", "") or ""
                    vga = row.get("vga", "") or ""
                    monitor_size = row.get("monitor_size", "") or ""
                    other_features = row.get("other_features", "") or ""
                    image_path = row.get("image_path", "") or ""
                    has_touch = str(row.get("has_touch", "")).strip().lower() in truthy_values
                    has_backlit_keyboard = str(row.get("has_backlit_keyboard", "")).strip().lower() in truthy_values

                    cursor.execute(
                        "SELECT id FROM laptops WHERE lower(brand) = lower(?) AND lower(model) = lower(?)",
                        (brand, model),
                    )
                    existing = cursor.fetchone()

                    if existing:
                        cursor.execute(
                            """UPDATE laptops SET brand = ?, model = ?, cpu = ?, ram_gb = ?, storage_gb = ?,
                               storage_type = ?, vga = ?, monitor_size = ?, has_touch = ?,
                               has_backlit_keyboard = ?, other_features = ?, price = ?, stock = ?, sold = ?,
                               image_path = COALESCE(NULLIF(?, ''), image_path)
                               WHERE id = ?""",
                            (brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
                             int(has_touch), int(has_backlit_keyboard), other_features, price, stock, sold,
                             image_path, existing[0]),
                        )
                    else:
                        cursor.execute(
                            """INSERT INTO laptops
                               (brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
                                has_touch, has_backlit_keyboard, other_features, price, stock, sold, image_path)
                               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                            (brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
                             int(has_touch), int(has_backlit_keyboard), other_features, price, stock, sold,
                             image_path),
                        )
                    imported += 1

            self.conn.commit()
            message = f"Imported {imported} laptop(s)."
            if skipped:
                message += f" Skipped {skipped} invalid row(s)."
                if errors:
                    shown = errors[:5]
                    message += " Details: " + "; ".join(shown)
                    if len(errors) > len(shown):
                        message += f"; (+{len(errors) - len(shown)} more)"
            return {"success": True, "imported": imported, "skipped": skipped, "message": message}
        except Exception as error:
            self.conn.rollback()
            return {
                "success": False, "imported": imported, "skipped": skipped,
                "message": f"Import failed: {error}",
            }

    # ------------------------------------------------------------------
    # Sales
    # ------------------------------------------------------------------
    @Slot(int, int, result=bool)
    def sell_product(self, product_id, quantity):
        if quantity <= 0:
            return False

        cursor = self.conn.cursor()
        cursor.execute('SELECT name, price, stock, sold FROM products WHERE id = ?', (product_id,))
        row = cursor.fetchone()

        if not row or row[2] < quantity:
            return False

        product_name, unit_price, stock, sold = row
        new_stock = stock - quantity
        new_sold = sold + quantity
        cursor.execute(
            'UPDATE products SET stock = ?, sold = ? WHERE id = ?',
            (new_stock, new_sold, product_id),
        )
        total_amount = float(unit_price) * int(quantity)
        cursor.execute(
            '''
            INSERT INTO sales_log
                (sale_date, product_id, product_name, quantity, unit_price, total_amount, item_kind)
            VALUES (?, ?, ?, ?, ?, ?, 'product')
            ''',
            (
                datetime.now().strftime("%Y-%m-%d"),
                product_id,
                product_name,
                quantity,
                unit_price,
                total_amount,
            ),
        )
        self.conn.commit()
        return True

    @Slot(result='QVariantMap')
    def get_today_report(self):
        today = datetime.now().strftime("%Y-%m-%d")
        cursor = self.conn.cursor()
        cursor.execute(
            'SELECT COALESCE(SUM(quantity), 0), COALESCE(SUM(total_amount), 0) '
            'FROM sales_log WHERE sale_date = ?',
            (today,),
        )
        totals = cursor.fetchone()

        cursor.execute(
            '''
            SELECT product_name, SUM(quantity), SUM(total_amount)
            FROM sales_log
            WHERE sale_date = ?
            GROUP BY product_name
            ORDER BY SUM(quantity) DESC, product_name ASC
            ''',
            (today,),
        )
        lines = [
            {"name": row[0], "quantity": row[1], "amount": row[2]}
            for row in cursor.fetchall()
        ]
        return {
            "date": today,
            "total_items": totals[0] if totals else 0,
            "total_amount": totals[1] if totals else 0.0,
            "lines": lines,
        }

    @Slot(result=bool)
    def reset_today_report(self):
        today = datetime.now().strftime("%Y-%m-%d")
        self.conn.execute('DELETE FROM sales_log WHERE sale_date = ?', (today,))
        self.conn.commit()
        return True

    @Slot(result='QVariantMap')
    def export_today_sales_to_csv(self):
        """
        Export today's sales as a CSV file that opens cleanly in Excel.

        Exports one row per individual sale transaction (not pre-grouped
        totals), so the file works as a real, auditable daily sales record
        rather than just a summary - each row keeps its own time-ordered
        identity, quantity, unit price, and whether it was a general
        product or a laptop. A totals row is appended at the end for a
        quick at-a-glance check.

        The file is named with today's date so re-running this later in
        the same day overwrites the same file rather than accumulating
        duplicates, and running it again tomorrow produces a new file
        instead of overwriting yesterday's.
        """
        today = datetime.now().strftime("%Y-%m-%d")
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            SELECT sale_date, product_name, quantity, unit_price, total_amount, item_kind
            FROM sales_log
            WHERE sale_date = ?
            ORDER BY id ASC
            ''',
            (today,),
        )
        rows = cursor.fetchall()

        if not rows:
            return {"success": False, "path": "", "message": "امروز فروشی ثبت نشده است."}

        file_path = os.path.join(self.app_data_dir, f"sales_{today}.csv")
        kind_labels = {"product": "کالا", "laptop": "لپ‌تاپ"}

        try:
            with open(file_path, mode='w', newline='', encoding='utf-8-sig') as file:
                writer = csv.writer(file)
                writer.writerow(["تاریخ", "نام کالا", "نوع", "تعداد", "قیمت واحد", "مبلغ کل"])

                total_quantity = 0
                total_amount = 0.0
                for sale_date, product_name, quantity, unit_price, amount, item_kind in rows:
                    writer.writerow([
                        sale_date,
                        product_name,
                        kind_labels.get(item_kind, item_kind),
                        quantity,
                        unit_price,
                        amount,
                    ])
                    total_quantity += quantity
                    total_amount += amount

                writer.writerow([])
                writer.writerow(["", "جمع کل", "", total_quantity, "", total_amount])

            return {
                "success": True,
                "path": file_path,
                "message": f"گزارش فروش امروز ذخیره شد: {os.path.basename(file_path)}",
            }
        except OSError as error:
            return {"success": False, "path": "", "message": f"خطا در ذخیره فایل: {error}"}

    @Slot(result='QVariantList')
    def get_sales_history(self):
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            SELECT sale_date, product_name, quantity, unit_price, total_amount, item_kind
            FROM sales_log
            ORDER BY id DESC
            LIMIT 500
            '''
        )
        return [
            {
                "date": row[0],
                "name": row[1],
                "quantity": row[2],
                "unit_price": row[3],
                "amount": row[4],
                "item_kind": row[5] or "product",
            }
            for row in cursor.fetchall()
        ]

    # ------------------------------------------------------------------
    # Dashboard aggregates
    # ------------------------------------------------------------------
    @Slot(result='QVariantMap')
    def get_statistics(self):
        cursor = self.conn.cursor()
        cursor.execute(
            """
            SELECT
                COUNT(id),
                SUM(stock),
                SUM(sold),
                SUM(price * stock),
                SUM(CASE WHEN stock <= ? AND stock > 0 THEN 1 ELSE 0 END),
                SUM(CASE WHEN stock <= 0 THEN 1 ELSE 0 END)
            FROM products
            """,
            (self.LOW_STOCK_LIMIT,),
        )
        row = cursor.fetchone()

        cursor.execute(
            """
            SELECT
                COUNT(id),
                SUM(stock),
                SUM(sold),
                SUM(price * stock),
                SUM(CASE WHEN stock <= ? AND stock > 0 THEN 1 ELSE 0 END),
                SUM(CASE WHEN stock <= 0 THEN 1 ELSE 0 END)
            FROM laptops
            """,
            (self.LOW_STOCK_LIMIT,),
        )
        laptop_row = cursor.fetchone()

        today = datetime.now().strftime("%Y-%m-%d")
        cursor.execute(
            "SELECT COALESCE(SUM(total_amount), 0), COALESCE(SUM(quantity), 0) "
            "FROM sales_log WHERE sale_date = ?",
            (today,),
        )
        today_row = cursor.fetchone()

        def total(a, b):
            return (a or 0) + (b or 0)

        # Simple profit estimate: today's revenue is tracked directly.
        # True profit needs a cost field, which this schema doesn't have yet;
        # exposing revenue honestly rather than a fabricated profit number
        # for now (see get_sales_over_time for trend data).
        return {
            "total_products": total(row[0], laptop_row[0]),
            "total_stock": total(row[1], laptop_row[1]),
            "total_sold": total(row[2], laptop_row[2]),
            "stock_value": total(row[3], laptop_row[3]),
            "low_stock": total(row[4], laptop_row[4]),
            "out_of_stock": total(row[5], laptop_row[5]),
            "today_revenue": today_row[0] if today_row else 0.0,
            "today_items_sold": today_row[1] if today_row else 0,
        }

    @Slot(int, result='QVariantList')
    def get_sales_over_time(self, days):
        """Daily totals for the last `days` days (including days with 0 sales)."""
        days = max(1, min(days, 365))
        cursor = self.conn.cursor()
        end_date = datetime.now().date()
        start_date = end_date - timedelta(days=days - 1)

        cursor.execute(
            '''
            SELECT sale_date, SUM(total_amount), SUM(quantity)
            FROM sales_log
            WHERE sale_date >= ?
            GROUP BY sale_date
            ''',
            (start_date.strftime("%Y-%m-%d"),),
        )
        by_date = {row[0]: (row[1], row[2]) for row in cursor.fetchall()}

        results = []
        current = start_date
        while current <= end_date:
            key = current.strftime("%Y-%m-%d")
            amount, qty = by_date.get(key, (0.0, 0))
            results.append({"date": key, "amount": amount or 0.0, "quantity": qty or 0})
            current += timedelta(days=1)
        return results

    @Slot(int, result='QVariantList')
    def get_best_sellers(self, limit):
        limit = max(1, min(limit, 50))
        cursor = self.conn.cursor()
        cursor.execute(
            '''
            SELECT product_name, SUM(quantity) as total_qty, SUM(total_amount) as total_amt
            FROM sales_log
            GROUP BY product_name
            ORDER BY total_qty DESC
            LIMIT ?
            ''',
            (limit,),
        )
        return [
            {"name": row[0], "quantity": row[1], "amount": row[2]}
            for row in cursor.fetchall()
        ]

    # ------------------------------------------------------------------
    # Backup / restore
    # ------------------------------------------------------------------
    @Slot(result='QVariantMap')
    def backup_database(self):
        """
        Create a timestamped zip in the backups folder containing store.db
        and the images folder. Commits pending changes first so the backup
        is consistent.

        The filename includes a short random suffix (not just a
        second-resolution timestamp) so that two backups taken within the
        same second - e.g. a normal backup immediately followed by the
        automatic safety backup inside restore_backup() - never collide and
        silently overwrite one another.
        """
        try:
            self.conn.commit()
            timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
            unique_suffix = uuid.uuid4().hex[:6]
            backup_name = f"backup_{timestamp}_{unique_suffix}.zip"
            backup_path = os.path.join(self.backups_dir, backup_name)

            with zipfile.ZipFile(backup_path, "w", zipfile.ZIP_DEFLATED) as zf:
                zf.write(self.db_path, arcname="store.db")
                for root, _dirs, files in os.walk(self.images_dir):
                    for fname in files:
                        full = os.path.join(root, fname)
                        rel = os.path.join("images", os.path.relpath(full, self.images_dir))
                        zf.write(full, arcname=rel)

            return {"success": True, "path": backup_path, "message": f"Backup saved: {backup_name}"}
        except OSError as error:
            return {"success": False, "path": "", "message": f"Backup failed: {error}"}

    @Slot(result='QVariantList')
    def list_backups(self):
        try:
            entries = []
            for fname in sorted(os.listdir(self.backups_dir), reverse=True):
                # Skip internal staging files (see restore_backup) that
                # might be left behind if the app crashed mid-restore.
                if fname.startswith("."):
                    continue
                if fname.endswith(".zip"):
                    full = os.path.join(self.backups_dir, fname)
                    entries.append({
                        "name": fname,
                        "path": full,
                        "size_kb": round(os.path.getsize(full) / 1024, 1),
                    })
            return entries
        except OSError:
            return []

    @Slot(str, result='QVariantMap')
    def restore_backup(self, backup_path):
        """
        Restore store.db and images/ from a previously created backup zip.
        The current database connection is closed and reopened afterward.
        A safety copy of the current state is made first, in case the
        restore needs to be undone or the zip is invalid.
        """
        path = backup_path
        if path.startswith("file:"):
            path = QUrl(path).toLocalFile()

        if not path or not os.path.isfile(path):
            return {"success": False, "message": "Backup file was not found."}

        # Copy the source backup to a private temp file first. This makes
        # restore immune to the source backup living inside backups_dir and
        # potentially being touched (renamed, cleaned up, or - previously -
        # collided with) by the safety backup we're about to take.
        staged_path = os.path.join(
            self.backups_dir, f".restore_staged_{uuid.uuid4().hex}.zip"
        )
        try:
            shutil.copyfile(path, staged_path)
        except OSError as error:
            return {"success": False, "message": f"Could not read backup file: {error}"}

        try:
            # Safety copy of current state before overwriting anything.
            # This reads self.db_path fresh, which is untouched so far, and
            # cannot collide with staged_path or the original backup_path.
            safety = self.backup_database()

            self.conn.close()

            with zipfile.ZipFile(staged_path, "r") as zf:
                names = zf.namelist()
                if "store.db" not in names:
                    # Reopen the connection we just closed before bailing out.
                    self.conn = sqlite3.connect(self.db_path, check_same_thread=False)
                    return {"success": False, "message": "This file is not a valid backup (missing store.db)."}

                zf.extract("store.db", path=self.app_data_dir)
                for name in names:
                    if name.startswith("images/") and not name.endswith("/"):
                        zf.extract(name, path=self.app_data_dir)

            self.conn = sqlite3.connect(self.db_path, check_same_thread=False)
            self.conn.execute("PRAGMA foreign_keys = ON")
            self.init_db()

            message = "Database restored successfully."
            if safety.get("success"):
                message += f" (previous state saved as {os.path.basename(safety['path'])})"
            return {"success": True, "message": message}
        except (OSError, zipfile.BadZipFile) as error:
            # Make sure we always leave a usable connection open, even on failure.
            try:
                self.conn.close()
            except Exception:
                pass
            self.conn = sqlite3.connect(self.db_path, check_same_thread=False)
            self.init_db()
            return {"success": False, "message": f"Restore failed: {error}"}
        finally:
            # The staged copy is only ever a temporary working file.
            try:
                if os.path.isfile(staged_path):
                    os.remove(staged_path)
            except OSError:
                pass

    @Slot(result=str)
    def get_app_data_dir(self):
        return self.app_data_dir
