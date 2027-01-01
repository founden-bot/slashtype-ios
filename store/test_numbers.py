"""From the repository root, run python3 store/test_numbers.py."""
import runpy, os, unittest
reader = runpy.run_path(os.path.join(os.path.dirname(__file__), "numbers.py"))


class Reports(unittest.TestCase):
    def test_replaces_dates_not_rows(self):
        def instance(date, cadence="DAILY"):
            return {"attributes": {"granularity": cadence, "processingDate": date}, "id": date}
        reports = [instance("2026-12-27"), instance("2026-12-31"), instance("2027-01-01", "WEEKLY"), instance("2026-12-30")]
        def row(day, n):
            return {"Date": "2026-12-" + str(day), "Counts": str(n), "Event": "Page view"}
        rows = {"2026-12-27": [row(26, 6)], "2026-12-30": [row(28, 1), row(29, 9)], "2026-12-31": [row(29, 4), row(29, 3), row(30, 2)]}
        for order in [reports, reversed(reports)]:
            found = reader["newest"](order, 2, rows.__getitem__)
            self.assertEqual(list(found.values()), [[row(29, 4), row(29, 3)], [row(30, 2)]])

    def test_paid_and_free_stay_separate(self):
        def metric(n, amount):
            return reader["measure"]({"Purchases": str(n), "Sales in USD": amount, "Paying Users": "7"})
        self.assertEqual(metric(5, "0.00"), ("Zero-price purchases", 5))
        self.assertEqual(metric(2, "9.99"), ("Positive-sales purchases", 2))
        self.assertEqual(metric(-1, "-4.99"), ("Refunds", -1))
        self.assertEqual(metric(0, "-1"), ("Adjustments", 0))
        self.assertEqual(metric(1, ""), ("Price unknown", 1))


if __name__ == "__main__":
    unittest.main()
