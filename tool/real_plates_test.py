"""python3 -m unittest discover -s tool -p '*_test.py' """
import json
import tempfile
import unittest
from pathlib import Path

from real_plates import answers, is_held

ALPHABET = "0123456789,-kmh^NT?<>"


class Answers(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)

    def write(self, **change):
        said = {"%d.png" % n: {"sign": [10, 10, 60, 60], "plate": "^2km^", **change} for n in range(40)}
        for name in said:
            (Path(self.folder.name) / name).touch()
        (Path(self.folder.name) / "answers.json").write_text(json.dumps(said))

    def test_some_are_held_back_and_always_the_same(self):
        self.write()
        learn, held = answers(self.folder.name, ALPHABET)
        self.assertEqual(len(learn) + len(held), 40)
        self.assertGreater(len(held), 3)
        self.assertTrue(all(is_held(path.name) for path, *_ in held))
        self.assertFalse(any(is_held(path.name) for path, *_ in learn))

    def test_wrong_answers_are_told(self):
        for change in ({"plate": "2 km"}, {"sign": [10, 10, 10, 60]}):
            self.write(**change)
            self.assertRaises(ValueError, answers, self.folder.name, ALPHABET)

    def test_only_photos_of_the_folder(self):
        said = {"../x.png": {"sign": [0, 0, 9, 9], "plate": ""}}
        (Path(self.folder.name) / "answers.json").write_text(json.dumps(said))
        self.assertRaises(ValueError, answers, self.folder.name, ALPHABET)


if __name__ == "__main__":
    unittest.main()
