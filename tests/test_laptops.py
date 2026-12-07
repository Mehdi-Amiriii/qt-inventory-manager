import csv
import os


def _add_laptop(manager, brand="DELL", model="7280", cpu="i5", ram_gb=8, storage_gb=256,
                 storage_type="SSD", vga="UHD 620", monitor_size="12.5",
                 has_touch=True, has_backlit_keyboard=True, other_features="finger-sim-hdmi-bt",
                 price=42000000.0, stock=5, sold=0, image_path=""):
    manager.add_laptop(
        brand, model, cpu, ram_gb, storage_gb, storage_type, vga, monitor_size,
        has_touch, has_backlit_keyboard, other_features, price, stock, sold, image_path,
    )


class TestLaptopCrud:
    def test_add_laptop_creates_retrievable_row(self, manager):
        _add_laptop(manager, brand="DELL", model="7280")

        laptops = manager.get_laptops()

        assert len(laptops) == 1
        assert laptops[0]["brand"] == "DELL"
        assert laptops[0]["model"] == "7280"
        assert laptops[0]["ram_gb"] == 8
        assert laptops[0]["storage_gb"] == 256

    def test_no_field_is_ever_none(self, manager):
        """A None value crossing into QML renders as 'undefined' in a Text
        binding (e.g. laptopRow.model.model) rather than a blank string,
        and can silently disable buttons bound to numeric comparisons
        (e.g. 'enabled: stock > 0' when stock is None). Every field must
        come back as a real, comparable value - never None - regardless
        of how sparsely the row was populated."""
        manager.add_laptop("", "OnlyModelSet", "", 0, 0, "", "", "", False, False, "", 1.0, 0, 0, "")

        laptop = manager.get_laptops()[0]

        for key, value in laptop.items():
            assert value is not None, f"field '{key}' was None"

    def test_boolean_fields_stored_and_read_back_correctly(self, manager):
        _add_laptop(manager, has_touch=False, has_backlit_keyboard=True)

        laptop = manager.get_laptops()[0]

        assert laptop["has_touch"] is False
        assert laptop["has_backlit_keyboard"] is True

    def test_update_laptop_changes_fields(self, manager):
        _add_laptop(manager, model="7280", price=42000000.0)
        laptop_id = manager.get_laptops()[0]["id"]

        manager.update_laptop(
            laptop_id, "DELL", "7280-updated", "i7", 16, 512, "SSD", "IRIS-XE",
            "13.3", True, True, "updated-features", 69000000.0, 3, 0, "",
        )

        laptop = manager.get_laptops()[0]
        assert laptop["model"] == "7280-updated"
        assert laptop["ram_gb"] == 16
        assert laptop["price"] == 69000000.0

    def test_delete_laptop_removes_row(self, manager):
        _add_laptop(manager)
        laptop_id = manager.get_laptops()[0]["id"]

        manager.delete_laptop(laptop_id)

        assert manager.get_laptops() == []

    def test_laptop_low_stock_and_out_of_stock_flags(self, manager):
        _add_laptop(manager, model="LowOne", stock=manager.LOW_STOCK_LIMIT)
        _add_laptop(manager, model="ZeroOne", stock=0)
        _add_laptop(manager, model="HealthyOne", stock=50)

        laptops = {l["model"]: l for l in manager.get_laptops()}
        assert laptops["LowOne"]["low_stock"] is True
        assert laptops["ZeroOne"]["out_of_stock"] is True
        assert laptops["HealthyOne"]["low_stock"] is False


class TestLaptopImages:
    def test_add_laptop_with_image_stores_managed_filename(self, manager, sample_image):
        _add_laptop(manager, image_path=sample_image)

        laptop = manager.get_laptops()[0]
        assert laptop["image_path"] != ""
        assert laptop["image_path"] != sample_image  # copied, not raw path


class TestSellLaptop:
    def test_successful_sale_reduces_stock_and_logs_sale(self, manager):
        _add_laptop(manager, brand="DELL", model="7280", price=42000000.0, stock=5)
        laptop_id = manager.get_laptops()[0]["id"]

        ok = manager.sell_laptop(laptop_id, 2)

        assert ok is True
        laptop = manager.get_laptops()[0]
        assert laptop["stock"] == 3
        assert laptop["sold"] == 2

        history = manager.get_sales_history()
        assert len(history) == 1
        assert history[0]["item_kind"] == "laptop"
        assert "DELL" in history[0]["name"]
        assert history[0]["amount"] == 84000000.0

    def test_selling_more_than_stock_fails(self, manager):
        _add_laptop(manager, stock=1)
        laptop_id = manager.get_laptops()[0]["id"]

        ok = manager.sell_laptop(laptop_id, 5)

        assert ok is False
        assert manager.get_laptops()[0]["stock"] == 1

    def test_selling_zero_quantity_fails(self, manager):
        _add_laptop(manager, stock=5)
        laptop_id = manager.get_laptops()[0]["id"]

        assert manager.sell_laptop(laptop_id, 0) is False

    def test_selling_nonexistent_laptop_fails(self, manager):
        assert manager.sell_laptop(99999, 1) is False

    def test_laptop_and_product_sales_both_appear_in_history_correctly_tagged(self, manager):
        manager.add_product("Cable", 10.0, 5, 0, "", "cat", "sup", "عدد", "", "", "")
        product_id = manager.get_products()[0]["id"]
        _add_laptop(manager, stock=5)
        laptop_id = manager.get_laptops()[0]["id"]

        manager.sell_product(product_id, 1)
        manager.sell_laptop(laptop_id, 1)

        history = manager.get_sales_history()
        kinds = {h["item_kind"] for h in history}
        assert kinds == {"product", "laptop"}


