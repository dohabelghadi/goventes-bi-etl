# GoVentes BI — End-to-End Sales Data Warehouse

**SQL Server · SSIS · SCD Type 2 · Dimensional modeling · Automated ETL**

Portfolio project by **Doha Belghadi** · [GitHub](https://github.com/dohabelghadi)

GoVentes BI transforms a commercial training database into a decision-support platform for sales, cost and margin analysis. It separates operational data, a staging zone, a historized data warehouse and a dimensional datamart; SQL Server Integration Services orchestrates the end-to-end pipeline. The project demonstrates the data engineering and business intelligence lifecycle from relational source extraction through analytical queries and scheduled processing.

This GitHub edition contains the complete permission-cleared source dataset, the SSIS project, executable SQL layer definitions, an equivalent SQL-only ETL runner, quality checks, architecture diagrams and public-facing documentation.

## Project at a glance

| Capability | Implementation |
|---|---|
| Source volume | **500,441 rows**, 5 relational source tables |
| Sales fact grain | **446,024 order lines**, unique ORDER_DETAIL_CODE in the archived dataset |
| Data architecture | Source → Staging → Historized DWH → Sales Datamart |
| Change history | SHA-256 RowHash, SCD Type 2, filtered unique active-key indexes |
| Dimensional model | 4 dimensions, 1 fact, surrogate keys and Unknown members |
| Orchestration | 5 sequential SSIS control-flow phases, 5 OLE DB data flows, SQL tasks |
| Scheduling | SSISDB catalog, SQL Server Agent daily 08:00 |
| Reproduction | Full source restore, layer DDL, SQL-only runner and reconciliation |
| Verification | Original execution screenshots; 7 passing offline repository/data tests |

## 1. Architecture

![GoVentes BI architecture](docs/images/architecture.png)

The project uses four logical databases on one local SQL Server development instance. The SSISDB catalog and msdb job history serve operational monitoring rather than acting as data processing layers.

1. **Source (`goventes`):** branch, product, retailer_contact, order_header and order_details.
2. **Staging (`GoVentes_STG`):** full refresh; natural-key uniqueness; SHA2-256 row fingerprint over JSON with explicit NULL values.
3. **Data warehouse (`GoVentes_DWH`):** five historized tables. A change closes the active version and creates a new version; removal closes the current version without losing history.
4. **Datamart (`GoVentes_DM`):** four analysis dimensions around FactSales. Current-state grain is one row per order detail.
5. **Operations:** scheduled SSISDB execution, job status, execution messages and source-to-target reconciliation.

Architecture source: [Graphviz DOT](docs/architecture.dot).

## 2. SSIS control flow

The archived SSIS package already organized the ETL into five success-constrained phases. The portfolio version retains its original layout and task names (including the historical MERGE_* names) while improving their embedded SQL.

| Phase | Actions |
|---|---|
| Purge_STG | Truncate five staging tables |
| Load_Staging | Extract five source snapshots with OLE DB, derive row hashes, copy into STG |
| Load_DataWarehouse | Five transaction-scoped SCD2 tasks |
| Load_DM | Refresh DimBranch, DimProduct, DimRetailerContact and DimDate |
| SQL_Load_FactSales | Build active-order-line snapshot and synchronize facts |

![Original successful SSIS execution](docs/images/ssis-success.png)

*Historical screenshot from the original academic project: completed data flows, warehouse loads, dimension loads and sales fact task. It is not an execution screenshot of the revised code.*

The Foreach containers contain fixed single-item enumerators; they are used here to organize tasks, not as a dynamic metadata-driven loop. Independent tasks in each phase may execute in parallel in SSIS; the portable SQL runner executes them in an explicit sequential order.

## 3. Dimensional model

![Sales star schema](docs/images/star-schema.png)

| Object | Grain / business key | Role |
|---|---|---|
| DimBranch | One branch / BRANCH_CODE | City, region, country |
| DimProduct | One product / PRODUCT_NUMBER | Type, brand, production cost, margin metadata |
| DimRetailerContact | One retailer contact / RETAILER_CONTACT_CODE | Contact and site attributes |
| DimDate | One calendar day / YYYYMMDD | Calendar and fiscal attributes |
| FactSales | One line / ORDER_DETAIL_CODE | Quantity, sales, cost and margin |

The Datamart uses generated surrogate keys; the date key represents YYYYMMDD. The new bootstrap reserves -1 in each dimension as an explicit technical Unknown member. A missing lookup does not silently remove an order line or produce a null foreign key.

### Measures

| Measure | Definition |
|---|---|
| Quantity | Source order-line quantity |
| TotalAmount | Quantity × UnitSalePrice |
| TotalCost | Quantity × UnitCost |
| Margin | TotalAmount − TotalCost |
| Margin rate | SUM(Margin) / SUM(TotalAmount) × 100 |

Monetary columns are stored as decimal(19,2); aggregates use SQL Server's widened decimal sums. Margin rate is a weighted aggregate ratio, not an average of row-level margins.

## 4. Change data processing — SCD Type 2

![SCD Type 2 version lifecycle](docs/images/scd2.png)

The five warehouse tables store source attributes and the following history metadata:

- **VersionID:** independent identity key for a version.
- **RowHash:** SHA-256 digest of source fields, including explicit NULL values.
- **IsCurrent:** active version marker.
- **DateDebutValidite / DateFinValidite:** validity interval; active rows have a NULL end.
- **DateChargementETL:** ETL load timestamp (UTC in the improved edition).

The original archive used MERGE patterns, but the branch task matched all historical versions by business key. The revised SQL first closes changed or deleted active rows, then inserts staged keys without an active version. Transaction-scoped operations and a filtered unique index protect against multiple active versions.

This retains warehouse history when facts are updated or removed from the current Datamart. It is a full-snapshot history design, not source-log CDC. Datamart dimension attributes are current-state Type 1; historical point-in-time dimensional joins are not implemented.

## 5. Data and verified results

### 5.1 Dataset profile (independently recomputed)

The five original training tables are included under [data/training](data/training). An offline Python profiler reads the SQL INSERT statements, checks natural-key uniqueness and calculates decimal-precision measures without running SQL Server.

| Source table | Rows | Unique natural keys |
|---|---:|---:|
| branch | 29 | 29 |
| product | 274 | 274 |
| retailer_contact | 847 | 847 |
| order_header | 53,267 | 53,267 |
| order_details | 446,024 | 446,024 |
| **Total** | **500,441** | **500,441** |

Order dates range from **12 January 2004 to 20 July 2007** (1,286 inclusive calendar dates). One order line references a product missing from the product source; no monetary inputs are missing. The improved model routes the missing product to the Unknown row.

| Archived dataset KPI | Measured value |
|---|---:|
| Revenue | 4,686,784,393.49 |
| Cost | 2,761,944,772.89 |
| Margin | 1,924,839,620.60 |
| Margin rate | 41.07% |

Values are in the dataset's monetary units; no currency is assumed. See [source-profile.json](docs/source-profile.json) for the exact machine-readable data profile.

### 5.2 Original SSIS execution evidence

![Original SQL Server row-count and duplicate checks](docs/images/historical-row-counts.png)

The original project report recorded 446,024 fact rows, 0 duplicate order-line keys, matching source/STG/active-DWH counts, and four consecutive scheduled successes in under 30 seconds. Those timings and screenshot counts belong to the original implementation, before the new schema and synchronization changes.

The original report documented a live-source revenue of 4,686,775,768.85 against a Datamart total of 4,686,784,393.49 (difference 8,624.64). The uploaded immutable source scripts independently reproduce the latter amount. The report attributed the difference to modified source order lines after insert-only loading; the improved FactSales task now updates changed facts and removes facts absent from the active snapshot. This change requires SQL Server runtime validation.

### 5.3 Annual sales analysis

| Year | Order lines | Revenue | Margin |
|---|---:|---:|---:|
| 2004 | 84,475 | 914,361,428.36 | 367,622,534.49 |
| 2005 | 119,664 | 1,159,195,590.16 | 468,683,691.65 |
| 2006 | 146,413 | 1,495,891,100.90 | 623,260,572.47 |
| 2007 (through July 20) | 95,472 | 1,117,336,274.07 | 465,272,821.99 |

![Original annual revenue and margin analysis](docs/images/historical-sales-analysis.png)

The 2007 data cover only part of the year, so they must not be interpreted as a calendar-year decline. SQL queries for revenue, margin, geographic and product analysis are in [sales_kpis.sql](sql/analytics/sales_kpis.sql).

## 6. Reproduce the project locally

### Requirements

- Windows with SQL Server 2025 Developer (original project target), SQL Server Management Studio and sqlcmd.
- For the SSIS route: Visual Studio with Integration Services Projects extension and compatible Microsoft OLE DB Driver for SQL Server providers. The archived solution uses `.slnx` and targets SQL Server 2025.
- For the SQL-only route: access to SQL Server, PowerShell and sqlcmd; Visual Studio and SSIS are not needed.
- For offline data checks: Python 3.10+ (standard library only).

**Use an isolated, fresh development instance.** The provided training restore scripts contain DROP TABLE statements. The bootstrap refuses to proceed if any of the four GoVentes databases already exist. Do not run it against a working course instance or production database. It does not silently delete existing databases.

### Step 1 — Restore source and create layers

Extract/clone the repository and open PowerShell from its root. Replace the server name with your isolated instance. For example:

```powershell
.\scripts\setup_training.ps1 -Server ".\DEVBI"
```

If your local self-signed dev instance requires it, add the optional `-TrustServerCertificate` switch; do not use this to bypass trusted-cert validation on remote or production systems. The launcher uses Windows integrated authentication and fails on SQL errors. Run only once; after a partially failed installation, inspect the created databases before deciding how to recover.

### Step 2 — Run ETL (choose one route)

**Route A — SQL-only reproducible runner**

```powershell
.\scripts\run_etl.ps1 -Server ".\DEVBI"
```

It runs full staging, five SCD2 scripts, four dimension loads, fact synchronization and reconciliation. Each phase must succeed before the next starts.

**Route B — Original SSIS project (improved task SQL)**

1. Open `ssis/GoVentes_BI/GoVentes_BI.slnx` in Visual Studio; open Package.dtsx.
2. In the connection manager area, configure **all four** OLE DB connections to your isolated SQL Server instance. The original package references `.\SQLEXPRESS` as a default string; do not assume that this named instance exists on your machine or supports Agent.
3. Verify OLE DB providers, refresh metadata if the designer requests it, and confirm the project's target SQL Server version and protection level (DontSaveSensitive).
4. Build and run the package manually; inspect the control flow for success.
5. Run [01_reconcile.sql](sql/validation/01_reconcile.sql) against the same instance in SSMS, or using sqlcmd. This checks source/STG/current DWH consistency, fact uniqueness and exact amounts.
6. If deploying: create SSISDB, deploy the newly built ISPAC to folder GoVentes_BI, run it manually from the catalog and review execution details before enabling its schedule.

The published SSIS XML was checked statically, not rebuilt in Visual Studio. Connection/provider/metadata adjustments may be necessary in your environment.

### Step 3 — Validate and analyze

Expected baseline from a fresh successful run of the improved schema, assuming the unchanged training dataset:

| Target object | Expected rows |
|---|---:|
| DimBranch | 30 (29 + Unknown) |
| DimProduct | 275 (274 + Unknown) |
| DimRetailerContact | 848 (847 + Unknown) |
| DimDate | 1,287 (1,286 + Unknown) |
| FactSales | 446,024 |
| Unknown product lookup | 1 |

The dimensions other than product have one additional technical member compared with the original screenshot. These are **expected** runtime results, not newly observed SQL Server output.

An unchanged rerun should not create extra warehouse versions or fact rows. The optional [rollback regression](sql/validation/02_regression_rollback.sql) tests a changed branch, modified fact, idempotent rerun, deletion and reappearance on a disposable instance. It uses SQLCMD includes and an outer rollback transaction; identity gaps may remain. Run from the repository root using sqlcmd -b, only after baseline ETL and without concurrent jobs.

### Step 4 — Schedule and monitor

After deployment, an authorized DBA can run [create_agent_job.sql](sql/deploy/create_agent_job.sql). The job is initially disabled for safety and will not overwrite an existing job. Confirm the execution identity, catalog permissions, project/connection settings and a manual success before enabling it. The schedule is daily at 08:00 in the server's local time. [monitoring.sql](sql/deploy/monitoring.sql) exposes recent SSISDB executions, diagnostic messages and job outcomes.

## 7. Offline tests and quality controls

Run without SQL Server:

```bash
python scripts/profile_source.py --output outputs/source-profile.json
python -m unittest discover -s tests -v
```

The seven tests verify the complete source dataset counts, unique keys and amounts; SSIS's five stage mappings by column name; package-to-SQL task synchronization; control-flow order; metadata sanitation; and static history/fact contracts. The GitHub Actions workflow is configured to run these offline checks on each push.

This is not a live SSIS integration test. The revised package, PowerShell runners, schema installer, SQL regression and Agent deployment need local SQL Server execution to establish runtime correctness.

## 8. Engineering improvements

| Original observation | Improved portfolio implementation |
|---|---|
| STG/DWH/DM DDL absent from the archive | Explicit database, table, key and index creation scripts |
| Branch logic matched inactive history | Transactional close-and-insert SCD2 for all five tables |
| Insert-only fact load documented stale revenue | Update/insert/delete synchronization at order-line grain |
| Missing product could produce null fact FK | Four explicit Unknown members and non-null FKs |
| User-key protection and local machine metadata | Sanitized project metadata and DontSaveSensitive |
| Build output and duplicate source ZIP in archive | Retain source assets only; ignore build output |
| Manual analytical checks | Reconciliation, independent profiler, test suite and configured CI |
| Internal course reports | Public-facing report, SFD and STD; historical screenshots |

## 9. Project structure

```text
goventes-bi-etl/
├── data/training/             # Complete original source SQL
├── ssis/GoVentes_BI/          # SSIS solution, project and package
├── sql/
│   ├── setup/                 # Guarded bootstrap and BI schema
│   ├── etl/                   # Reviewable task SQL and standalone staging
│   ├── validation/            # Reconciliation / optional regression
│   ├── analytics/             # Sales KPIs
│   └── deploy/                # Optional Agent job and catalog monitoring
├── scripts/
│   ├── setup_training.ps1
│   ├── run_etl.ps1
│   └── profile_source.py
├── tests/                     # Offline source and project tests
├── docs/                      # Architecture, figures, report, SFD, STD, audit
└── .github/workflows/validate.yml
```

## 10. Documentation and limitations

- [Public project report](docs/project-report.md)
- [Functional specification (SFD)](docs/functional-specification.md)
- [Technical specification (STD)](docs/technical-specification.md)
- [Technical audit](docs/audit.md)
- [Source dataset notes](data/README.md)

A single ETL writer and quiescent source snapshot are assumed. ETL phases use local transactions rather than a single distributed transaction; investigate a failed phase, then rerun the pipeline. No application rejection-table subsystem, SSAS cube, Power BI report or production deployment is claimed. Original historical results and new offline verification are distinguished throughout.

## Author

**Doha Belghadi**  
Master Big Data & Intelligent Systems  
[GitHub — dohabelghadi](https://github.com/dohabelghadi)

The original source dataset is included with permission confirmed by the project owner. The original three academic reports identify Doha Belghadi; their internal versions are not redistributed. Public documentation and historical evidence excerpts are included instead.
