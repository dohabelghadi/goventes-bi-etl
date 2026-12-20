# GoVentes BI — Public project report

**Doha Belghadi** · Master Big Data & Intelligent Systems

## Objective

Design a reproducible business intelligence pipeline for the GoVentes training database, separating operational storage, staging, historized storage and a sales-oriented dimensional model. Use SSIS for orchestration, SQL Server for integration and analytics, and SQL Server Agent for scheduled execution.

## Implementation and recorded results

The full original French project report is included in [reports](../reports). The original academic project used five source tables, a full staging refresh, SCD2 processing of all five source tables and a four-dimension Datamart. The original report documented successful execution of SSIS tasks, deployment to SSISDB, and a daily 08:00 schedule.

![Original successful SSIS execution](images/ssis-success.png)

The original report recorded 446,024 facts, no duplicate line keys, and four consecutive planned successes under 30 seconds. The local version used one technical Unknown Product member and nullable dimension references. The historical screenshot below is from that implementation.

![Original SSMS fact and dimension checks](images/historical-row-counts.png)

The original report also documented a discrepancy between the later live source and insert-only fact totals (8,624.64). This motivated the revised ingestion logic: refresh changed facts, insert new facts and remove deleted facts from the current snapshot, while retaining warehouse history.

## Offline validation of the archived dataset

Independent processing of the uploaded training INSERT scripts confirms 500,441 total source rows, 446,024 unique order lines, 1,286 calendar days (12 January 2004 through 20 July 2007), one absent product reference and no missing monetary inputs. The archived source profile records revenue 4,686,784,393.49, cost 2,761,944,772.89, margin 1,924,839,620.60 and margin rate 41.07%. These figures are training-data monetary units; no specific currency has been assumed.

![Original annual analysis figure](images/historical-sales-analysis.png)

The 2007 interval ends in July; do not compare it to complete calendar years without qualification. See the machine-readable [source profile](source-profile.json) for exact annual values and [audit](audit.md) for the discrepancy between archived and live-source evidence.

## Portfolio edition

Recreated SQL layer schemas, corrected SCD2 and current-state fact synchronization, fixed Unknown-member handling, sanitized project metadata, documented standalone SQL execution, added quality checks and operational scripts, and configured static CI. The original report/screenshot evidence concerns the original implementation, while the revised implementation needs SQL Server/SSIS runtime acceptance on a local development instance. The project owner successfully built the revised solution in Visual Studio on 20 December 2026 (1 succeeded, 0 errors, 0 warnings).

## Conclusion

The project demonstrates ETL design and orchestration, dimensional modeling, SCD2 lifecycle management, sales analysis and operational monitoring. The complete training dataset and reviewable SQL/SSIS sources support local reproduction; no real-world deployment or performance claim is inferred from the offline validation.
