"""Unit tests for the meu-console store tooling (stdlib unittest)."""

import copy
import importlib.util
import os
import struct
import sys
import unittest

STORE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, STORE_DIR)
import shortcuts_vdf as vdf  # noqa: E402


def _load(name, filename):
    spec = importlib.util.spec_from_file_location(name, os.path.join(STORE_DIR, filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


catalog = _load("mc_generate_catalog", "generate-catalog.py")
installer = _load("mc_install_store", "install-store.py")


def make_entry(appname, exe, appid, tags=None, startdir="/x/"):
    return [
        [vdf.STR, b"appname", appname.encode()],
        [vdf.INT, b"appid", appid],
        [vdf.STR, b"exe", exe.encode()],
        [vdf.STR, b"StartDir", startdir.encode()],
        [vdf.STR, b"icon", b""],
        [vdf.STR, b"LaunchOptions", b""],
        [vdf.INT, b"IsHidden", 0],
        [vdf.INT, b"LastPlayTime", 0],
        [vdf.MAP, b"tags", [[vdf.STR, b"0", t.encode()] for t in (tags or [])]],
    ]


def make_root(entries):
    smap = [[vdf.MAP, str(i).encode(), e] for i, e in enumerate(entries)]
    return [[vdf.MAP, b"shortcuts", smap]]


class VdfEncodingTests(unittest.TestCase):
    def test_string_field_bytes(self):
        self.assertEqual(vdf.dump([[vdf.STR, b"k", b"v"]]), b"\x01k\x00v\x00\x08")

    def test_int_field_bytes(self):
        self.assertEqual(
            vdf.dump([[vdf.INT, b"n", 5]]), b"\x02n\x00" + struct.pack("<i", 5) + b"\x08"
        )

    def test_nested_map_bytes(self):
        root = [[vdf.MAP, b"m", [[vdf.STR, b"a", b"b"]]]]
        self.assertEqual(vdf.dump(root), b"\x00m\x00\x01a\x00b\x00\x08\x08")

    def test_load_is_inverse_of_dump(self):
        root = make_root([make_entry("Netflix", '"/x/netflix.sh"', -1001, ["Streaming"])])
        raw = vdf.dump(root)
        self.assertEqual(vdf.load(raw), root)
        self.assertEqual(vdf.dump(vdf.load(raw)), raw)


class AppIdTests(unittest.TestCase):
    def test_ids_are_deterministic_and_high_bit_set(self):
        signed, unsigned = vdf.shortcut_ids('"/x/launcher.sh"', "meu-console")
        self.assertEqual(vdf.shortcut_ids('"/x/launcher.sh"', "meu-console"), (signed, unsigned))
        self.assertTrue(unsigned & 0x80000000)
        self.assertLess(signed, 0)
        self.assertEqual(unsigned, signed + 0x100000000)

    def test_run_game_id_formula(self):
        self.assertEqual(vdf.run_game_id(3931504848), (3931504848 << 32) | 0x02000000)


class CatalogTests(unittest.TestCase):
    def setUp(self):
        self.root = make_root([
            make_entry("Netflix", '"/x/netflix.sh"', -1001, ["Streaming"]),
            make_entry("Emulators", '"/x/es.sh"', -2002, ["Apps"]),
            make_entry("meu-console", '"/x/meu-console.sh"', -3003, []),
        ])

    def test_excludes_meu_console(self):
        names = [i["name"] for i in catalog.build_catalog(self.root)["items"]]
        self.assertIn("Netflix", names)
        self.assertNotIn("meu-console", names)

    def test_maps_color_category_and_rungameid(self):
        items = {i["name"]: i for i in catalog.build_catalog(self.root)["items"]}
        self.assertEqual(items["Netflix"]["color"], "#e50914")
        self.assertEqual(items["Netflix"]["cat"], "streaming")
        self.assertEqual(items["Emulators"]["cat"], "jogos")
        self.assertEqual(items["Netflix"]["rungameid"],
                         str(vdf.run_game_id(-1001 & 0xFFFFFFFF)))

    def test_render_js_assigns_global(self):
        js = catalog.render_js(catalog.build_catalog(self.root))
        self.assertTrue(js.startswith("window.MEU_CONSOLE_CATALOG = "))


class EnsureEntryTests(unittest.TestCase):
    def setUp(self):
        self.root = make_root([
            make_entry("Netflix", '"/x/netflix.sh"', -363462448, ["Streaming"]),
        ])

    def test_add_creates_entry_with_fields(self):
        entry, created = installer._ensure_entry(
            self.root, '"/l/meu-console.sh"', "/l/", "/i/icon.png", -111)
        self.assertTrue(created)
        self.assertEqual(vdf.get_field(entry, b"appname"), b"meu-console")
        self.assertEqual(vdf.get_field(entry, b"exe"), b'"/l/meu-console.sh"')
        self.assertEqual(vdf.get_field(entry, b"appid"), -111)
        self.assertEqual(vdf.get_field(entry, b"tags"), [])

    def test_second_call_updates_not_duplicates(self):
        installer._ensure_entry(self.root, '"/l/meu-console.sh"', "/l/", "/i/icon.png", -111)
        installer._ensure_entry(self.root, '"/l/meu-console.sh"', "/l/", "/i/icon.png", -222)
        found = [e for _k, e in vdf.entries(self.root)
                 if vdf.get_field(e, b"appname") == b"meu-console"]
        self.assertEqual(len(found), 1)
        self.assertEqual(vdf.get_field(found[0], b"appid"), -222)

    def test_added_entry_survives_round_trip(self):
        installer._ensure_entry(self.root, '"/l/meu-console.sh"', "/l/", "/i/icon.png", -111)
        raw = vdf.dump(self.root)
        self.assertEqual(vdf.load(raw), self.root)
        self.assertEqual(copy.deepcopy(self.root), vdf.load(vdf.dump(self.root)))


if __name__ == "__main__":
    unittest.main()
