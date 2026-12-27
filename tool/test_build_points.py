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


if __name__ == '__main__':
    unittest.main()
