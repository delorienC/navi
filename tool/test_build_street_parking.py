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
            ({'parking:both': 'lane', 'parking:both:access': 'private'}, None),
            ({'parking:both': 'lane', 'parking:condition:both': 'no_stopping'}, None),
            ({'parking:both': 'lane', 'parking:condition:both': 'ticket'}, PAID),
            ({'parking:right': 'lane', 'parking:right:restriction': 'no_stopping'}, None),
            ({'parking:both': 'lane', 'access': 'private'}, None),
            ({'parking:both': 'lane', 'highway': 'service'}, None),
        ]:
            got = b.street({**r, **tags})
            self.assertEqual(got and got[0], want, tags)
        self.assertEqual(b.street({**r, 'parking:both': 'lane', 'oneway': 'yes', 'parking:both:maxstay': '2 h'}),
                         (UNKNOWN, 8, 'Hafenstraße', True, b.NONE, None))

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
        self.assertEqual(b.bay(spaces), (FREE, None, '', False, b.NONE, None))
        self.assertIsNone(b.bay({**spaces, 'access': 'private'}))
        self.assertIsNone(b.bay({'amenity': 'parking'}), 'a car park, in the other file')
        road = (5010000, 860000, 5010100, 860000, UNKNOWN, None, 'Weg', False, b.NONE, None)
        beside, alone = [(y, 860010, y, 860010, FREE, None, '', False, b.NONE, None) for y in (5010050, 5010300)]
        self.assertEqual(b.with_bays([road], [beside, alone]), [road, alone])

    def test_file(self):
        with tempfile.NamedTemporaryFile() as f:
            b.write(f.name, [(5012345, 867890, 5012300, 867900, PAID, 8, 'Weg', True,
                              b.Bar(True, '7', frozenset(range(28, 40))), None)])
            data = open(f.name, 'rb').read()
        self.assertEqual(data[:8], b'NAVISTP2')
        self.assertEqual(struct.unpack_from('<IIII', data, 8), (1, 501086, 0, 1))
        self.assertEqual(struct.unpack_from('<HB1sB3sHBBBBHHhhBHBHH', data, 24),
                         (2, 1, b'7', 3, b'Weg', 1, 1, 1, 28, 40, 2345, 7890, -45, 10, 0b1111110, 2, 8, 1, 1))

    def test_permit(self):
        def of(**tags):
            got = b.street({'highway': 'residential', 'parking:both': 'lane',
                            **{'parking:both:' + k.replace('_', ':'): v for k, v in tags.items()}})
            return got and got[4]
        kept = b.hours('Mo-Fr 07:00-10:00,16:00-22:00')
        self.assertEqual(of(access='residents', zone='7'), b.Bar(True, '7', b.ALWAYS))
        self.assertEqual(of(access='private', zone='7'), b.Bar(True, '7', b.ALWAYS))
        self.assertEqual(of(access_conditional='private @ (Mo-Fr 07:00-10:00, 16:00-22:00)', zone='7'), b.Bar(True, '7', kept))
        self.assertEqual(of(access='yes @ (Mo-Fr 0:00-07:00,10:00-16:00,22:00-24:00,Sa-Su 0:00-24:00)'), b.Bar(True, '', kept))
        self.assertEqual(of(restriction_conditional='no_parking @ (Mo-Fr 07:00-10:00,16:00-22:00)', zone='7'), b.Bar(True, '7', kept))
        self.assertEqual(of(restriction_conditional='no_parking @ (Mo-Fr 07:00-10:00,16:00-22:00)'), b.Bar(False, '', kept))
        self.assertEqual(of(access_conditional='private @ (Nov 26-Dec 23 Sa 09:00-17:00)').when, b.UNSURE)
        old = {'highway': 'residential', 'parking:lane:both': 'parallel', 'parking:condition:both': 'residents'}
        self.assertEqual(b.street(old)[4], b.Bar(True, '', b.ALWAYS))
        self.assertEqual(b.street({**old, 'parking:condition:both:residents': 'II'})[4].zone, 'II')
        one = {**old, 'parking:lane:both': None, 'parking:lane:left': 'parallel', 'parking:lane:right': 'parallel',
               'parking:condition:both': None, 'parking:condition:left': 'residents'}
        self.assertEqual(b.street(one)[4], b.NONE, 'the other side is open to all')

    def test_paid_hours(self):
        got = b.street({'highway': 'residential', 'parking:both': 'lane', 'parking:both:fee': 'yes',
                        'parking:both:fee:conditional': 'no @ (Mo-Fr 00:00-09:00,20:00-24:00; Sa 00:00-09:00,18:00-24:00; Su)'})
        self.assertEqual((got[0], got[5]), (PAID, b.hours('Mo-Fr 09:00-20:00; Sa 09:00-18:00')))

    def test_hours(self):
        self.assertEqual(b.spans(b.hours('Mo-Fr 08:00-18:00;Sa 08:00-13:00')), [(31, 32, 72), (32, 32, 52)])
        self.assertEqual(b.spans(b.hours('Fr 22:00-02:00')), [(16, 88, 96), (32, 0, 8)])
        self.assertEqual(b.hours('Mo-Su, PH 08:00-10:00'), b.hours('08:00-10:00'))
        self.assertEqual(b.hours('Fr 22:00-26:00'), b.hours('Fr 22:00-02:00'))
        self.assertIsNone(b.hours('Mo 08:00-90:00'))
        self.assertIsNone(b.hours('sunset-sunrise'))
        self.assertEqual(b.clauses('no @ (Mo; Tu); yes @ (We)'), [('no', b.hours('Mo,Tu')), ('yes', b.hours('We'))])


if __name__ == '__main__':
    unittest.main()
