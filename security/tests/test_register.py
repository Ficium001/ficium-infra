import datetime as dt
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parents[1]))
import register as r  # noqa: E402

DAY = dt.date(2026, 12, 24)


def report(risk="2", ref="10038-1", conf="3"):
    return {"site": [{"alerts": [{"pluginid": "10038", "alertRef": ref, "alert": "CSP not set", "riskcode": risk,
                                  "confidence": conf, "solution": "<p>Set it</p>", "cweid": "693",
                                  "instances": [{"method": "GET", "uri": "https://x/a?token=s3cret"}]}]}]}


class Register(unittest.TestCase):
    def issue(self, state="OPEN", labels=()):
        found = r.findings(report(), "portal")
        _, _, _, _, body = r.plan(found, [], {"portal"}, DAY)[0]
        return found, {"number": 7, "state": state, "body": body, "labels": [{"name": n} for n in labels]}

    def test_new_finding_gets_severity_due_date_and_no_query_string(self):
        (a,) = r.plan(r.findings(report(), "portal"), [], {"portal"}, DAY)
        self.assertEqual((a[0], a[3]), ("create", "medium"))
        self.assertIn("2027-01-23", a[4])
        self.assertNotIn("s3cret", a[4])

    def test_known_open_finding_is_left_alone(self):
        found, i = self.issue()
        self.assertEqual(r.plan(found, [i], {"portal"}, DAY), [])

    def test_fixed_finding_waits_for_production_only_when_its_own_scan_ran(self):
        _, i = self.issue()
        self.assertEqual(r.plan({}, [i], {"portal"}, DAY), [("fixed", 7)])
        self.assertEqual(r.plan({}, [i], {"api"}, DAY), [])

    def test_returned_finding_reopens_unless_accepted(self):
        found, i = self.issue("CLOSED")
        self.assertEqual(r.plan(found, [i], {"portal"}, DAY), [("reopen", 7, "CLOSED", False)])
        found, i = self.issue("CLOSED", ["risk-accepted"])
        self.assertEqual(r.plan(found, [i], {"portal"}, DAY), [])

    def test_waiting_finding_is_marked_once_and_comes_back(self):
        found, i = self.issue(labels=["awaiting-production"])
        self.assertEqual(r.plan({}, [i], {"portal"}, DAY), [])
        self.assertEqual(r.plan(found, [i], {"portal"}, DAY), [("reopen", 7, "OPEN", True)])

    def test_informational_and_false_positive_ignored(self):
        self.assertEqual(r.findings(report("0"), "portal"), {})
        self.assertEqual(r.findings(report(conf="0"), "portal"), {})


if __name__ == "__main__":
    unittest.main()
