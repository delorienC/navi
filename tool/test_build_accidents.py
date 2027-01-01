import io
import unittest

import build_accidents as b

HEAD = 'UKATEGORIE;IstPKW;IstKrad;IstRad;XGCSWGS84;YGCSWGS84\n'


def line(east, count, severe=0, lat=51.0):
    """[count] accidents close together, [east] metres from 9 degrees east."""
    lon = 9 + east / (b.LAT_M * 0.62932)
    return [(lat, lon, n < severe) for n in range(count)]


class Accidents(unittest.TestCase):
    def test_reads_only_accidents_with_a_car_or_motorbike(self):
        lines = HEAD + '3;1;0;0;9,5;51,25\n2;0;1;0;9,6;51,5\n1;0;0;1;9,7;51,5\n'
        self.assertEqual(list(b.accidents(io.StringIO(lines))), [(51.25, 9.5, False), (51.5, 9.6, True)])

    def test_a_place_needs_many_or_severe_accidents(self):
        self.assertEqual(b.spots(line(0, b.MANY - 1, b.SEVERE - 1)), [])
        self.assertEqual(len(b.spots(line(0, b.MANY))), 1)
        self.assertEqual(len(b.spots(line(0, b.SEVERE, b.SEVERE))), 1)

    def test_only_what_is_near_counts_together(self):
        self.assertEqual(len(b.spots(line(0, 6) + line(45, 6))), 1)
        self.assertEqual(b.spots(line(0, 6) + line(55, 6)), [])

    def test_an_accident_counts_for_one_place_only(self):
        self.assertEqual(len(b.spots(line(0, 10) + line(40, 10))), 1)
        self.assertEqual(len(b.spots(line(0, 12) + line(200, 12))), 2)

    def test_the_file(self):
        data = b.write([(51.12345, 9.54321)])
        self.assertEqual(data[:8], b'NAVIACC1')
        self.assertEqual(int.from_bytes(data[-3:], 'little'), 345 * 1000 + 321)


if __name__ == '__main__':
    unittest.main()
