import os
import sys
import tempfile
import shutil

import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from managers.product_manager import ProductManager


@pytest.fixture
def temp_app_dir():
    d = tempfile.mkdtemp(prefix="store_app_test_")
    yield d
    shutil.rmtree(d, ignore_errors=True)


@pytest.fixture
def manager(temp_app_dir):
    """A ProductManager pointed at an isolated temp directory."""
    # Point the one-time legacy migration at a file that doesn't exist, so a
    # store.db lying in the current working directory never leaks into tests.
    pm = ProductManager(app_data_dir=temp_app_dir, legacy_db_path=os.path.join(temp_app_dir, "no-legacy-store.db"))
    yield pm
    pm.conn.close()


@pytest.fixture
def sample_image(temp_app_dir):
    """A small real file to stand in for a user-picked product image."""
    src_dir = os.path.join(temp_app_dir, "_source_images")
    os.makedirs(src_dir, exist_ok=True)
    path = os.path.join(src_dir, "sample.png")
    # Minimal valid 1x1 PNG (doesn't need to be a real decodable image for
    # our purposes — ProductManager only copies bytes, it never decodes them).
    png_bytes = bytes.fromhex(
        "89504e470d0a1a0a0000000d494844520000000100000001080600000"
        "01f15c4890000000a49444154789c6360000002000155273de50000000049454e44ae426082"
    )
    with open(path, "wb") as f:
        f.write(png_bytes)
    return path
