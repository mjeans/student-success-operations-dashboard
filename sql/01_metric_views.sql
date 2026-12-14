-- September is the first expected month for the full synthetic cohort. Build the grid
-- independently of the feed so even a completely absent month remains visible.
DROP VIEW IF EXISTS v_expected_engagement;
CREATE VIEW v_expected_engagement AS
WITH RECURSIVE calendar(month_start) AS (
    VALUES ('2025-09-01')
    UNION ALL
    SELECT date(month_start, '+1 month') FROM calendar WHERE month_start < '2026-05-01'
)
SELECT st.student_id, c.month_start, fe.active_flag, fe.minutes,
       fe.sessions, fe.lessons_completed
FROM dim_student AS st
CROSS JOIN calendar AS c
LEFT JOIN fact_engagement_monthly AS fe
    ON fe.student_id = st.student_id AND fe.month_start = c.month_start;

DROP VIEW IF EXISTS v_student_engagement;
CREATE VIEW v_student_engagement AS
SELECT
    student_id,
    COUNT(minutes) AS observed_months,
    COUNT(*) AS expected_months,
    CASE WHEN COUNT(minutes) = COUNT(*) THEN SUM(minutes) END AS total_minutes,
    CASE WHEN COUNT(sessions) = COUNT(*) THEN SUM(sessions) END AS total_sessions,
    CASE WHEN COUNT(lessons_completed) = COUNT(*) THEN SUM(lessons_completed) END AS total_lessons,
    CASE WHEN COUNT(active_flag) = COUNT(*) THEN SUM(active_flag) END AS active_months,
    CASE WHEN COUNT(minutes) = COUNT(*) THEN SUM(minutes >= 60) END AS dosage_target_months,
    CASE WHEN COUNT(active_flag) FILTER (WHERE month_start <= '2025-10-01') = 2
         THEN MAX(active_flag) FILTER (WHERE month_start <= '2025-10-01')
    END AS activated_60d_flag
FROM v_expected_engagement
GROUP BY student_id;

DROP VIEW IF EXISTS v_student_outcomes;
CREATE VIEW v_student_outcomes AS
SELECT
    student_id,
    MAX(CASE WHEN assessment_window = 'Baseline' THEN score END)
        AS baseline_score,
    MAX(CASE WHEN assessment_window = 'Follow-up' THEN score END)
        AS followup_score,
    MAX(CASE WHEN assessment_window = 'Follow-up' THEN score END)
        - MAX(CASE WHEN assessment_window = 'Baseline' THEN score END)
        AS score_change
FROM fact_assessment
GROUP BY student_id;

DROP VIEW IF EXISTS v_student_summary;
CREATE VIEW v_student_summary AS
SELECT
    st.student_id,
    st.school_id,
    sc.district_id,
    st.grade_level,
    en.observed_months,
    en.expected_months,
    en.total_minutes,
    en.total_sessions,
    en.total_lessons,
    en.active_months,
    en.dosage_target_months,
    en.activated_60d_flag,
    ou.baseline_score,
    ou.followup_score,
    ou.score_change
FROM dim_student AS st
JOIN dim_school AS sc
    ON st.school_id = sc.school_id
JOIN v_student_engagement AS en
    ON st.student_id = en.student_id
LEFT JOIN v_student_outcomes AS ou
    ON st.student_id = ou.student_id;

DROP VIEW IF EXISTS v_school_operating_metrics;
CREATE VIEW v_school_operating_metrics AS
WITH student_metrics AS (
    SELECT
        school_id,
        COUNT(*) AS students,
        CASE WHEN COUNT(activated_60d_flag) = COUNT(*) THEN AVG(activated_60d_flag) END
            AS activation_rate,
        CASE WHEN COUNT(dosage_target_months) = COUNT(*)
             THEN AVG(1.0 * dosage_target_months / expected_months) END AS dosage_rate,
        AVG(CASE WHEN followup_score IS NOT NULL THEN 1.0 ELSE 0.0 END)
            AS followup_rate,
        AVG(score_change) AS avg_score_change
    FROM v_student_summary
    GROUP BY school_id
),
ticket_metrics AS (
    SELECT
        school_id,
        COUNT(*) AS tickets,
        AVG(CASE WHEN response_hours <= 24 THEN 1.0 ELSE 0.0 END)
            AS support_sla_rate,
        AVG(response_hours) AS avg_response_hours,
        AVG(satisfaction) AS avg_satisfaction
    FROM fact_support_ticket
    GROUP BY school_id
)
SELECT
    sc.school_id,
    sc.school_name,
    sc.district_id,
    COALESCE(sm.students, 0) AS students,
    sm.activation_rate,
    sm.dosage_rate,
    sm.followup_rate,
    sm.avg_score_change,
    COALESCE(tm.tickets, 0) AS tickets,
    tm.support_sla_rate,
    tm.avg_response_hours,
    tm.avg_satisfaction,
    fi.launch_on_time_flag,
    fi.staff_trained * 1.0 / fi.staff_expected AS training_rate,
    fi.fidelity_score,
    fi.coach_checkins,
    fi.data_refresh_days
FROM dim_school AS sc
LEFT JOIN student_metrics AS sm
    ON sc.school_id = sm.school_id
LEFT JOIN fact_implementation AS fi
    ON sc.school_id = fi.school_id
LEFT JOIN ticket_metrics AS tm
    ON sc.school_id = tm.school_id;
