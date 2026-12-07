def _add(manager, name, price, stock, sold=0, item_type="cat", sku=""):
    manager.add_product(name, price, stock, sold, "", item_type, "sup", "عدد", sku, "", "")


class TestGetProductsPage:
    def test_pagination_returns_correct_slice_and_total(self, manager):
        for i in range(25):
            _add(manager, f"Product{i:02d}", price=1.0, stock=10)

        page0 = manager.get_products_page("", "id", False, "", 0, 10)
        page1 = manager.get_products_page("", "id", False, "", 1, 10)
        page2 = manager.get_products_page("", "id", False, "", 2, 10)

        assert page0["total_count"] == 25
        assert len(page0["items"]) == 10
        assert len(page1["items"]) == 10
        assert len(page2["items"]) == 5
        # No overlap between pages.
        ids0 = {p["id"] for p in page0["items"]}
        ids1 = {p["id"] for p in page1["items"]}
        assert ids0.isdisjoint(ids1)

    def test_sort_ascending_and_descending(self, manager):
        _add(manager, "Zeta", price=30.0, stock=10)
        _add(manager, "Alpha", price=10.0, stock=10)
        _add(manager, "Mid", price=20.0, stock=10)

        asc = manager.get_products_page("", "price", False, "", 0, 10)
        desc = manager.get_products_page("", "price", True, "", 0, 10)

        assert [p["name"] for p in asc["items"]] == ["Alpha", "Mid", "Zeta"]
        assert [p["name"] for p in desc["items"]] == ["Zeta", "Mid", "Alpha"]

    def test_unknown_sort_column_falls_back_to_id_safely(self, manager):
        _add(manager, "A", price=1.0, stock=1)

        # Malicious/garbage sort column should not raise or inject SQL.
        result = manager.get_products_page("", "price; DROP TABLE products; --", False, "", 0, 10)

        assert result["total_count"] == 1  # table still exists and has data

    def test_filter_low_stock_excludes_out_of_stock_and_healthy(self, manager):
        _add(manager, "Healthy", stock=50, price=1.0)
        _add(manager, "Low", stock=manager.LOW_STOCK_LIMIT, price=1.0)
        _add(manager, "Zero", stock=0, price=1.0)

        result = manager.get_products_page("", "id", False, "low_stock", 0, 10)

        names = {p["name"] for p in result["items"]}
        assert names == {"Low"}

    def test_filter_out_of_stock(self, manager):
        _add(manager, "Healthy", stock=50, price=1.0)
        _add(manager, "Zero", stock=0, price=1.0)

        result = manager.get_products_page("", "id", False, "out_of_stock", 0, 10)

        names = {p["name"] for p in result["items"]}
        assert names == {"Zero"}

    def test_filter_best_selling_sorts_by_sold_by_default(self, manager):
        _add(manager, "SoldALot", stock=100, sold=40, price=1.0)
        _add(manager, "SoldLittle", stock=100, sold=2, price=1.0)

        result = manager.get_products_page("", "", False, "best_selling", 0, 10)

        assert result["items"][0]["name"] == "SoldALot"

    def test_search_filters_by_name_item_type_supplier_or_sku(self, manager):
        manager.add_product("Widget", 1.0, 10, 0, "", "Hardware", "Acme Co", "عدد", "sku-w1", "", "")
        manager.add_product("Gadget", 1.0, 10, 0, "", "Electronics", "Other", "عدد", "sku-g1", "", "")

        by_name = manager.get_products_page("Widget", "id", False, "", 0, 10)
        by_item_type = manager.get_products_page("Hardware", "id", False, "", 0, 10)
        by_supplier = manager.get_products_page("Acme", "id", False, "", 0, 10)
        by_sku = manager.get_products_page("sku-g1", "id", False, "", 0, 10)

        assert by_name["total_count"] == 1
        assert by_item_type["total_count"] == 1
        assert by_supplier["total_count"] == 1
        assert by_sku["total_count"] == 1
        assert by_sku["items"][0]["name"] == "Gadget"

    def test_page_size_and_page_are_clamped_to_valid_minimums(self, manager):
        _add(manager, "A", price=1.0, stock=1)

        result = manager.get_products_page("", "id", False, "", -5, 0)

        assert result["page"] == 0
        assert result["page_size"] == 1  # clamped up from 0

    def test_sort_by_sku(self, manager):
        _add(manager, "First", price=1.0, stock=1, sku="zzz")
        _add(manager, "Second", price=1.0, stock=1, sku="aaa")

        result = manager.get_products_page("", "sku", False, "", 0, 10)

        assert [p["name"] for p in result["items"]] == ["Second", "First"]

    def test_duplicate_sku_is_rejected_by_unique_index(self, manager):
        import sqlite3
        _add(manager, "First", price=1.0, stock=1, sku="dup-sku")

        try:
            manager.add_product("Second", 1.0, 1, 0, "", "cat", "sup", "عدد", "dup-sku", "", "")
            duplicate_raised = False
        except sqlite3.IntegrityError:
            duplicate_raised = True

        assert duplicate_raised is True

    def test_multiple_products_without_sku_are_all_allowed(self, manager):
        """The unique index on sku is partial (WHERE sku IS NOT NULL AND
        sku != ''), so many products can share a blank/absent sku."""
        _add(manager, "First", price=1.0, stock=1, sku="")
        _add(manager, "Second", price=1.0, stock=1, sku="")

        assert len(manager.get_products()) == 2
