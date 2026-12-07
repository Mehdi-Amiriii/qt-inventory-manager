import csv
import os

from PySide6.QtCore import QUrl


def _add(manager, name, price, stock, sold=0, item_type="cat", supplier="sup", unit="عدد", sku="", size="", description=""):
    manager.add_product(name, price, stock, sold, "", item_type, supplier, unit, sku, size, description)


class TestCsvExportImport:
    def test_export_creates_file_with_expected_rows(self, manager):
        _add(manager, "Apple", 5.0, 10)
        _add(manager, "Banana", 2.5, 20)

        ok = manager.export_to_csv()

        assert ok is True
        export_path = os.path.join(manager.app_data_dir, "export.csv")
        assert os.path.isfile(export_path)

        with open(export_path, encoding="utf-8-sig") as f:
            rows = list(csv.DictReader(f))
        assert len(rows) == 2
        names = {row["name"] for row in rows}
        assert names == {"Apple", "Banana"}

    def test_export_with_no_products_returns_false(self, manager):
        assert manager.export_to_csv() is False

    def test_export_includes_new_columns(self, manager):
        _add(manager, "Widget", 10.0, 15, sku="w100", size="3 متر", description="notes here")

        manager.export_to_csv()
        export_path = os.path.join(manager.app_data_dir, "export.csv")

        with open(export_path, encoding="utf-8-sig") as f:
            rows = list(csv.DictReader(f))
        assert rows[0]["sku"] == "w100"
        assert rows[0]["size"] == "3 متر"
        assert rows[0]["description"] == "notes here"
        assert rows[0]["item_type"] == "cat"

    def test_import_round_trip_preserves_data(self, manager):
        _add(manager, "Widget", 10.0, 15, sold=3, item_type="Tools", supplier="Acme", unit="عدد", sku="w1")
        manager.export_to_csv()
        export_path = os.path.join(manager.app_data_dir, "export.csv")

        # Wipe and re-import to prove the round trip actually repopulates data.
        manager.conn.execute("DELETE FROM products")
        manager.conn.commit()
        assert manager.get_products() == []

        result = manager.import_products_from_csv(export_path)

        assert result["success"] is True
        assert result["imported"] == 1
        assert result["skipped"] == 0
        product = manager.get_products()[0]
        assert product["name"] == "Widget"
        assert product["price"] == 10.0
        assert product["stock"] == 15
        assert product["sold"] == 3
        assert product["item_type"] == "Tools"
        assert product["sku"] == "w1"

    def test_import_skips_rows_with_missing_name(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "bad.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "price", "stock", "sold"])
            writer.writerow(["", "10", "5", "0"])  # missing name and no item_type column -> skipped
            writer.writerow(["Valid", "10", "5", "0"])

        result = manager.import_products_from_csv(csv_path)

        assert result["success"] is True
        assert result["imported"] == 1
        assert result["skipped"] == 1

    def test_import_keeps_rows_with_blank_name_but_present_item_type(self, manager, temp_app_dir):
        """Matches the real inventory sheet: many rows have an item type
        (e.g. 'کابل hdmi') but no brand/name filled in. These must be
        imported (using item_type as the display name), not silently
        dropped just because the brand column is empty."""
        csv_path = os.path.join(temp_app_dir, "blank_brand.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "price", "stock", "sold", "item_type"])
            writer.writerow(["", "220000", "1", "0", "کابل hdmi"])
            writer.writerow(["", "320000", "1", "0", "کابل hdmi"])

        result = manager.import_products_from_csv(csv_path)

        assert result["success"] is True
        assert result["imported"] == 2
        assert result["skipped"] == 0
        products = manager.get_products()
        assert all(p["name"] == "کابل hdmi" for p in products)
        assert all(p["item_type"] == "کابل hdmi" for p in products)

    def test_import_skips_rows_with_no_name_and_no_item_type(self, manager, temp_app_dir):
        """A row with genuinely nothing to identify it by (no name column
        value AND no item_type column value) still can't be imported."""
        csv_path = os.path.join(temp_app_dir, "nothing.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "item_type", "price", "stock", "sold"])
            writer.writerow(["", "", "10", "5", "0"])
            writer.writerow(["Valid", "cat", "10", "5", "0"])

        result = manager.import_products_from_csv(csv_path)

        assert result["imported"] == 1
        assert result["skipped"] == 1

    def test_import_skips_rows_with_invalid_numbers(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "bad_numbers.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "price", "stock", "sold"])
            writer.writerow(["Broken", "not-a-number", "5", "0"])
            writer.writerow(["Negative", "-5", "5", "0"])
            writer.writerow(["Fine", "10", "5", "0"])

        result = manager.import_products_from_csv(csv_path)

        assert result["imported"] == 1
        assert result["skipped"] == 2

    def test_import_accepts_persian_digits_in_numeric_fields(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "persian.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "price", "stock", "sold"])
            writer.writerow(["PersianDigits", "۱۰", "۵", "۰"])  # ۱۰=10, ۵=5, ۰=0

        result = manager.import_products_from_csv(csv_path)

        assert result["imported"] == 1
        product = manager.get_products()[0]
        assert product["price"] == 10.0
        assert product["stock"] == 5

    def test_import_missing_file_returns_failure(self, manager):
        result = manager.import_products_from_csv("/nonexistent/path/file.csv")
        assert result["success"] is False
        assert result["imported"] == 0

    def test_import_updates_existing_sku_instead_of_duplicating(self, manager):
        _add(manager, "Original", 5.0, 10, sku="sku-1")

        csv_path = os.path.join(manager.app_data_dir, "update.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["sku", "name", "price", "stock", "sold"])
            writer.writerow(["sku-1", "Updated", "7", "20", "0"])

        result = manager.import_products_from_csv(csv_path)

        assert result["imported"] == 1
        products = manager.get_products()
        assert len(products) == 1  # updated, not duplicated
        assert products[0]["name"] == "Updated"
        assert products[0]["stock"] == 20
        assert products[0]["sku"] == "sku-1"

    def test_import_without_sku_always_inserts_new_row(self, manager):
        """Rows without a SKU can't be safely matched to an existing product,
        so re-importing the same no-SKU row twice creates two products."""
        csv_path = os.path.join(manager.app_data_dir, "no_sku.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "price", "stock", "sold"])
            writer.writerow(["NoSkuItem", "10", "5", "0"])

        manager.import_products_from_csv(csv_path)
        manager.import_products_from_csv(csv_path)

        products = manager.get_products()
        assert len(products) == 2

    def test_import_accepts_file_url(self, manager):
        _add(manager, "Widget", 10.0, 15)
        manager.export_to_csv()
        export_path = os.path.join(manager.app_data_dir, "export.csv")
        file_url = QUrl.fromLocalFile(export_path).toString()

        manager.conn.execute("DELETE FROM products")
        manager.conn.commit()

        result = manager.import_products_from_csv(file_url)

        assert result["success"] is True
        assert result["imported"] == 1

    def test_import_recognizes_persian_headers_from_original_sheet(self, manager, temp_app_dir):
        """A CSV saved with the original Excel sheet's Persian headers
        (نام, قیمت, موجودی, جنس, کد, اندازه, توضیحات) should import
        without the user needing to rename any columns first."""
        csv_path = os.path.join(temp_app_dir, "persian_headers.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["نام", "قیمت", "موجودی", "جنس", "کد", "اندازه", "توضیحات"])
            writer.writerow(["LENOVO", "480000", "10", "کابل hdmi", "ot89c", "3 متر", "یادداشت"])

        result = manager.import_products_from_csv(csv_path)

        assert result["success"] is True
        assert result["imported"] == 1
        product = manager.get_products()[0]
        assert product["name"] == "LENOVO"
        assert product["price"] == 480000.0
        assert product["stock"] == 10
        assert product["item_type"] == "کابل hdmi"
        assert product["sku"] == "ot89c"
        assert product["size"] == "3 متر"
        assert product["description"] == "یادداشت"

    def test_import_matches_headers_case_insensitively(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "mixed_case.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["NAME", "Price", "STOCK"])
            writer.writerow(["CaseTest", "10", "5"])

        result = manager.import_products_from_csv(csv_path)

        assert result["imported"] == 1
        assert manager.get_products()[0]["name"] == "CaseTest"

    def test_import_with_zero_recognized_headers_fails_with_helpful_message(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "unrecognized.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["ColumnA", "ColumnB"])
            writer.writerow(["x", "y"])

        result = manager.import_products_from_csv(csv_path)

        assert result["success"] is False
        assert result["imported"] == 0
        assert "ColumnA" in result["message"]

    def test_skipped_rows_include_specific_reason_in_message(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "mixed.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["name", "price"])
            writer.writerow(["GoodName", "abc"])   # invalid price
            writer.writerow(["OtherName", ""])     # missing price

        result = manager.import_products_from_csv(csv_path)

        assert result["skipped"] == 2
        assert "GoodName" in result["message"]
        assert "OtherName" in result["message"]
