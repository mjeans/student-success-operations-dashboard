WITH ticket_kpis AS (
    SELECT
        AVG(CASE WHEN response_hours <= 24 THEN 1.0 ELSE 0.0 END)
            AS support_sla_rate
    FROM fact_support_ticket
)
SELECT
    COUNT(*) AS eligible_students,
    CASE WHEN COUNT(activated_60d_flag) = COUNT(*) THEN SUM(activated_60d_flag) END
        AS activated_students,
    CASE WHEN COUNT(activated_60d_flag) = COUNT(*) THEN ROUND(AVG(activated_60d_flag), 4) END
        AS activation_rate,
    CASE WHEN COUNT(dosage_target_months) = COUNT(*)
         THEN ROUND(AVG(1.0 * dosage_target_months / expected_months), 4) END AS dosage_target_rate,
    ROUND(
        AVG(CASE WHEN followup_score IS NOT NULL THEN 1.0 ELSE 0.0 END),
        4
    ) AS followup_completion_rate,
    ROUND(AVG(score_change), 2) AS avg_score_change,
    ROUND((SELECT support_sla_rate FROM ticket_kpis), 4)
        AS support_sla_rate,
    (SELECT COUNT(*) FROM v_school_implementation_risk WHERE risk_score >= 3)
        AS high_risk_schools,
    COUNT(activated_60d_flag) AS students_with_activation_window,
    SUM(observed_months) AS observed_student_months,
    SUM(expected_months) AS expected_student_months,
    ROUND(1.0 * SUM(observed_months) / SUM(expected_months), 4) AS engagement_coverage_rate,
    (SELECT COUNT(*) FROM v_school_implementation_risk WHERE risk_score IS NULL)
        AS schools_awaiting_review
FROM v_student_summary;
