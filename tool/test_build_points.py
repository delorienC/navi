import unittest

import build_points as b


class Points(unittest.TestCase):
    def test_kinds(self):
        for tags, want in [
            ({'highway': 'traffic_signals'}, 0),
            ({'highway': 'crossing', 'crossing': 'traffic_signals'}, 0),
            ({'highway': 'crossing', 'crossing:signals': 'yes', 'crossing:markings': 'zebra'}, 0),
            ({'highway': 'crossing', 'crossing:signals': 'no', 'crossing:markings': 'zebra'}, 1),
            ({'highway': 'crossing', 'crossing': 'uncontrolled'}, None),
            ({'railway': 'level_crossing'}, 2),
        ]:
            self.assertEqual(b.kind_of(tags), want, tags)

    def test_approach(self):
        way = [10, 11, 12]
        for i, tag, oneway, want in [
            (1, 'forward', None, (10, 11)),
            (1, 'backward', None, (12, 11)),
            (0, 'forward', None, (10, 11)),  # the way begins at the light
            (0, 'backward', None, (11, 10)),
            (1, None, None, None),
            (1, 'both', 'yes', None),
            (1, None, 'yes', (10, 11)),  # nobody drives there the other way
            (1, None, '-1', (12, 11)),
        ]:
            self.assertEqual(b.approach(way, i, tag, oneway), want, (i, tag, oneway))

    def test_common(self):
        self.assertAlmostEqual(b.common([350, 10]) % 360, 0, places=6)
        for none in ([], [0, None], [0, 180], [0, 90]):
            self.assertIsNone(b.common(none), none)

    def test_direction_in_the_kind(self):
        for kind, towards, want in [(0, None, 0), (0, 0, 3), (0, 92, 6), (0, 350, 3), (0, 330, 14), (1, 90, 1)]:
            self.assertEqual(b.with_direction(kind, towards), want, (kind, towards))

    def test_bearing(self):
        self.assertAlmostEqual(b.bearing((50, 10), (50.001, 10)), 0)
        self.assertAlmostEqual(b.bearing((50, 10), (50, 9.999)), 270)

    def test_a_light_at_the_edge_of_two_states_keeps_its_direction(self):
        light = (1, 7, 5000123, 1000456)
        alone = b.encode([light])
        self.assertEqual(alone[:8], b'NAVIPNT2')
        self.assertEqual(b.encode([light, (1, 0, 5000123, 1000456)]), alone)


if __name__ == '__main__':
    unittest.main()
