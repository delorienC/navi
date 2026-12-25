"""Run: python3 -m unittest tool/test_build_map.py (needs pyosmium, shapely)."""
import os
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_map

# A lake over the border at 9.0, of two ways, with an island.
NODES = {1: (50.0, 8.98), 2: (50.02, 8.98), 3: (50.02, 9.02), 4: (50.0, 9.02),
         5: (50.008, 8.99), 6: (50.012, 8.99), 7: (50.012, 9.01), 8: (50.008, 9.01)}
WEST, EAST, ISLAND = (10, [4, 1, 2]), (11, [2, 3, 4]), (12, [5, 6, 7, 8, 5])


def extract(path, ways, more=''):
    used = sorted({n for _, nodes in ways for n in nodes})
    with open(path, 'w') as f:
        f.write('<osm version="0.6" generator="t"><bounds minlat="49" minlon="8" maxlat="51" maxlon="10"/>')
        for n in used:
            f.write(f'<node id="{n}" version="1" lat="{NODES[n][0]}" lon="{NODES[n][1]}"/>')
        for i, nodes in ways:
            f.write(f'<way id="{i}" version="1">' + ''.join(f'<nd ref="{n}"/>' for n in nodes) + '</way>')
        f.write('<relation id="20" version="1">'
                '<member type="way" ref="10" role="outer"/><member type="way" ref="11" role="outer"/>'
                '<member type="way" ref="12" role="inner"/>'
                '<tag k="type" v="multipolygon"/><tag k="natural" v="water"/></relation>' + more + '</osm>')


def outline(path, west, east):
    with open(path, 'w') as f:
        f.write(f'x\n1\n {west} 49.9\n {east} 49.9\n {east} 50.1\n {west} 50.1\n {west} 49.9\nEND\nEND\n')


def tiles(path):
    """{(zoom, x, y): [(kind, rings)]} of a file."""
    with open(path, 'rb') as f:
        raw = f.read()
    head = struct.unpack_from('<I', raw, 8)[0]
    count = struct.unpack_from('<I', raw, 12 + head)[0]
    body, out = 16 + head + count * 20, {}
    for i in range(count):
        z, x, y, at, size = struct.unpack_from('<IIIII', raw, 16 + head + i * 20)
        data, pos = zlib.decompress(raw[body + at:body + at + size]), 0

        def number():
            nonlocal pos
            v = shift = 0
            while True:
                b = data[pos]
                pos += 1
                v |= (b & 127) << shift
                if b < 128:
                    return v
                shift += 7
        shapes = []
        for _ in range(number()):
            kind = number()
            name = number()
            pos += name
            rings = []
            for _ in range(number()):
                ring, a, b = [], 0, 0
                for _ in range(number()):
                    for axis in 0, 1:
                        v = number()
                        v = v >> 1 if v % 2 == 0 else -((v + 1) >> 1)
                        if axis:
                            b += v
                        else:
                            a += v
                    ring.append((a, b))
                rings.append(ring)
            shapes.append((kind, rings))
        out[z, x, y] = shapes
    return out


def area(ring):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1])) / 2


class LakeOnTheBorder(unittest.TestCase):
    def test_is_whole_in_both_files_and_its_island_runs_the_other_way(self):
        with tempfile.TemporaryDirectory() as tmp:
            states = {'a': ([WEST, ISLAND], 8.9, 9.0), 'b': ([EAST], 9.0, 9.1)}
            for name, (ways, west, east) in states.items():
                extract(f'{tmp}/{name}.osm', ways)
                outline(f'{tmp}/{name}.poly', west, east)
                subprocess.run([sys.executable, build_map.__file__, 'cut', f'{tmp}/{name}.osm', f'{tmp}/{name}.pbf'],
                               check=True)
            found = {}
            for name in states:
                build_map.build(f'{tmp}/{name}.osm', f'{tmp}/{name}.poly', f'{tmp}/{name}.land',
                                f'{tmp}/a.pbf', f'{tmp}/b.pbf')
                found[name] = tiles(f'{tmp}/{name}.land')
            shared = [k for k in found['a'] if k[0] == 12 and k in found['b']]
            self.assertTrue(shared, 'the border runs through a tile')
            for key in shared:
                self.assertEqual(found['a'][key], found['b'][key])
            rings = [r for k, shapes in found['a'].items() if k[0] == 12 for kind, rs in shapes for r in rs]
            self.assertTrue(any(area(r) > 0 for r in rings))
            self.assertTrue(any(area(r) < 0 for r in rings), 'the island')
            alone = f'{tmp}/alone.land'
            build_map.build(f'{tmp}/a.osm', f'{tmp}/a.poly', alone, f'{tmp}/a.pbf')
            self.assertFalse(any(tiles(alone).values()), 'half a lake is none')


if __name__ == '__main__':
    unittest.main()
