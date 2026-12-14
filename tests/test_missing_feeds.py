"""Small deterministic counterexamples: an observed zero is not a missing row."""

import sqlite3
import unittest
from pathlib import Path

SQL = Path(__file__).resolve().parents[1] / "sql"
MONTHS = tuple(f"2025-{month:02d}-01" for month in range(9, 13)) + tuple(
    f"2026-{month:02d}-01" for month in range(1, 6)
)


class FeedCoverageTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.row_factory = sqlite3.Row
        for name in ("00_schema", "01_metric_views", "01_risk_views"):
            self.db.executescript((SQL / f"{name}.sql").read_text(encoding="utf-8"))
        self.db.executescript("""
            INSERT INTO dim_district VALUES ('D', 'District', 'East', 'Urban', 'Core', 2);
            INSERT INTO dim_school VALUES ('S', 'D', 'School', '3-5', 2);
            INSERT INTO dim_student VALUES ('A', 'S', 4, '2025-08-30'), ('B', 'S', 4, '2025-08-30');
            INSERT INTO fact_assessment VALUES ('F', 'B', 'Follow-up', '2026-05-01', 80);
            INSERT INTO fact_implementation VALUES ('S', 1, 3, 3, 90, 2, 1);
            INSERT INTO fact_support_ticket VALUES ('T', 'S', '2025-10-14', 'Access', 4, 5, 1);
        """)
        self.add_zeros("A")

    def add_zeros(self, student):
        self.db.executemany(
            "INSERT INTO fact_engagement_monthly VALUES (?, ?, 0, 0, 0, 0)",
            [(student, month) for month in MONTHS],
        )

    def query(self, name):
        return self.db.execute((SQL / f"{name}.sql").read_text(encoding="utf-8")).fetchall()

    def assert_review(self):
        school = self.query("06_implementation_risk")[0]
        self.assertEqual(school["risk_band"], "Data review")
        self.assertIsNone(school["risk_score"])
        self.assertIsNone(school["intervention_priority"])
        self.assertIsNone(self.query("04_district_performance")[0]["risk_score"])
        self.assertEqual(self.query("02_dashboard_kpis")[0]["schools_awaiting_review"], 1)
        self.assertEqual(self.query("08_intervention_action_queue"), [])

    def test_absent_student_stays_in_cohort_with_assessment(self):
        a, b = self.db.execute("SELECT * FROM v_student_summary ORDER BY student_id")
        self.assertEqual(a["total_minutes"], 0)
        self.assertEqual(a["activated_60d_flag"], 0)
        self.assertIsNone(b["total_minutes"])
        self.assertIsNone(b["activated_60d_flag"])
        self.assertEqual(b["followup_score"], 80)
        kpi = self.query("02_dashboard_kpis")[0]
        self.assertEqual(kpi["eligible_students"], 2)
        self.assertEqual(kpi["students_with_activation_window"], 1)
        self.assertEqual(kpi["engagement_coverage_rate"], 0.5)
        self.assertEqual(kpi["followup_completion_rate"], 0.5)
        self.assertIsNone(kpi["activation_rate"])
        self.assertIsNone(kpi["dosage_target_rate"])
        self.assert_review()

    def test_entire_missing_month_and_unexpected_row_cannot_cancel_out(self):
        self.add_zeros("B")
        self.db.execute("UPDATE fact_engagement_monthly SET month_start='2026-06-01' "
                        "WHERE month_start='2026-05-01'")
        monthly = self.query("03_monthly_engagement")
        self.assertEqual(len(monthly), 9)
        self.assertEqual(monthly[0]["active_rate"], 0)
        self.assertEqual(monthly[-1]["month_start"], "2026-05-01")
        self.assertEqual(monthly[-1]["enrolled_students"], 2)
        self.assertEqual(monthly[-1]["observed_students"], 0)
        self.assertIsNone(monthly[-1]["active_rate"])
        self.assertIsNone(monthly[-1]["dosage_target_rate"])
        kpi = self.query("02_dashboard_kpis")[0]
        self.assertEqual(kpi["activation_rate"], 0)  # September and October complete
        self.assertIsNone(kpi["dosage_target_rate"])
        failures = {r["quality_rule"]: r["failing_records"] for r in self.query("07_data_quality")}
        self.assertEqual(failures["Missing expected student-months"], 2)
        self.assertEqual(failures["Unexpected engagement months"], 2)
        self.assert_review()

    def test_school_without_implementation_remains_visible(self):
        self.add_zeros("B")
        self.db.execute("DELETE FROM fact_implementation")
        self.assertIsNone(self.query("06_implementation_risk")[0]["training_support_needed"])
        self.assert_review()

    def test_no_tickets_is_not_perfect_service(self):
        self.add_zeros("B")
        self.assertEqual(self.query("06_implementation_risk")[0]["risk_score"], 3)
        self.db.execute("DELETE FROM fact_support_ticket")
        row = self.query("06_implementation_risk")[0]
        self.assertIsNone(row["support_sla_rate"])
        self.assertIsNone(row["missed_support_sla_target"])
        self.assert_review()

    def test_no_enrollment_still_retains_school(self):
        self.db.execute("DELETE FROM fact_engagement_monthly")
        self.db.execute("DELETE FROM fact_assessment")
        self.db.execute("DELETE FROM dim_student")
        self.assertEqual(self.query("06_implementation_risk")[0]["students"], 0)
        self.assert_review()
