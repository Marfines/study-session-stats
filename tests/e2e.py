"""Run against the JAR, a container, or the deployed VM. No external packages."""
import json
import os
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen

BASE = os.environ.get("BASE_URL", "http://127.0.0.1:8080")


def submit(sessions):
    request = Request(
        f"{BASE}/api/summary", data=json.dumps(sessions).encode(),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urlopen(request, timeout=10) as result:
            return result.status, json.load(result)
    except HTTPError as error:
        return error.code, json.load(error)


class StudyDay(unittest.TestCase):
    def test_correct_mistake_and_review_daily_totals(self):
        day = [{"subject": "Java", "minutes": 45},
               {"subject": "Git", "minutes": 0},
               {"subject": " Java ", "minutes": 60},
               {"subject": "CI/CD", "minutes": 40}]
        status, response = submit(day)
        self.assertEqual(status, 400)
        self.assertIn("Minutes", response["error"])
        day[1]["minutes"] = 30
        status, summary = submit(day)
        self.assertEqual(status, 200)
        self.assertEqual(summary, {"sessions": 4, "totalMinutes": 175,
                                   "bySubject": {"Java": 105, "Git": 30, "CI/CD": 40}})
        print("POST /api/summary: 400 -> correction -> 200", json.dumps(summary))

    def test_next_day_starts_empty(self):
        self.assertEqual(submit([]), (200, {"sessions": 0, "totalMinutes": 0, "bySubject": {}}))


if __name__ == "__main__":
    unittest.main(verbosity=2)
