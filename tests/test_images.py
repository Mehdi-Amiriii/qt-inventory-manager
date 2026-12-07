import os

from PySide6.QtCore import QUrl


class TestImportImage:
    def test_import_copies_file_into_images_dir(self, manager, sample_image):
        new_name = manager.import_image(sample_image)

        assert new_name != ""
        assert os.path.isfile(os.path.join(manager.images_dir, new_name))
        # Original file must be untouched (copy, not move).
        assert os.path.isfile(sample_image)

    def test_import_generates_unique_names_for_same_source(self, manager, sample_image):
        name1 = manager.import_image(sample_image)
        name2 = manager.import_image(sample_image)

        assert name1 != name2  # each import call creates its own copy

    def test_import_accepts_file_url(self, manager, sample_image):
        file_url = QUrl.fromLocalFile(sample_image).toString()

        new_name = manager.import_image(file_url)

        assert new_name != ""
        assert os.path.isfile(os.path.join(manager.images_dir, new_name))

    def test_import_empty_path_returns_empty_string(self, manager):
        assert manager.import_image("") == ""

    def test_import_nonexistent_path_returns_empty_string(self, manager):
        assert manager.import_image("/no/such/file.png") == ""

    def test_reimporting_already_managed_file_does_not_duplicate(self, manager, sample_image):
        first_name = manager.import_image(sample_image)
        managed_path = os.path.join(manager.images_dir, first_name)

        second_name = manager.import_image(managed_path)

        assert second_name == first_name


class TestImageUrl:
    def test_resolves_managed_filename_to_file_url(self, manager, sample_image):
        stored_name = manager.import_image(sample_image)

        url = manager.image_url(stored_name)

        assert url.startswith("file://")
        assert stored_name in url

    def test_resolves_legacy_absolute_path(self, manager, sample_image):
        # Simulates a product saved before image management existed, where
        # the DB stored a raw absolute path rather than a managed filename.
        url = manager.image_url(sample_image)

        assert url.startswith("file://")

    def test_missing_file_returns_empty_string(self, manager):
        assert manager.image_url("does_not_exist.png") == ""

    def test_empty_input_returns_empty_string(self, manager):
        assert manager.image_url("") == ""


class TestAddUpdateProductImageIntegration:
    def test_add_product_stores_managed_filename_not_absolute_path(self, manager, sample_image):
        manager.add_product("Product", 10.0, 5, 0, sample_image, "cat", "sup", "عدد", "", "", "")

        product = manager.get_products()[0]
        # Should be a bare filename, not the original absolute path.
        assert product["image_path"] != sample_image
        assert os.sep not in product["image_path"] or product["image_path"] == ""
        assert os.path.isfile(os.path.join(manager.images_dir, product["image_path"]))

    def test_add_product_with_no_image_leaves_image_path_empty(self, manager):
        manager.add_product("Product", 10.0, 5, 0, "", "cat", "sup", "عدد", "", "", "")

        product = manager.get_products()[0]
        assert product["image_path"] == ""

    def test_update_product_replaces_image(self, manager, sample_image, temp_app_dir):
        manager.add_product("Product", 10.0, 5, 0, "", "cat", "sup", "عدد", "", "", "")
        pid = manager.get_products()[0]["id"]

        manager.update_product(pid, "Product", 10.0, 5, 0, sample_image, "cat", "sup", "عدد", "", "", "")

        product = manager.get_products()[0]
        assert product["image_path"] != ""
        assert os.path.isfile(os.path.join(manager.images_dir, product["image_path"]))
