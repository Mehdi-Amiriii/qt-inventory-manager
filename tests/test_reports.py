from datetime import datetime, timedelta


def _add(manager, name, price, stock, sold=0, item_type="cat"):
    manager.add_product(name, price, stock, sold, "", item_type, "sup", "عدد", "", "", "")


class TestStatistics:
    def test_empty_database_returns_zeros(self, manager):
        stats = manager.get_statistics()
        assert stats["total_products"] == 0
        assert stats["total_stock"] == 0
        assert stats["stock_value"] == 0.0
        assert stats["low_stock"] == 0
        assert stats["out_of_stock"] == 0

    def test_stock_value_is_price_times_stock(self, manager):
        _add(manager, "A", price=10.0, stock=5)
        _add(manager, "B", price=2.0, stock=50)

        stats = manager.get_statistics()

        assert stats["stock_value"] == 10.0 * 5 + 2.0 * 50

    def test_low_stock_and_out_of_stock_counted_separately(self, manager):
        _add(manager, "LowStock", stock=manager.LOW_STOCK_LIMIT, price=1.0)
        _add(manager, "OutOfStock", stock=0, price=1.0)
        _add(manager, "Healthy", stock=manager.LOW_STOCK_LIMIT + 10, price=1.0)

        stats = manager.get_statistics()

        assert stats["low_stock"] == 1
        assert stats["out_of_stock"] == 1
        assert stats["total_products"] == 3

    def test_today_revenue_reflects_only_todays_sales(self, manager):
        pid_source = _add(manager, "Sellable", price=10.0, stock=100)
        product_id = manager.get_products()[0]["id"]

        manager.sell_product(product_id, 4)

        stats = manager.get_statistics()
        assert stats["today_revenue"] == 40.0
        assert stats["today_items_sold"] == 4

    def test_statistics_combine_products_and_laptops(self, manager):
        _add(manager, "Cable", price=10.0, stock=5)  # stock value 50
        manager.add_laptop(
            "DELL", "7280", "i5", 8, 256, "SSD", "UHD 620", "12.5",
            True, True, "finger-sim-hdmi-bt", 42000000.0, 2, 0, "",
        )  # stock value 84,000,000

        stats = manager.get_statistics()

        assert stats["total_products"] == 2  # 1 product + 1 laptop model
        assert stats["total_stock"] == 5 + 2
        assert stats["stock_value"] == 50.0 + 84000000.0

    def test_statistics_counts_low_stock_laptops(self, manager):
        manager.add_laptop(
            "DELL", "7390", "i7", 8, 256, "SSD", "UHD 620", "13.3",
            True, False, "", 59000000.0, manager.LOW_STOCK_LIMIT, 0, "",
        )

        stats = manager.get_statistics()

        assert stats["low_stock"] == 1


class TestSalesOverTime:
    def test_returns_one_entry_per_day_including_zero_sales_days(self, manager):
        pid = manager.get_products()  # no products yet, that's fine

        results = manager.get_sales_over_time(7)

        assert len(results) == 7
        for day in results:
            assert day["amount"] == 0.0
            assert day["quantity"] == 0

    def test_includes_todays_sale_in_correct_bucket(self, manager):
        _add(manager, "Item", price=5.0, stock=100)
        product_id = manager.get_products()[0]["id"]
        manager.sell_product(product_id, 2)

        results = manager.get_sales_over_time(7)
        today_key = datetime.now().strftime("%Y-%m-%d")
        today_entry = next(d for d in results if d["date"] == today_key)

        assert today_entry["amount"] == 10.0
        assert today_entry["quantity"] == 2

    def test_days_is_clamped_to_reasonable_bounds(self, manager):
        assert len(manager.get_sales_over_time(0)) == 1  # clamped up to 1
        assert len(manager.get_sales_over_time(10000)) == 365  # clamped down to 365


class TestBestSellers:
    def test_orders_by_quantity_sold_descending(self, manager):
        _add(manager, "Popular", price=1.0, stock=1000)
        _add(manager, "Unpopular", price=1.0, stock=1000)
        products = {p["name"]: p["id"] for p in manager.get_products()}

        manager.sell_product(products["Popular"], 50)
        manager.sell_product(products["Unpopular"], 2)

        best = manager.get_best_sellers(10)

        assert best[0]["name"] == "Popular"
        assert best[0]["quantity"] == 50
        assert best[1]["name"] == "Unpopular"

    def test_limit_is_respected(self, manager):
        for i in range(5):
            _add(manager, f"Item{i}", price=1.0, stock=100)
        for p in manager.get_products():
            manager.sell_product(p["id"], 1)

        best = manager.get_best_sellers(2)

        assert len(best) == 2

    def test_empty_sales_returns_empty_list(self, manager):
        assert manager.get_best_sellers(10) == []