class TestGetLaptopsPage:
    def test_search_matches_brand_model_cpu_or_vga(self, manager):
        _add_laptop(manager, brand="DELL", model="7280", cpu="i5", vga="UHD 620")
        _add_laptop(manager, brand="HP", model="X360", cpu="i7", vga="IRIS-XE")

        by_brand = manager.get_laptops_page("DELL", "id", False, 0, 10)
        by_model = manager.get_laptops_page("X360", "id", False, 0, 10)
        by_cpu = manager.get_laptops_page("i7", "id", False, 0, 10)
        by_vga = manager.get_laptops_page("IRIS", "id", False, 0, 10)

        assert by_brand["total_count"] == 1
        assert by_model["total_count"] == 1
        assert by_cpu["total_count"] == 1
        assert by_vga["total_count"] == 1

    def test_pagination(self, manager):
        for i in range(15):
            _add_laptop(manager, model=f"Model{i:02d}")

        page0 = manager.get_laptops_page("", "id", False, 0, 10)
        page1 = manager.get_laptops_page("", "id", False, 1, 10)

        assert page0["total_count"] == 15
        assert len(page0["items"]) == 10
        assert len(page1["items"]) == 5

    def test_sort_by_price(self, manager):
        _add_laptop(manager, model="Cheap", price=10000000.0)
        _add_laptop(manager, model="Expensive", price=90000000.0)

        asc = manager.get_laptops_page("", "price", False, 0, 10)

        assert [l["model"] for l in asc["items"]] == ["Cheap", "Expensive"]


