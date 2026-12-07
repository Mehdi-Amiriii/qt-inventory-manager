import os
import sqlite3

from managers.product_manager import ProductManager


def _make_legacy_db(path, with_image_path=None):
    """Create a minimal old-style store.db, matching the pre-migration schema."""
    conn = sqlite3.connect(path)
    conn.execute('''
        CREATE TABLE products (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            price REAL NOT NULL,
            stock INTEGER NOT NULL,
            sold INTEGER NOT NULL,
            image_path TEXT
        )
    ''')
    conn.execute(
        "INSERT INTO products (name, price, stock, sold, image_path) VALUES (?, ?, ?, ?, ?)",
        ("LegacyProduct", 12.5, 8, 2, with_image_path or ""),
    )
    conn.commit()
    conn.close()


class TestLegacyMigration:
    def test_migrates_products_from_legacy_db(self, temp_app_dir):
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")
        _make_legacy_db(legacy_db)

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        pm = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)

        products = pm.get_products()
        assert len(products) == 1
        assert products[0]["name"] == "LegacyProduct"
        assert products[0]["price"] == 12.5
        pm.conn.close()

    def test_does_not_migrate_if_app_data_db_already_exists(self, temp_app_dir):
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")
        _make_legacy_db(legacy_db)

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        # First launch: creates a fresh (non-legacy) DB by using a legacy
        # path that doesn't exist, simulating "already migrated / fresh install".
        pm1 = ProductManager(app_data_dir=new_app_dir, legacy_db_path="/no/such/legacy.db")
        pm1.add_product("FreshProduct", 1.0, 1, 0, "", "cat", "sup", "u", "", "", "")
        pm1.conn.close()

        # Second launch: now a legacy db does exist, but the app-data DB is
        # already there too, so migration must NOT overwrite it.
        pm2 = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)
        products = pm2.get_products()
        assert len(products) == 1
        assert products[0]["name"] == "FreshProduct"  # not overwritten by legacy data
        pm2.conn.close()

    def test_missing_legacy_db_results_in_empty_fresh_database(self, temp_app_dir):
        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        pm = ProductManager(app_data_dir=new_app_dir, legacy_db_path="/no/such/legacy.db")

        assert pm.get_products() == []
        pm.conn.close()

    def test_migrated_absolute_image_path_is_converted_to_managed_image(self, temp_app_dir, sample_image):
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")
        _make_legacy_db(legacy_db, with_image_path=sample_image)

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        pm = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)

        product = pm.get_products()[0]
        # Should now be a bare managed filename, not the original absolute path.
        assert product["image_path"] != sample_image
        assert product["image_path"] != ""
        assert os.path.isfile(os.path.join(pm.images_dir, product["image_path"]))
        pm.conn.close()

    def test_migrated_missing_image_file_leaves_product_usable(self, temp_app_dir):
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")
        # Image path points to a file that no longer exists on disk.
        _make_legacy_db(legacy_db, with_image_path="/no/such/old_image.png")

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        pm = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)

        # Migration shouldn't crash; the product should still exist, just
        # without a resolvable image.
        products = pm.get_products()
        assert len(products) == 1
        assert pm.image_url(products[0]["image_path"]) == ""
        pm.conn.close()

    def test_migrated_db_gets_new_columns_added(self, temp_app_dir):
        """After migration, init_db()'s additive migrations must still run
        so category/supplier/unit exist even though the legacy schema
        didn't have them."""
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")
        _make_legacy_db(legacy_db)

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        pm = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)

        product = pm.get_products()[0]
        assert "item_type" in product
        assert "supplier" in product
        assert "unit" in product
        assert product["item_type"]  # got the default, not blank/missing
        pm.conn.close()

    def test_existing_category_column_is_renamed_to_item_type(self, temp_app_dir):
        """Users of the previous schema version (which had a 'category'
        column instead of 'item_type') must have their data preserved
        under the new column name, not silently reset to the default."""
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")

        conn = sqlite3.connect(legacy_db)
        conn.execute('''
            CREATE TABLE products (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                price REAL NOT NULL,
                stock INTEGER NOT NULL,
                sold INTEGER NOT NULL,
                image_path TEXT,
                category TEXT NOT NULL DEFAULT 'عمومی',
                supplier TEXT NOT NULL DEFAULT '',
                unit TEXT NOT NULL DEFAULT 'عدد'
            )
        ''')
        conn.execute(
            "INSERT INTO products (name, price, stock, sold, image_path, category, supplier, unit) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            ("OldCategoryProduct", 20.0, 3, 1, "", "کابل hdmi", "ACME", "متر"),
        )
        conn.commit()
        conn.close()

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")
        pm = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)

        product = pm.get_products()[0]
        assert product["name"] == "OldCategoryProduct"
        # The value that used to live under "category" must now be readable
        # under "item_type" - preserved, not reset to the default.
        assert product["item_type"] == "کابل hdmi"
        assert product["supplier"] == "ACME"
        pm.conn.close()

    def test_migration_is_safe_to_construct_repeatedly(self, temp_app_dir):
        """Simulates the app being launched multiple times; migration must
        only ever happen once and never re-copy or duplicate data."""
        legacy_dir = os.path.join(temp_app_dir, "legacy_cwd")
        os.makedirs(legacy_dir)
        legacy_db = os.path.join(legacy_dir, "store.db")
        _make_legacy_db(legacy_db)

        new_app_dir = os.path.join(temp_app_dir, "new_app_data")

        pm1 = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)
        pm1.conn.close()

        pm2 = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)
        pm3 = ProductManager(app_data_dir=new_app_dir, legacy_db_path=legacy_db)

        assert len(pm2.get_products()) == 1
        assert len(pm3.get_products()) == 1
        pm2.conn.close()
        pm3.conn.close()
