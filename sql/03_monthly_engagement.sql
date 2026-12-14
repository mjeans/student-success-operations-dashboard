SELECT
    month_start,
    COUNT(*) AS enrolled_students,
    CASE WHEN COUNT(active_flag) = COUNT(*) THEN SUM(active_flag) END AS active_students,
    CASE WHEN COUNT(active_flag) = COUNT(*) THEN ROUND(AVG(active_flag), 4) END AS active_rate,
    CASE WHEN COUNT(minutes) = COUNT(*) THEN ROUND(AVG(minutes >= 60), 4) END AS dosage_target_rate,
    CASE WHEN COUNT(active_flag) = COUNT(*)
         THEN ROUND(AVG(CASE WHEN active_flag = 1 THEN minutes END), 1) END
        AS avg_minutes_per_active_student,
    COUNT(active_flag) AS observed_students,
    ROUND(1.0 * COUNT(active_flag) / COUNT(*), 4) AS engagement_coverage_rate
FROM v_expected_engagement
GROUP BY month_start
ORDER BY month_start;