class TestLaptopCsvExportImport:
    def test_export_creates_file_with_expected_rows(self, manager):
        _add_laptop(manager, brand="DELL", model="7280")
        _add_laptop(manager, brand="HP", model="X360")

        ok = manager.export_laptops_to_csv()

        assert ok is True
        export_path = os.path.join(manager.app_data_dir, "laptops_export.csv")
        assert os.path.isfile(export_path)

        with open(export_path, encoding="utf-8-sig") as f:
            rows = list(csv.DictReader(f))
        assert len(rows) == 2
        models = {row["model"] for row in rows}
        assert models == {"7280", "X360"}

    def test_export_with_no_laptops_returns_false(self, manager):
        assert manager.export_laptops_to_csv() is False

    def test_import_round_trip_preserves_data(self, manager):
        _add_laptop(
            manager, brand="DELL", model="7280", cpu="i5", ram_gb=8,
            storage_gb=256, storage_type="SSD", vga="UHD 620",
            monitor_size="12.5", has_touch=True, has_backlit_keyboard=True,
            other_features="finger-sim-hdmi-bt", price=42000000.0, stock=5, sold=1,
        )
        manager.export_laptops_to_csv()
        export_path = os.path.join(manager.app_data_dir, "laptops_export.csv")

        manager.conn.execute("DELETE FROM laptops")
        manager.conn.commit()
        assert manager.get_laptops() == []

        result = manager.import_laptops_from_csv(export_path)

        assert result["success"] is True
        assert result["imported"] == 1
        laptop = manager.get_laptops()[0]
        assert laptop["brand"] == "DELL"
        assert laptop["model"] == "7280"
        assert laptop["ram_gb"] == 8
        assert laptop["has_touch"] is True
        assert laptop["has_backlit_keyboard"] is True
        assert laptop["price"] == 42000000.0

    def test_import_skips_rows_with_missing_model(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "bad.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price", "stock"])
            writer.writerow(["DELL", "", "40000000", "3"])  # missing model -> skipped
            writer.writerow(["HP", "Valid", "40000000", "3"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["imported"] == 1
        assert result["skipped"] == 1

    def test_import_skips_rows_with_invalid_numbers(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "bad_numbers.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price", "stock"])
            writer.writerow(["DELL", "Broken", "not-a-number", "3"])
            writer.writerow(["DELL", "Fine", "40000000", "3"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["imported"] == 1
        assert result["skipped"] == 1

    def test_import_accepts_comma_formatted_prices(self, manager, temp_app_dir):
        """Matches the real inventory sheet's price formatting (e.g.
        '42,000,000') - must not be truncated at the first comma."""
        csv_path = os.path.join(temp_app_dir, "commas.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price", "stock"])
            writer.writerow(["DELL", "7280", "42,000,000", "3"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["imported"] == 1
        assert manager.get_laptops()[0]["price"] == 42000000.0

    def test_import_updates_existing_brand_model_instead_of_duplicating(self, manager):
        _add_laptop(manager, brand="DELL", model="7280", price=40000000.0, stock=2)

        csv_path = os.path.join(manager.app_data_dir, "update.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price", "stock"])
            writer.writerow(["DELL", "7280", "45000000", "10"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["imported"] == 1
        laptops = manager.get_laptops()
        assert len(laptops) == 1  # updated, not duplicated
        assert laptops[0]["price"] == 45000000.0
        assert laptops[0]["stock"] == 10

    def test_import_brand_model_match_is_case_insensitive(self, manager):
        _add_laptop(manager, brand="DELL", model="7280", stock=2)

        csv_path = os.path.join(manager.app_data_dir, "case.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price", "stock"])
            writer.writerow(["dell", "7280", "50000000", "1"])

        manager.import_laptops_from_csv(csv_path)

        assert len(manager.get_laptops()) == 1

    def test_import_parses_touch_and_backlit_boolean_columns(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "bools.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price", "stock", "has_touch", "has_backlit_keyboard"])
            writer.writerow(["DELL", "TouchModel", "40000000", "1", "1", "0"])
            writer.writerow(["DELL", "PlainModel", "40000000", "1", "0", "1"])

        manager.import_laptops_from_csv(csv_path)

        laptops = {l["model"]: l for l in manager.get_laptops()}
        assert laptops["TouchModel"]["has_touch"] is True
        assert laptops["TouchModel"]["has_backlit_keyboard"] is False
        assert laptops["PlainModel"]["has_touch"] is False
        assert laptops["PlainModel"]["has_backlit_keyboard"] is True

    def test_import_missing_file_returns_failure(self, manager):
        result = manager.import_laptops_from_csv("/nonexistent/path/file.csv")
        assert result["success"] is False
        assert result["imported"] == 0

    def test_import_recognizes_persian_headers(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "persian.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["برند", "مدل", "قیمت", "موجودی", "رم", "حافظه"])
            writer.writerow(["DELL", "7280", "42000000", "5", "8", "256"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["success"] is True
        assert result["imported"] == 1
        laptop = manager.get_laptops()[0]
        assert laptop["brand"] == "DELL"
        assert laptop["ram_gb"] == 8
        assert laptop["storage_gb"] == 256

    def test_import_with_zero_recognized_headers_fails_with_helpful_message(self, manager, temp_app_dir):
        """If the CSV's headers don't match anything we know (e.g. a
        completely different naming scheme), the failure message must
        name the actual headers seen instead of a bare 'invalid rows'
        count with zero diagnostic value."""
        csv_path = os.path.join(temp_app_dir, "unrecognized.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["ColumnA", "ColumnB", "ColumnC"])
            writer.writerow(["x", "y", "z"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["success"] is False
        assert result["imported"] == 0
        assert "ColumnA" in result["message"]
        assert "ColumnB" in result["message"]

    def test_import_recognizes_ssd_column_as_storage(self, manager, temp_app_dir):
        """Matches a real inventory sheet that uses 'SSD' as the column
        name for storage capacity rather than 'storage_gb' or 'storage'."""
        csv_path = os.path.join(temp_app_dir, "ssd_header.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["BRAND", "MODEL", "PRICE", "SSD"])
            writer.writerow(["DELL", "7270", "42000000", "256"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["success"] is True
        assert manager.get_laptops()[0]["storage_gb"] == 256

    def test_import_recognizes_bl_key_column_as_backlit(self, manager, temp_app_dir):
        """Matches a real sheet using 'B.L KEY' as the backlit-keyboard column."""
        csv_path = os.path.join(temp_app_dir, "blkey_header.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["BRAND", "MODEL", "PRICE", "B.L KEY"])
            writer.writerow(["DELL", "7270", "42000000", "*"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["success"] is True
        assert manager.get_laptops()[0]["has_backlit_keyboard"] is True

    def test_import_recognizes_other_column_as_other_features(self, manager, temp_app_dir):
        csv_path = os.path.join(temp_app_dir, "other_header.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["BRAND", "MODEL", "PRICE", "OTHER"])
            writer.writerow(["DELL", "7270", "42000000", "finger-sim-hdmi-bt"])

        result = manager.import_laptops_from_csv(csv_path)

        assert result["success"] is True
        assert manager.get_laptops()[0]["other_features"] == "finger-sim-hdmi-bt"

    def test_skipped_rows_include_specific_reason_in_message(self, manager, temp_app_dir):
        """The message must explain *why* a row was skipped (missing
        model, missing price, invalid price, etc.) rather than only a
        bare count, since a bare count gives no way to fix the file."""
        csv_path = os.path.join(temp_app_dir, "mixed.csv")
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(["brand", "model", "price"])
            writer.writerow(["DELL", "", "42000000"])       # missing model
            writer.writerow(["DELL", "GoodModel", "abc"])   # invalid price
            writer.writerow(["DELL", "OtherModel", ""])     # missing price

        result = manager.import_laptops_from_csv(csv_path)

        assert result["skipped"] == 3
        assert "missing model" in result["message"]
        assert "GoodModel" in result["message"]
        assert "OtherModel" in result["message"]

