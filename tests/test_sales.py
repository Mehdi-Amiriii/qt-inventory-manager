import csv
import os

import pytest


def _add_basic_product(manager, name="Widget", price=10.0, stock=20, item_type="cat", supplier="sup", unit="عدد"):
    manager.add_product(name, price, stock, 0, "", item_type, supplier, unit, "", "", "")
    return manager.get_products()[0]["id"]


class TestSellProduct:
    def test_no_field_is_ever_none(self, manager):
        """Same guarantee as laptops: no product field should ever come
        back as None, since that renders as 'undefined' in QML text
        bindings and can silently break comparisons like 'stock > 0'."""
        manager.add_product("Sparse", 1.0, 0, 0, "", "", "", "", "", "", "")

        product = manager.get_products()[0]

        for key, value in product.items():
            assert value is not None, f"field '{key}' was None"

    def test_successful_sale_reduces_stock_and_increases_sold(self, manager):
        pid = _add_basic_product(manager, stock=20)

        ok = manager.sell_product(pid, 5)

        assert ok is True
        product = manager.get_products()[0]
        assert product["stock"] == 15
        assert product["sold"] == 5

    def test_selling_more_than_stock_fails_and_does_not_change_stock(self, manager):
        pid = _add_basic_product(manager, stock=3)

        ok = manager.sell_product(pid, 10)

        assert ok is False
        product = manager.get_products()[0]
        assert product["stock"] == 3
        assert product["sold"] == 0

    def test_selling_exact_remaining_stock_succeeds(self, manager):
        pid = _add_basic_product(manager, stock=5)

        ok = manager.sell_product(pid, 5)

        assert ok is True
        product = manager.get_products()[0]
        assert product["stock"] == 0
        assert product["out_of_stock"] is True

    def test_selling_zero_or_negative_quantity_fails(self, manager):
        pid = _add_basic_product(manager, stock=5)

        assert manager.sell_product(pid, 0) is False
        assert manager.sell_product(pid, -1) is False
        product = manager.get_products()[0]
        assert product["stock"] == 5

    def test_selling_nonexistent_product_fails(self, manager):
        assert manager.sell_product(9999, 1) is False

    def test_successful_sale_writes_sales_log_entry(self, manager):
        pid = _add_basic_product(manager, name="Gadget", price=25.5, stock=10)

        manager.sell_product(pid, 2)

        history = manager.get_sales_history()
        assert len(history) == 1
        entry = history[0]
        assert entry["name"] == "Gadget"
        assert entry["quantity"] == 2
        assert entry["unit_price"] == 25.5
        assert entry["amount"] == 51.0

    def test_multiple_sales_accumulate_in_today_report(self, manager):
        pid = _add_basic_product(manager, name="Thing", price=10.0, stock=50)

        manager.sell_product(pid, 3)
        manager.sell_product(pid, 4)

        report = manager.get_today_report()
        assert report["total_items"] == 7
        assert report["total_amount"] == 70.0
        assert len(report["lines"]) == 1
        assert report["lines"][0]["quantity"] == 7

    def test_reset_today_report_clears_only_today(self, manager):
        pid = _add_basic_product(manager, stock=50)
        manager.sell_product(pid, 3)

        manager.reset_today_report()

        report = manager.get_today_report()
        assert report["total_items"] == 0
        assert report["lines"] == []

    def test_low_stock_flag_reflects_threshold(self, manager):
        pid_low = _add_basic_product(manager, name="LowOne", stock=manager.LOW_STOCK_LIMIT)
        pid_ok = _add_basic_product(manager, name="OkOne", stock=manager.LOW_STOCK_LIMIT + 1)

        products = {p["name"]: p for p in manager.get_products()}
        assert products["LowOne"]["low_stock"] is True
        assert products["OkOne"]["low_stock"] is False


