import struct
import tempfile
import unittest

import build_parking as b


class Parking(unittest.TestCase):
    def test_prices(self):
        for text, want in [
            ('1.50 EUR/hour', (150, None)), ('0,75 EUR/ 30 Min.', (150, None)), ('2 €/h; 12 €/Tag', (200, 1200)),
            ('€ 1.70 – € 2 per hour; € 21.50 max. per day (24h)', (200, 2150)), ('1€/2hour;3€/day', (None, 300)),
            ('Erste Stunde kostenlos', (None, None)), (None, (None, None)), ('5 EUR', (None, None)),
        ]:
            self.assertEqual(b.prices(text), want, text)

    def test_stay(self):
        self.assertEqual([b.stay(t) for t in ('2 hours', '30 min', '2h', 'load-unload', None)], [8, 2, 8, None, None])

    def test_which(self):
        p = {'amenity': 'parking'}
        self.assertIsNone(b.place({**p, 'access': 'customers'}))
        self.assertIsNone(b.place({**p, 'parking': 'street_side'}))
        self.assertIsNone(b.place({'amenity': 'fuel'}))
        self.assertEqual(b.place(p)[:2], (b.OPEN, b.UNKNOWN), 'never "free" without the map saying so')
        self.assertEqual(b.place({**p, 'fee': 'no'})[1], b.FREE)
        self.assertEqual(b.place({**p, 'parking': 'underground', 'fee': 'Mo-Fr 09:00-18:00'})[:2], (b.UNDER, b.PAID))

    def test_entrance(self):
        garage, field = (5010000, 860000, b.UNDER), (5010000, 860000, b.OPEN)
        got = list(b.at_entrance([garage, field], [(5010050, 860000, None), (5010900, 860000, None)]))
        self.assertEqual([p[:2] for p in got], [(5010050, 860000), (5010000, 860000)])

    def test_entrance_alone(self):
        rewe = b.entrance({'amenity': 'parking_entrance', 'parking': 'underground', 'fee': 'yes', 'name': 'REWE'})
        self.assertEqual((rewe[0], rewe[1], rewe[5]), (b.UNDER, b.PAID, 'REWE'))
        self.assertIsNone(b.entrance({'parking': 'underground'}), 'maybe only for those who live there')
        self.assertIsNone(b.entrance({'parking': 'underground', 'fee': 'yes', 'access': 'private'}))
        self.assertIsNone(b.entrance({'access': 'yes'}))
        at = (5010000, 860000, rewe)
        got = list(b.at_entrance([], [at, (5010050, 860000, rewe)]))
        self.assertEqual(got, [(5010000, 860000, *rewe)], 'once, though it has two entrances')
        garage = (5010040, 860000, b.UNDER)
        self.assertEqual(list(b.at_entrance([garage], [at])), [(5010000, 860000, b.UNDER)])

    def test_file(self):
        with tempfile.NamedTemporaryFile() as f:
            b.write(f.name, [(5012345, 867890, b.UNDER, b.PAID, 200, 1200, 8, 'Oper', True)])
            data = open(f.name, 'rb').read()
        self.assertEqual(data[:8], b'NAVIPRK1')
        self.assertEqual(struct.unpack_from('<IIII', data, 8), (1, 501086, 0, 2))
        self.assertEqual(struct.unpack_from('<HHBHHBB4s', data, 24), (2345, 7890, 0b11111010, 200, 1200, 8, 4, b'Oper'))


if __name__ == '__main__':
    unittest.main()
