WITH district_students AS (
    SELECT
        district_id,
        COUNT(*) AS students,
        CASE WHEN COUNT(activated_60d_flag) = COUNT(*) THEN AVG(activated_60d_flag) END
            AS activation_rate,
        CASE WHEN COUNT(dosage_target_months) = COUNT(*)
             THEN AVG(1.0 * dosage_target_months / expected_months) END AS dosage_rate,
        AVG(CASE WHEN followup_score IS NOT NULL THEN 1.0 ELSE 0.0 END)
            AS followup_rate,
        AVG(score_change) AS avg_score_change
    FROM v_student_summary
    GROUP BY district_id
),
district_operations AS (
    SELECT
        district_id,
        AVG(support_sla_rate) AS support_sla_rate,
        AVG(training_rate) AS training_rate,
        AVG(fidelity_score) AS fidelity_score,
        AVG(data_refresh_days) AS avg_refresh_days,
        COUNT(*) - COUNT(risk_score) AS schools_awaiting_review
    FROM v_school_implementation_risk
    GROUP BY district_id
)
SELECT
    dd.district_id,
    dd.district_name,
    dd.region,
    dd.locale,
    dd.implementation_tier,
    COALESCE(ds.students, 0) AS students,
    ROUND(ds.activation_rate, 4) AS activation_rate,
    ROUND(ds.dosage_rate, 4) AS dosage_target_rate,
    ROUND(ds.followup_rate, 4) AS followup_completion_rate,
    ROUND(ds.avg_score_change, 2) AS avg_score_change,
    ROUND(dop.support_sla_rate, 4) AS support_sla_rate,
    ROUND(dop.training_rate, 4) AS training_rate,
    ROUND(dop.fidelity_score, 1) AS fidelity_score,
    ROUND(dop.avg_refresh_days, 1) AS avg_data_refresh_days,
    CASE WHEN dop.schools_awaiting_review = 0 AND ds.students > 0 THEN (
        CASE WHEN ds.activation_rate < 0.75 THEN 1 ELSE 0 END
        + CASE WHEN ds.dosage_rate < 0.60 THEN 1 ELSE 0 END
        + CASE WHEN ds.followup_rate < 0.80 THEN 1 ELSE 0 END
        + CASE WHEN dop.support_sla_rate < 0.80 THEN 1 ELSE 0 END
        + CASE WHEN dop.fidelity_score < 70 THEN 1 ELSE 0 END
        + CASE WHEN dop.avg_refresh_days > 14 THEN 1 ELSE 0 END
    ) END AS risk_score,
    dop.schools_awaiting_review
FROM dim_district AS dd
LEFT JOIN district_students AS ds
    ON dd.district_id = ds.district_id
LEFT JOIN district_operations AS dop
    ON dd.district_id = dop.district_id
ORDER BY risk_score DESC, ds.activation_rate ASC;