class TestExportTodaySales:
    def test_export_with_no_sales_today_returns_failure(self, manager):
        result = manager.export_today_sales_to_csv()

        assert result["success"] is False
        assert result["path"] == ""

    def test_export_creates_file_with_one_row_per_transaction(self, manager):
        pid = _add_basic_product(manager, name="Widget", price=10.0, stock=100)
        manager.sell_product(pid, 2)
        manager.sell_product(pid, 3)  # two separate sales, not pre-summed

        result = manager.export_today_sales_to_csv()

        assert result["success"] is True
        assert os.path.isfile(result["path"])

        with open(result["path"], encoding="utf-8-sig") as f:
            rows = list(csv.reader(f))

        # header + 2 transaction rows + 1 blank separator + 1 totals row
        data_rows = [r for r in rows[1:] if r and r[0] != "" or (r and r[1] == "جمع کل")]
        # Simpler: just check the two individual sale quantities appear as
        # separate rows rather than being merged into one summed row.
        quantities_in_file = [row[3] for row in rows[1:] if len(row) > 3 and row[3].isdigit()]
        assert "2" in quantities_in_file
        assert "3" in quantities_in_file

    def test_export_includes_totals_row(self, manager):
        pid = _add_basic_product(manager, name="Widget", price=10.0, stock=100)
        manager.sell_product(pid, 2)
        manager.sell_product(pid, 3)

        result = manager.export_today_sales_to_csv()

        with open(result["path"], encoding="utf-8-sig") as f:
            rows = list(csv.reader(f))

        totals_row = next(r for r in rows if len(r) > 1 and r[1] == "جمع کل")
        assert totals_row[3] == "5"  # total quantity: 2 + 3
        assert totals_row[5] == "50.0"  # total amount: 5 * 10.0

    def test_export_distinguishes_products_and_laptops(self, manager):
        pid = _add_basic_product(manager, name="Cable", price=10.0, stock=100)
        manager.add_laptop(
            "DELL", "7280", "i5", 8, 256, "SSD", "UHD 620", "12.5",
            True, True, "", 42000000.0, 5, 0, "",
        )
        laptop_id = manager.get_laptops()[0]["id"]

        manager.sell_product(pid, 1)
        manager.sell_laptop(laptop_id, 1)

        result = manager.export_today_sales_to_csv()

        with open(result["path"], encoding="utf-8-sig") as f:
            rows = list(csv.reader(f))

        kinds = {row[2] for row in rows[1:] if len(row) > 2 and row[2] in ("کالا", "لپ‌تاپ")}
        assert kinds == {"کالا", "لپ‌تاپ"}

    def test_export_only_includes_todays_sales_not_older_ones(self, manager):
        pid = _add_basic_product(manager, name="Widget", price=10.0, stock=100)
        manager.sell_product(pid, 1)

        # Backdate this sale to yesterday directly in the DB to simulate a
        # sale from a previous day still sitting in sales_log.
        manager.conn.execute(
            "UPDATE sales_log SET sale_date = '2020-01-01' WHERE product_name = 'Widget'"
        )
        manager.conn.commit()

        result = manager.export_today_sales_to_csv()

        # No sales remain dated today, so export should report failure.
        assert result["success"] is False

    def test_export_filename_includes_todays_date(self, manager):
        pid = _add_basic_product(manager, stock=10)
        manager.sell_product(pid, 1)

        result = manager.export_today_sales_to_csv()

        from datetime import datetime
        today = datetime.now().strftime("%Y-%m-%d")
        assert today in os.path.basename(result["path"])

    def test_repeated_export_same_day_overwrites_not_duplicates(self, manager, temp_app_dir):
        pid = _add_basic_product(manager, stock=10)
        manager.sell_product(pid, 1)

        result1 = manager.export_today_sales_to_csv()
        manager.sell_product(pid, 1)
        result2 = manager.export_today_sales_to_csv()

        assert result1["path"] == result2["path"]  # same file, not a new one
        with open(result2["path"], encoding="utf-8-sig") as f:
            rows = list(csv.reader(f))
        # Second export reflects both sales, proving it re-wrote the file
        # rather than appending to stale content.
        quantities = [row[3] for row in rows[1:] if len(row) > 3 and row[3] == "1"]
        assert len(quantities) == 2
