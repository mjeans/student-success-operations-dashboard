# Metric definitions

The dashboard separates participation, dosage, outcome completeness, outcomes,
and implementation conditions. These measures answer different questions and
should not be interpreted interchangeably.

| Metric | Definition | Grain | Target | Caveat |
|---|---|---|---:|---|
| Eligible students | Distinct students in the synthetic enrollment dimension | Student | — | Denominator is fixed at the generated cohort |
| 60-day activation rate | Share of students with any activity in September or October 2025 | Student | 75% | Activation does not imply sustained use |
| Dosage target rate | Share of student-months with at least 60 minutes of use | Student-month | 60% | A month below 60 minutes is not necessarily a program failure |
| Follow-up completion rate | Share of students with a valid follow-up assessment | Student | 80% | Missing outcomes may be systematically different |
| Average score change | Mean follow-up minus baseline score among students with both assessments | Student | Positive | Descriptive; no untreated counterfactual is present |
| Support SLA rate | Share of support tickets with an initial response within 24 hours | Ticket | 80% | Ticket complexity is not risk-adjusted |
| Training rate | Staff trained divided by staff expected | School | 80% | Does not measure training quality |
| Fidelity score | Synthetic implementation rubric scored from 0–100 | School | 70 | Intended for prioritization, not personnel evaluation |
| Data freshness | Days since the school data feed last refreshed | School | ≤14 days | Stale data can distort every downstream metric |
| Risk score | Count of six thresholds missed: activation, dosage, follow-up, support SLA, fidelity, freshness | School | <3 | Equal weights make the logic transparent but are not empirically optimized |

## Missing data and coverage

The fixed synthetic roster expects one row per student in each month from
September 2025 through May 2026. A rolling enrollment program would need
student-specific eligibility dates instead. The [SQL grid](../sql/01_metric_views.sql)
is built from enrollment and the calendar, independently of the activity feed.

- An explicit inactive month counts toward coverage. An absent row is unknown,
  not inactive. The [monthly export](../outputs/03_monthly_engagement.csv)
  shows observed and enrolled counts even when a whole month is absent.
- September and October must both be present for activation. Dosage and
  full-period totals require all nine months. A missing required observation
  suppresses that measure for the affected group rather than changing its denominator.
  A missing May row does not invalidate a complete activation window.
- The [KPI export](../outputs/02_dashboard_kpis.csv) shows both observation counts
  and coverage. Compare the counts, not the rounded rate: 28,799/28,800
  rounds to 1.0000. Independent QA checks flag missing and unexpected rows;
  an extra June row cannot replace May. Follow-up uses the full enrolled cohort.
- The SLA rate is unknown without tickets. The executive SLA pools observed
  tickets; district SLA averages schools with tickets. A district's operational
  averages reflect schools with observed values. Its composite score is withheld
  when any school is unscored.

**Worked example:** If one of two students has nine explicit zero-use records
and the other has no records, coverage is 9/18. Activation and dosage are unknown,
not 0%. A follow-up for the second student still counts. The [test suite](../tests/test_missing_feeds.py)
checks this example and the missing-month, missing-implementation, empty-roster
and no-ticket cases.

## Risk bands

- **Critical:** four or more thresholds missed
- **High:** three thresholds missed
- **Watch:** two thresholds missed
- **Stable:** zero or one threshold missed
- **Data review:** a required driver is unavailable; no score, priority or scored action

The risk score is an operational triage rule. It is not a predictive model and
should be combined with local context before resources are reassigned.

## Driver drill-down and contextual indicators

The risk export appends `missed_activation_target`, `missed_dosage_target`,
`missed_followup_target`, `missed_support_sla_target`, `missed_fidelity_target`
and `stale_data_flag`. Their sum must equal `risk_score` for every scored school.
Comparisons use unrounded values; equality meets the target.

`training_support_needed` marks training below 80% but does not enter the score.
The action queue contains one row per school and failed scored driver; training
and stale-data context accompany those rows. Training-only cases can be found
in the school-level table, without inventing another score component.

See [Action queue rules and interpretation](action-queue.md) for routing, mixed
units, suggested cadences, missing-data caveats and reporting at the correct
grain. The original score, bands, rankings and existing metric columns are
protected by a frozen-baseline regression test.
