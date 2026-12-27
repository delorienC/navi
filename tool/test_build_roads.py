"""python tool/test_build_roads.py (needs osmium)."""
import json
import os
import pickle
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))

# Two states side by side, the border at longitude 9.0075, inside the cell
# (5000, 600). A road crosses it; a second one, only on the eastern side,
# joins it there.
POINTS = {1: (50.005, 9.001), 2: (50.005, 9.0080), 3: (50.005, 9.012), 4: (50.0059, 9.0080)}
WEST_WAY = [(10, [1, 2, 3])]
EAST_WAY = [(10, [1, 2, 3]), (11, [2, 4])]


def poly(path, west, east):
    with open(path, 'w') as f:
        f.write(f'x\n1\n {west} 49.99\n {east} 49.99\n {east} 50.02\n {west} 50.02\n {west} 49.99\nEND\nEND\n')


def extract(path, ways):
    used = {n for _, nodes in ways for n in nodes}
    out = ['<?xml version="1.0"?><osm version="0.6">']
    out += [f'<node id="{n}" version="1" lat="{POINTS[n][0]}" lon="{POINTS[n][1]}"/>' for n in sorted(used)]
    for i, nodes in ways:
        refs = ''.join(f'<nd ref="{n}"/>' for n in nodes)
        out.append(f'<way id="{i}" version="1">{refs}<tag k="highway" v="primary"/></way>')
    with open(path, 'w') as f:
        f.write(''.join(out) + '</osm>')


def cells(path):
    """(y, x) -> unpacked bytes."""
    with open(path, 'rb') as f:
        data = f.read()
    head = struct.unpack_from('<I', data, 8)[0]
    count = struct.unpack_from('<I', data, 12 + head)[0]
    body = 16 + head + 16 * count
    out = {}
    for k in range(count):
        y, x, at, size = struct.unpack_from('<iiII', data, 16 + head + 16 * k)
        out[y, x] = zlib.decompress(data[body + at:body + at + size])
    return out


class BorderTest(unittest.TestCase):
    def test_a_border_cell_is_whole_and_alike_in_both_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            sys.path.insert(0, HERE)
            import build_roads
            import road_extract
            parts = {}
            for name, box, ways in (('hessen', (8.97, 9.008), WEST_WAY), ('bayern', (9.007, 9.05), EAST_WAY)):
                poly(f'{tmp}/{name}.poly', *box)
                extract(f'{tmp}/{name}.osm', ways)
                parts[name] = f'{tmp}/{name}.part'
                subprocess.run([sys.executable, road_extract.__file__, f'{tmp}/{name}.osm',
                                f'{tmp}/{name}.poly', parts[name]], check=True)
            with open(parts['hessen'], 'rb') as f:
                way = pickle.load(f)['border'][5000, 600][0][10]
            self.assertEqual(len(way[3]), 3, 'a road at a border is not thinned')
            build_roads.join(f'{tmp}/hessen.roads', parts['hessen'], [parts['bayern']])
            build_roads.join(f'{tmp}/bayern.roads', parts['bayern'], [parts['hessen']])
            west, east = cells(f'{tmp}/hessen.roads'), cells(f'{tmp}/bayern.roads')
            self.assertIn((5000, 600), west)
            self.assertEqual(west[5000, 600], east[5000, 600])
            self.assertEqual(west[5000, 600][0], 2, 'both roads')
            # A cell that no extract covers completely stays out.
            build_roads.join(f'{tmp}/alone.roads', parts['hessen'], [])
            self.assertNotIn((5000, 600), cells(f'{tmp}/alone.roads'))

            # A cell wholly in one state but only partly in the other: both
            # files hold the whole one.
            poly(f'{tmp}/wide.poly', 8.97, 9.02)
            extract(f'{tmp}/wide.osm', [(10, [1, 2, 3]), (11, [2, 4])])
            subprocess.run([sys.executable, road_extract.__file__, f'{tmp}/wide.osm', f'{tmp}/wide.poly',
                            f'{tmp}/wide.part'], check=True)
            extract(f'{tmp}/part.osm', WEST_WAY)
            subprocess.run([sys.executable, road_extract.__file__, f'{tmp}/part.osm', f'{tmp}/bayern.poly',
                            f'{tmp}/part.part'], check=True)
            build_roads.join(f'{tmp}/part.roads', f'{tmp}/part.part', [f'{tmp}/wide.part'])
            self.assertEqual(cells(f'{tmp}/part.roads')[5000, 600][0], 2, 'the road of the other state')

            import road_index
            road_index.write(tmp, tmp)
            with open(f'{tmp}/index.json') as f:
                listed = json.load(f)['states']
            self.assertEqual([s['id'] for s in listed], ['bayern', 'hessen'])
            self.assertEqual(listed[1]['sha256'], road_index.sha256(f'{tmp}/hessen.roads'))

            with open(f'{tmp}/hessen.land', 'wb') as f:
                f.write(b'land')
            road_index.write(tmp, tmp)
            with open(f'{tmp}/index.json') as f:
                listed = json.load(f)['states']
            self.assertNotIn('land', listed[0])
            self.assertEqual((listed[1]['land']['file'], listed[1]['land']['size']), ('hessen.land', 4))
            with open(f'{tmp}/states.json') as f:
                self.assertEqual([s['land'] for s in json.load(f)['states']], [0, 4])


if __name__ == '__main__':
    unittest.main()
