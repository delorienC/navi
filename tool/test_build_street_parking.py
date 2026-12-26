import struct
import tempfile
import unittest

import build_street_parking as b
from build_parking import FREE, PAID, UNKNOWN


class StreetParking(unittest.TestCase):
    def test_which(self):
        r = {'highway': 'residential', 'name': 'Hafenstraße'}
        for tags, want in [
            ({'parking:left': 'no', 'parking:right': 'street_side'}, UNKNOWN),
            ({'parking:both': 'lane', 'parking:both:fee': 'yes'}, PAID),
            ({'parking:both': 'lane', 'parking:both:fee': 'yes', 'parking:left:fee': 'no'}, FREE),
            ({'parking:lane:both': 'parallel'}, UNKNOWN),
            ({'parking:both': 'no'}, None),
            ({'parking:both': 'separate'}, UNKNOWN),
            ({'parking:both': 'lane', 'parking:both:access': 'residents'}, None),
            ({'parking:right': 'lane', 'parking:right:restriction': 'no_stopping'}, None),
            ({'parking:both': 'lane', 'access': 'private'}, None),
            ({'parking:both': 'lane', 'highway': 'service'}, None),
        ]:
            got = b.street({**r, **tags})
            self.assertEqual(got and got[0], want, tags)
        self.assertEqual(b.street({**r, 'parking:both': 'lane', 'oneway': 'yes', 'parking:both:maxstay': '2 h'}),
                         (UNKNOWN, 8, 'Hafenstraße', True))

    def test_cut(self):
        a = (5010000, 860000)
        self.assertEqual(b.cut([a, (5010090, 860000)]), [(a, (5010090, 860000))])
        self.assertEqual(b.cut([a, (5010009, 860000)]), [], 'shorter than a car or two')
        got = b.cut([a, (5010100, 860000), (5010400, 860000)])
        self.assertEqual([x for s in got for x in s][::len(got) * 2 - 1], [a, (5010400, 860000)])
        self.assertTrue(all(t[0] - f[0] <= 136 for f, t in got))
        self.assertTrue(all(x[1] == y[0] for x, y in zip(got, got[1:])))

    def test_bays(self):
        spaces = {'amenity': 'parking', 'parking': 'street_side', 'fee': 'no'}
        self.assertEqual(b.bay(spaces), (FREE, None, '', False))
        self.assertIsNone(b.bay({**spaces, 'access': 'private'}))
        self.assertIsNone(b.bay({'amenity': 'parking'}), 'a car park, in the other file')
        road = (5010000, 860000, 5010100, 860000, UNKNOWN, None, 'Weg', False)
        beside, alone = [(y, 860010, y, 860010, FREE, None, '', False) for y in (5010050, 5010300)]
        self.assertEqual(b.with_bays([road], [beside, alone]), [road, alone])

    def test_file(self):
        with tempfile.NamedTemporaryFile() as f:
            b.write(f.name, [(5012345, 867890, 5012300, 867900, PAID, 8, 'Weg', True)])
            data = open(f.name, 'rb').read()
        self.assertEqual(data[:8], b'NAVISTP1')
        self.assertEqual(struct.unpack_from('<IIII', data, 8), (1, 501086, 0, 1))
        self.assertEqual(struct.unpack_from('<HB3sHHhhBHB', data, 24), (1, 3, b'Weg', 2345, 7890, -45, 10, 0b1110, 1, 8))


if __name__ == '__main__':
    unittest.main()
