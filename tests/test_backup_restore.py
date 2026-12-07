import os
import zipfile


def _add(manager, name, price, stock, sold=0):
    manager.add_product(name, price, stock, sold, "", "cat", "sup", "عدد", "", "", "")


class TestBackup:
    def test_backup_creates_zip_containing_db_and_images(self, manager, sample_image):
        _add(manager, "Widget", 10.0, 5)
        manager.import_image(sample_image)  # populate images_dir with something

        result = manager.backup_database()

        assert result["success"] is True
        assert os.path.isfile(result["path"])
        with zipfile.ZipFile(result["path"]) as zf:
            names = zf.namelist()
            assert "store.db" in names
            assert any(n.startswith("images/") for n in names)

    def test_list_backups_returns_created_backup(self, manager):
        manager.backup_database()

        backups = manager.list_backups()

        assert len(backups) == 1
        assert backups[0]["name"].startswith("backup_")
        assert backups[0]["name"].endswith(".zip")


class TestRestore:
    def test_restore_recovers_deleted_product(self, manager):
        _add(manager, "ToBeDeleted", 10.0, 5)
        backup = manager.backup_database()
        assert backup["success"] is True

        manager.conn.execute("DELETE FROM products")
        manager.conn.commit()
        assert manager.get_products() == []

        result = manager.restore_backup(backup["path"])

        assert result["success"] is True
        products = manager.get_products()
        assert len(products) == 1
        assert products[0]["name"] == "ToBeDeleted"

    def test_restore_missing_file_fails_gracefully(self, manager):
        result = manager.restore_backup("/no/such/backup.zip")

        assert result["success"] is False
        # Connection must still be usable after a failed restore.
        assert manager.get_products() == []

    def test_restore_invalid_zip_fails_gracefully_and_keeps_connection_usable(self, manager, temp_app_dir):
        bad_zip_path = os.path.join(temp_app_dir, "not_a_zip.zip")
        with open(bad_zip_path, "w") as f:
            f.write("this is not a zip file")

        result = manager.restore_backup(bad_zip_path)

        assert result["success"] is False
        # Manager must still work afterward (connection wasn't left broken).
        _add(manager, "StillWorks", 5.0, 1)
        assert len(manager.get_products()) == 1

    def test_restore_creates_safety_backup_before_overwriting(self, manager):
        _add(manager, "Original", 10.0, 5)
        backup1 = manager.backup_database()

        _add(manager, "AddedLater", 20.0, 3)
        backups_before = len(manager.list_backups())

        manager.restore_backup(backup1["path"])

        backups_after = len(manager.list_backups())
        # restore_backup takes its own safety snapshot first.
        assert backups_after == backups_before + 1
