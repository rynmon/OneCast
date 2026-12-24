"""tools/atlas.py reads data reports as they come: pasted from comments, cut, wrapped or on GitHub.

    python3 tests/atlas_test.py
"""
import os, sys, unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))
import atlas

def code(who="aaaaaa", more=""):
    body = f"OneCast:H,1,1.4.1,enUS,{who},46,69,20261224!Z,h,a,a,1!S,4,9,1!I,4v0,a" + more
    return body + "!X," + atlas.checksum(body)

def full(who="aaaaaa"):
    return ("OneCast 1.4.0 data report\nGame 1.0 (build 1), enUS, 2026-12-24\nFishing 150/225\n\nNew to OneCast: nothing yet.\n\n"
            "Zone levels: catches and getaways at each effective skill (gear, lure and food included).\n"
            "The Barrens [17], OneCast lists 100\n  skill 100-124: 9 caught, 1 got away\n\n"
            "Report code (keep this line when you paste: it's what OneCast reads):\n" + code(who))

class Reading(unittest.TestCase):
    def read(self, text):
        self.problems = []
        return atlas.read_lines(text.splitlines(), "test.txt", self.problems)

    def whole(self, text, *who):
        reports = self.read(text)
        self.assertEqual([(r["author"], r["id"]) for r in reports], list(who))
        for r in reports:
            self.assertEqual(r["zones"][17]["items"], {6300: 10})
        self.assertEqual(self.problems, [])

    def test_words_after_the_report(self):
        self.whole("Anna\n2 hours ago\n" + full() + "\n\nReply\n\nBob\n3 hours ago\nGreat addon", ("Anna", "aaaaaa"))

    def test_words_on_the_same_line(self):
        self.whole("Anna\n2 hours ago\n" + code() + "thanks for this", ("Anna", "aaaaaa"))

    def test_a_full_report_then_a_code_alone(self):
        self.whole("Anna\n2 hours ago\n" + full() + "\nBob\nJust now\n" + code("bbbbbb"), ("Anna", "aaaaaa"), ("Bob", "bbbbbb"))

    def test_two_codes_in_one_comment(self):
        self.whole("Anna\n1 day ago\n" + code() + "\n" + code("bbbbbb"), ("Anna", "aaaaaa"), ("Anna", "bbbbbb"))

    def test_a_code_split_over_lines(self):
        c = code()
        self.whole("Anna\n1 day ago\n" + "\n\n".join(c[i:i + 20] for i in range(0, len(c), 20)) + "\nReply", ("Anna", "aaaaaa"))

    def test_a_code_cut_short(self):
        self.assertEqual(self.read("Anna\n1 day ago\n" + code()[:-12]), [])
        self.assertIn("skipped", self.problems[0])
        report, = self.read("Anna\n1 day ago\n" + full()[:-12])
        self.assertEqual(report["zones"][17]["catches"], 9)
        self.assertIn("no catch counts", self.problems[0])

    def test_new_finds(self):
        report, = self.read(code(more="!L,10,rr,11,1o,h,Odd:2c+Lure:21!F,20,1,a,@:d0:af,!M,3,ERR:5fX,Fish:3a+2:21!Z,@:d0:af,1,1,0"))
        said = "\n".join(atlas.new_finds([report]))
        for words in ("Odd, Lure! (36), +60 Fishing", "in Я", "ERR_X): Fish: 2! x3", "Zone with no area ID: Я"):
            self.assertIn(words, said)

class GitHub(unittest.TestCase):
    def posts(self, path, **query):
        post = lambda n, day, body, **more: dict({"created_at": day + "T10:00:00Z", "body": body, "user": {"login": "anna"},
                                                  "html_url": f"https://github.com/rynmon/OneCast/issues/{n}"}, **more)
        if path == "issues":
            return [post(1, "2026-11-01", code("oldone")), post(2, "2026-12-24", "### Report\r\n\r\n```text\r\n" + full() + "\r\n```\r\n\r\n### Anything else?\r\n\r\n_No response_"),
                    post(3, "2026-12-24", code("pulled"), pull_request={}), post(4, "2026-12-24", None)]
        return [post(5, "2026-12-24", code("bbbbbb"))]

    def test_reports_from_the_form_and_comments(self):
        problems = []
        with mock.patch.object(atlas, "fetch", self.posts):
            reports = atlas.read_github(problems, False)
            self.assertEqual([(r["author"], r["id"], r["source"]) for r in reports], [("anna", "aaaaaa", "GitHub #2"), ("anna", "bbbbbb", "GitHub #5")])
            self.assertEqual(len(atlas.read_github(problems, True)), 3)
        self.assertEqual(problems, [])

    def test_no_connection(self):
        problems = []
        with mock.patch.object(atlas, "fetch", side_effect=OSError("offline")):
            self.assertEqual(atlas.read_github(problems, False), [])
        self.assertEqual(len(problems), 1)

if __name__ == "__main__":
    unittest.main()
