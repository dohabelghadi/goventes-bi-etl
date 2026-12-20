-- SSISDB operational evidence; run with appropriate read access.
SELECT TOP (20) execution_id, folder_name, project_name, package_name,
 status, start_time, end_time, DATEDIFF(second,start_time,end_time) AS DurationSeconds
FROM SSISDB.catalog.executions
WHERE folder_name=N'GoVentes_BI' AND project_name=N'GoVentes_Staging_ETL'
ORDER BY execution_id DESC;
GO
SELECT TOP (50) m.operation_id, m.message_time, m.message_type, m.message
FROM SSISDB.catalog.operation_messages AS m
JOIN SSISDB.catalog.executions AS e ON e.execution_id=m.operation_id
WHERE e.folder_name=N'GoVentes_BI' AND e.project_name=N'GoVentes_Staging_ETL'
ORDER BY m.operation_message_id DESC;
GO
SELECT TOP (20) h.run_date,h.run_time,h.run_duration,h.run_status,h.message
FROM msdb.dbo.sysjobhistory h JOIN msdb.dbo.sysjobs j ON j.job_id=h.job_id
WHERE j.name=N'JOB_GoVentes_ETL' AND h.step_id=0 ORDER BY h.instance_id DESC;
