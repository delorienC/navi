import struct
import tempfile
import unittest

from build_motorbike import ALWAYS, WEEKEND, when, write


class Motorbike(unittest.TestCase):
    def test_when(self):
        road = {'highway': 'secondary'}
        self.assertIsNone(when(road))
        self.assertEqual(when({**road, 'motorcycle': 'no'}), ALWAYS)
        self.assertIsNone(when({**road, 'motorcycle': 'yes'}))
        self.assertIsNone(when({'highway': 'track', 'motorcycle': 'no'}))
        self.assertIsNone(when({**road, 'motorcycle': 'no', 'motor_vehicle': 'no'}))
        self.assertEqual(when({**road, 'motorcycle': 'no', 'motor_vehicle': 'no', 'motorcar': 'yes'}), ALWAYS)
        self.assertEqual(when({**road, 'motorcycle:conditional': 'no @ (Sa,Su,PH)'}), WEEKEND)
        self.assertEqual(when({**road, 'motorcycle:conditional': 'no @ (Apr-Oct: Sa,Su,PH 00:00-24:00)'}), WEEKEND)
        self.assertEqual(when({**road, 'motorcycle:conditional': 'no @ (Fr 14:00-24:00; Sa,Su)'}), ALWAYS)
        self.assertEqual(when({**road, 'motorcycle:conditional': 'no @ (22:00-06:00)'}), ALWAYS)
        self.assertIsNone(when({**road, 'motorcycle:conditional': 'destination @ (Sa)'}))

    def test_file(self):
        line = [(5000000, 800000), (5000100, 799900)]
        with tempfile.NamedTemporaryFile() as f:
            write(f.name, [(7, WEEKEND, line), (7, WEEKEND, line)])
            self.assertEqual(f.read(), b'NAVIBIK1' + struct.pack('<IBHiihh', 1, 1, 2, 5000000, 800000, 100, -100))


if __name__ == '__main__':
    unittest.main()
