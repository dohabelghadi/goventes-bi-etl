-- OPTIONAL: run only after a successful baseline ETL, on a disposable instance.
-- Execute from repository root using sqlcmd -b -S <server> -E -i sql/validation/02_regression_rollback.sql.
-- An outer transaction rolls back changes, including nested ETL commits.
-- Do not execute concurrently with SSIS/Agent or from SSMS unless SQLCMD Mode is enabled.
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
SELECT TOP (1) * INTO #OriginalBranch FROM goventes.dbo.branch ORDER BY BRANCH_CODE;
SELECT TOP (1) ORDER_DETAIL_CODE, QUANTITY INTO #OriginalDetail
 FROM goventes.dbo.order_details WHERE QUANTITY IS NOT NULL ORDER BY ORDER_DETAIL_CODE;
SELECT b.BRANCH_CODE, COUNT_BIG(*) AS VersionCount INTO #BeforeHistory
 FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE
 GROUP BY b.BRANCH_CODE;
IF NOT EXISTS (SELECT 1 FROM #BeforeHistory) THROW 51020, 'Run baseline ETL first.', 1;
UPDATE b SET CITY=CASE WHEN b.CITY=N'ETL_TEST_CITY' THEN N'ETL_TEST_CITY_2' ELSE N'ETL_TEST_CITY' END
 FROM goventes.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE;
UPDATE d SET QUANTITY=d.QUANTITY+1 FROM goventes.dbo.order_details d
 JOIN #OriginalDetail o ON d.ORDER_DETAIL_CODE=o.ORDER_DETAIL_CODE;
GO
:r sql/etl/11_stage_snapshot.sql
GO
:r sql/etl/20_scd2_branch.sql
GO
:r sql/etl/20_scd2_order_details.sql
GO
:r sql/etl/30_dim_branch.sql
GO
:r sql/etl/40_fact_sales.sql
GO
:r sql/validation/01_reconcile.sql
GO
IF NOT EXISTS (SELECT 1 FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE
 WHERE b.IsCurrent=1 AND b.CITY LIKE N'ETL_TEST_CITY%')
 THROW 51021, 'Changed branch did not activate a new version.', 1;
IF (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE)
 <> (SELECT VersionCount+1 FROM #BeforeHistory)
 THROW 51022, 'Unexpected version count after branch change.', 1;
IF NOT EXISTS (SELECT 1 FROM GoVentes_DM.dbo.FactSales f JOIN #OriginalDetail o ON f.ORDER_DETAIL_CODE=o.ORDER_DETAIL_CODE
 WHERE f.Quantity=o.QUANTITY+1)
 THROW 51023, 'Existing fact was not refreshed.', 1;
GO
-- Re-run unchanged SCD and fact tasks; assert no further version insertion.
:r sql/etl/20_scd2_branch.sql
GO
:r sql/etl/20_scd2_order_details.sql
GO
:r sql/etl/40_fact_sales.sql
GO
IF (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE)
 <> (SELECT VersionCount+1 FROM #BeforeHistory)
 THROW 51024, 'Unchanged snapshot produced duplicate version.', 1;
GO
-- Deletion and reappearance of the same business key.
DELETE b FROM goventes.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE;
GO
:r sql/etl/11_stage_snapshot.sql
GO
:r sql/etl/20_scd2_branch.sql
GO
IF EXISTS (SELECT 1 FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE WHERE b.IsCurrent=1)
 THROW 51025, 'Deleted branch still active.', 1;
INSERT INTO goventes.dbo.branch SELECT * FROM #OriginalBranch;
GO
:r sql/etl/11_stage_snapshot.sql
GO
:r sql/etl/20_scd2_branch.sql
GO
IF (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE WHERE b.IsCurrent=1)<>1
 THROW 51026, 'Reappearing branch missing active version.', 1;
IF (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.branch b JOIN #OriginalBranch o ON b.BRANCH_CODE=o.BRANCH_CODE)
 <> (SELECT VersionCount+2 FROM #BeforeHistory)
 THROW 51027, 'Reappearing branch did not preserve both old versions.', 1;
ROLLBACK TRANSACTION;
PRINT 'Regression passed; source, history, facts and staging data changes rolled back. Identity gaps may remain.';
GO
