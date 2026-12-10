"""Area ancestry generation checks use small original fixtures, without CSV downloads."""
from pathlib import Path
import runpy
import unittest
from unittest.mock import patch


class TerritoryAncestryTests(unittest.TestCase):
    def setUp(self):
        self.tool = runpy.run_path(str(Path(__file__).resolve().parents[1] / "tools/widgets/location/generate-territories.py"))
        self.entries = {1416: (36, 0, "classification", "contested")}

    def area(self, area_id, parent=0, mask=0, flags=0, world=0):
        return dict(ID=str(area_id), ParentAreaID=str(parent), FactionGroupMask=str(mask),
                    Flags_0=str(flags), ContinentID=str(world))

    def generate(self, rows):
        function = self.tool["subareas"]
        with patch.dict(function.__globals__, rows=lambda *_: rows):
            return function({"AreaTable": Path("unused")}, self.entries)

    def test_descendants_inherit_verified_parents_and_keep_local_overrides(self):
        rows = [self.area(36), self.area(279, 36, mask=2), self.area(17824, 279, flags=0x800),
                self.area(277, 36), self.area(500, 999), self.area(600)]
        result = self.generate(rows)[1416]
        self.assertIn((279, 36, "owner", "Alliance"), result)
        self.assertIn((17824, 279, "classification", "sanctuary"), result)
        self.assertIn((277, 36, "classification", "contested"), result)
        self.assertEqual(len(result), 3)  # An unverified root cannot establish territory.
        self.assertEqual(self.generate(rows), self.generate(list(reversed(rows))))

    def test_explicit_pvp_flags_precede_faction_ownership(self):
        override = self.tool["area_override"]
        for flags, expected in ((0x800, "sanctuary"), (0x80, "arena"), (0x40000, "contested")):
            self.assertEqual(override(self.area(279, 36, mask=2, flags=flags)), ("classification", expected))
        self.assertIsNone(override(self.area(279, 36, mask=6)))

    def test_cycles_and_cross_world_ancestry_are_rejected(self):
        with self.assertRaisesRegex(ValueError, "Cyclic"):
            self.generate([self.area(36), self.area(279, 280), self.area(280, 279)])
        with self.assertRaisesRegex(ValueError, "world mismatch"):
            self.generate([self.area(36), self.area(279, 36, world=1)])


if __name__ == "__main__":
    unittest.main()
