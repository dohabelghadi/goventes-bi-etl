-- Optional; DBA executes after deploying the SSIS project to SSISDB/GoVentes_BI.
-- Schedule is disabled until explicitly enabled; never replaces an existing job.
USE msdb;
GO
IF DB_ID(N'SSISDB') IS NULL
 THROW 51010, 'Create SSISDB and deploy the project first.', 1;
IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name=N'JOB_GoVentes_ETL')
 THROW 51011, 'Job already exists. Review manually; no changes were made.', 1;
IF NOT EXISTS (SELECT 1 FROM SSISDB.catalog.projects AS p
 JOIN SSISDB.catalog.folders AS f ON p.folder_id=f.folder_id
 WHERE f.name=N'GoVentes_BI' AND p.name=N'GoVentes_Staging_ETL')
 THROW 51012, 'Deploy SSISDB/GoVentes_BI/GoVentes_Staging_ETL first.', 1;
SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRANSACTION;
 DECLARE @JobId UNIQUEIDENTIFIER;
 EXEC msdb.dbo.sp_add_job @job_name=N'JOB_GoVentes_ETL', @enabled=0,
   @description=N'GoVentes BI daily SSIS execution; enable after verifying service account permissions and connections.', @job_id=@JobId OUTPUT;
 EXEC msdb.dbo.sp_add_jobstep @job_id=@JobId, @step_name=N'Execute_GoVentes_ETL',
 @subsystem=N'TSQL', @database_name=N'SSISDB', @command=N'
 DECLARE @ExecutionID BIGINT;
 EXEC catalog.create_execution @folder_name=N''GoVentes_BI'', @project_name=N''GoVentes_Staging_ETL'',
   @package_name=N''Package.dtsx'', @execution_id=@ExecutionID OUTPUT;
 EXEC catalog.set_execution_parameter_value @execution_id=@ExecutionID, @object_type=50,
    @parameter_name=N''SYNCHRONIZED'', @parameter_value=1;
 EXEC catalog.start_execution @execution_id=@ExecutionID;
 IF NOT EXISTS (SELECT 1 FROM catalog.executions WHERE execution_id=@ExecutionID AND status=7)
   THROW 51013, ''GoVentes SSIS execution did not succeed. Inspect SSISDB messages.'', 1;';
 EXEC msdb.dbo.sp_add_jobschedule @job_id=@JobId,@name=N'Daily_GoVentes_08AM',
   @freq_type=4,@freq_interval=1,@active_start_time=080000;
 EXEC msdb.dbo.sp_add_jobserver @job_id=@JobId;
 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
GO
-- After a successful local/manual run and security review:
-- EXEC msdb.dbo.sp_update_job @job_name=N'JOB_GoVentes_ETL', @enabled=1;
