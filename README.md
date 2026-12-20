# GoVentes BI — End-to-End Sales Data Warehouse

**SQL Server · SSIS · SCD Type 2 · Dimensional modeling · Automated ETL**

Portfolio project by **Doha Belghadi** · [GitHub](https://github.com/dohabelghadi)

GoVentes BI transforms a commercial training database into a decision-support platform for sales, cost and margin analysis. It separates operational data, a staging zone, a historized data warehouse and a dimensional datamart; SQL Server Integration Services orchestrates the end-to-end pipeline. The project demonstrates the data engineering and business intelligence lifecycle from relational source extraction through analytical queries and scheduled processing.

This GitHub edition contains the complete permission-cleared source dataset, the SSIS project, executable SQL layer definitions, an equivalent SQL-only ETL runner, quality checks, architecture diagrams, complete French academic reports (with local workstation identifiers anonymized), and updated engineering documentation.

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
| Verification | Original SSIS runtime evidence; successful revised Visual Studio build; 7 passing offline repository/data tests |

## Contents

- [Architecture and source model](#1-architecture)
- [SSIS control flow and staging](#2-ssis-control-flow)
- [Dimensional model and financial measures](#3-dimensional-model)
- [Change processing and SCD Type 2](#4-change-data-processing--scd-type-2)
- [Dataset and results](#5-data-and-verified-results)
- [Reproduction and scheduling](#6-reproduce-the-project-locally)
- [Verification and quality controls](#7-offline-tests-and-quality-controls)
- [Engineering improvements](#8-engineering-improvements)
- [Repository structure](#9-project-structure)
- [Full academic reports and limitations](#10-documentation-and-limitations)

## 1. Architecture

![GoVentes BI architecture](docs/images/architecture.png)

The project uses four logical databases on one local SQL Server development instance. The SSISDB catalog and msdb job history serve operational monitoring rather than acting as data processing layers.

1. **Source (`goventes`):** branch, product, retailer_contact, order_header and order_details.
2. **Staging (`GoVentes_STG`):** full refresh; natural-key uniqueness; SHA2-256 row fingerprint over JSON with explicit NULL values.
3. **Data warehouse (`GoVentes_DWH`):** five historized tables. A change closes the active version and creates a new version; removal closes the current version without losing history.
4. **Datamart (`GoVentes_DM`):** four analysis dimensions around FactSales. Current-state grain is one row per order detail.
5. **Operations:** scheduled SSISDB execution, job status, execution messages and source-to-target reconciliation.

Architecture source: [Graphviz DOT](docs/architecture.dot).

### 1.1 Business problem and technical choices

A normalized operational database is suited to recording individual commercial transactions; it is less convenient for repeated aggregation across product, location, date and retailer. GoVentes creates a dedicated analytical store without modifying the structure of the operational tables. The pipeline handles repeatable loading, preservation of changes, missing dimension lookups, integrity and operational traceability.

| Layer | Design choice | Why |
|---|---|---|
| Operational source | Relational order header/detail model | Preserves commercial entities and transaction grain |
| Staging | Full extraction with deterministic SHA-256 RowHash | Isolates source reads from warehouse transformations |
| Warehouse | Versioned tables with effective dates and active marker | Retains prior source records and detects lifecycle changes |
| Datamart | Star schema with surrogate keys | Simplifies reusable sales aggregations |
| Integration | SSIS OLE DB sources/destinations and Execute SQL tasks | Separates data movement, transformation and phase orchestration |
| Operations | SSISDB logging and SQL Server Agent schedule | Supports traceability and repeatability |

### 1.2 Operational data model

The source deliberately remains close to the training database rather than replacing it with fabricated examples.

| Relationship | Join | Meaning |
|---|---|---|
| Branch → order header | BRANCH_CODE = SALES_BRANCH_CODE | Branch associated with a sale |
| Retailer contact → order header | RETAILER_CONTACT_CODE | Customer-side retail contact |
| Order header → order details | ORDER_NUMBER | A single order can have many line items |
| Product → order details | PRODUCT_NUMBER | Product referenced by each line |

The line-level natural key is ORDER_DETAIL_CODE, distinct from ORDER_NUMBER. Counting FactSales rows yields line-item volume, not the number of orders; a distinct count of ORDER_NUMBER is necessary for order volume. The date and branch/contact relationships are recovered from the header, while quantity, price, cost and product come from the detail.

Source schema and inserts: [training database](data/training) · Layer DDL: [01_create_layers.sql](sql/setup/01_create_layers.sql).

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

### 2.1 Data flow design

Each of the five data flows connects an OLE DB Source (database goventes) to an OLE DB Destination (GoVentes_STG). The source query selects business columns and computes RowHash in SQL Server; no external Python preprocessing or external API is needed. Destination column mappings are checked by name; primary keys enforce the natural-key grain.

| Data flow | Destination | Business key |
|---|---|---|
| Data Flow Task_branch | STG.dbo.branch | BRANCH_CODE |
| Data Flow Task_contact | STG.dbo.retailer_contact | RETAILER_CONTACT_CODE |
| Data Flow Task_details | STG.dbo.order_details | ORDER_DETAIL_CODE |
| Data Flow Task_header | STG.dbo.order_header | ORDER_NUMBER |
| Data Flow Task_product | STG.dbo.product | PRODUCT_NUMBER |

The purge phase truncates five staging tables before loading a new snapshot. Success precedence constraints prevent downstream warehouse and sales tasks from starting when an upstream SSIS phase fails. The standalone SQL runner implements the same column selections and row hashes and runs phase scripts in sequence. TRUNCATE is used only for transient staging, not for warehouse history. All source relations must be complete and stable during the refresh.

### 2.2 Hash-based change detection

RowHash is a binary 32-byte SHA-256 digest of ordered source column values. Explicit NULLs and JSON field names avoid ambiguous concatenations (for example, two consecutive text attributes containing different splits of the same string). A conceptual example, shortened to three branch attributes:

~~~sql
HASHBYTES('SHA2_256', (
    SELECT b.BRANCH_CODE, b.CITY, b.COUNTRY_CODE
    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES
))
~~~

The actual expression hashes every mapped source attribute, not just those three. Compare the digest of the staged row with the current warehouse version; identical digests mean no detected change. Hashing detects snapshot differences, not individual source transactions between two loads.

Implementation: [11_stage_snapshot.sql](sql/etl/11_stage_snapshot.sql) and the corresponding OLE DB source SQL in [Package.dtsx](ssis/GoVentes_BI/GoVentes_Staging_ETL/Package.dtsx).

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

### 3.1 Grain, keys and dimension loading

The star schema chooses one fact row per order line. Numeric surrogate keys separate analytical joins from source business identifiers. DimDate is generated for every calendar day between the earliest and latest active order dates; the date key is computed from a calendar date as YYYYMMDD. The warehouse keeps complete source-row versions, while the datamart dimensions update existing members' descriptive attributes in place.

- DimBranch, DimProduct and DimRetailerContact use Type 1 update/insert semantics keyed by the source identifier; a new key receives an identity surrogate key.
- The calendar dimension supports consistent year/month/day grouping.
- Unknown members have surrogate key -1, explicitly seeded by the schema bootstrap. A LEFT JOIN and COALESCE preserve an order line when its parent/reference is missing; the fact foreign key still references a real dimension row.
- Unique constraints prevent duplicate business members and duplicate order details. Foreign keys enforce relationships between FactSales and the four dimensions.

Historical DWH changes and Type 1 current dimensions serve different purposes. The datamart does not preserve historical dimension attributes as of each order date.

### 3.2 Fact construction

The sales fact SQL starts with active DWH order_details, left-joins active order headers and lookup sources, retrieves dimension surrogate keys and computes financial measures. Its temporary table #FactSource is indexed uniquely on ORDER_DETAIL_CODE. Synchronization then:

1. Updates existing fact keys only if the selected attributes or measures differ (EXCEPT comparison, including NULL semantics).
2. Inserts keys not present in FactSales.
3. Deletes fact keys absent from the current snapshot, retaining the underlying row history in DWH.

This is a synchronized current-state fact, not an append-only fact table. A source correction can change a previous analytical value without duplicating order lines.

Implementation: [40_fact_sales.sql](sql/etl/40_fact_sales.sql), [dimension scripts](sql/etl) and [02_create_datamart.sql](sql/setup/02_create_datamart.sql).

### 3.3 Measures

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

### 4.1 Version lifecycle and invariants

| Situation | Warehouse action |
|---|---|
| First occurrence of a key | Insert a current row, start = UTC load time, end = NULL |
| Existing key, identical RowHash | Leave active version unchanged |
| Existing key, different RowHash | Close current version at load time; insert a new current version |
| Key absent from full source snapshot | Close current version without creating a replacement |
| Previously deleted key reappears | Insert a new current version without modifying older history |

For example, imagine a branch whose city changes from A to B. The existing A record keeps its original start date and receives an end date; the B record has the same business key, a new VersionID and the new load timestamp. If B disappears on a later complete snapshot, both records remain historically available, but neither is active. Reappearance creates another VersionID.

Each task checks source/staging row counts before modifying the warehouse. UPDATE with a LEFT JOIN closes changed or missing current rows; INSERT WHERE NOT EXISTS creates current versions for new or newly closed keys. TRY/CATCH, XACT_ABORT and transactions guard against a partial history update in one task. A filtered unique index on the business key WHERE IsCurrent = 1 enforces at most one active version.

### 4.2 Reliability and performance design

| Mechanism | Role |
|---|---|
| Natural-key STG primary keys | Reject duplicated snapshot keys |
| SHA-256 attribute fingerprint | Avoid full attribute-by-attribute warehouse change comparisons |
| Filtered unique active DWH index | Enforce current-version uniqueness and support active lookup |
| Version and effective-date columns | Preserve change history for auditing |
| Unique fact-source and fact grain | Reject accidental fan-out during dimensional joins |
| Decimal measures | Avoid floating-point financial aggregation errors |
| Transactional tasks and fail-fast SQL runner | Prevent partial updates within a task and stop downstream steps on errors |

These are design and correctness features, not a new measured speed benchmark. This is full-snapshot refresh, not incremental source extraction or streaming CDC.

Implementation: [SCD2 branch task](sql/etl/20_scd2_branch.sql), [all ETL tasks](sql/etl).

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

The original project report recorded 446,024 fact rows, 0 duplicate order-line keys, matching source/STG/active-DWH counts, and four consecutive successful executions in under 30 seconds in the selected catalog report. Those timings and screenshot counts belong to the original implementation, before the new schema and synchronization changes.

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

**Local build verified (20 December 2026):** Doha Belghadi opened and built the revised project in Visual Studio. The build reported 1 successful project, 0 errors, 0 warnings and generated GoVentes_Staging_ETL.ispac. Build success validates compilation/packaging, not execution against SQL Server. A fresh end-to-end run of the revised package and reconciliation remain to be performed on an isolated instance.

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

### 6.1 Operational lifecycle

Visual Studio authors and builds the Integration Services project. The ISPAC is a deployment artifact, not editable source and not required in Git. Deploy it to SSISDB; the catalog stores execution information and messages. SQL Server Agent invokes the deployed package according to its schedule; msdb records job history. SSMS supports SQL execution, administration and monitoring.

The original academic reports document a daily 08:00 job and four successful executions in the selected monitoring period. In the GitHub version, the deployment script creates a disabled job to avoid unintended execution until connections and permissions are confirmed.

Manual verification order: connection checks → manual catalog run → catalog execution report → source/target reconciliation → Agent schedule. Avoid concurrent ETL writers and source changes during a snapshot.

## 7. Offline tests and quality controls

Run without SQL Server:

```bash
python scripts/profile_source.py --output outputs/source-profile.json
python -m unittest discover -s tests -v
```

The seven tests verify the complete source dataset counts, unique keys and amounts; SSIS's five stage mappings by column name; package-to-SQL task synchronization; control-flow order; metadata sanitation; and static history/fact contracts. The GitHub Actions workflow is configured to run these offline checks on each push.

### 7.1 Acceptance criteria and regression scenarios

| Check | Required behavior | Evidence |
|---|---|---|
| Complete source extraction | Source, staging and active DWH counts match individually | 01_reconcile.sql |
| Row identity and attributes | Natural keys and RowHash match staged versus active DWH records | 01_reconcile.sql |
| Sales grain | Fact COUNT equals source detail COUNT; key unique | Reconciliation and unique index |
| Financial correctness | Per-line quantity, revenue, cost and margin match; aggregate revenue and cost match exactly | 01_reconcile.sql |
| Missing references | Line preserved with technical Unknown lookup | Expected Unknown product count = 1 |
| Idempotency | Repeated unchanged execution adds neither warehouse versions nor duplicate facts | 02_regression_rollback.sql |
| Update, delete and reappearance | History versions change correctly and current facts synchronize | 02_regression_rollback.sql |

### 7.2 Verification status

| Evidence | Status |
|---|---|
| Archived source profiling and seven offline tests | Passed |
| Original academic SSIS execution, row counts and monitoring | Documented in original reports/screenshots |
| Revised SSIS solution build | Passed on 20 December 2026 (1 succeeded; 0 errors; 0 warnings) |
| Revised live ETL, SQL reconciliation, rollback regression and Agent deployment | Pending fresh isolated SQL Server execution |

Offline tests and a successful Visual Studio build are not substitutes for integration tests. No new runtime-performance figure is claimed.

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
| Original academic course documents | Full anonymized Word reports, alongside current Markdown specifications and historical screenshots |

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
├── docs/                      # Architecture, figures, current Markdown specs, audit
├── reports/                   # Three full original French Word documents
└── .github/workflows/validate.yml
```

## 10. Documentation and limitations

### 10.1 Complete academic deliverables (French)

All three original Word documents are included, preserving their sections, tables, screenshots, SQL snippets and academic results. Local machine/account identifiers in text and selected screenshot labels were anonymized; no co-author was removed. The documents reflect the **original academic implementation**, including limitations and workarounds, before the portfolio engineering revisions.

| Document | Contents |
|---|---|
| [Rapport de projet (.docx)](reports/GoVentes_BI_Rapport_Belghadi_Doha.docx) | End-to-end project narrative, architecture, SSIS design, historical execution, results and interpretation |
| [Spécifications fonctionnelles détaillées — SFD (.docx)](reports/GoVentes_BI_SFD_Belghadi_Doha.docx) | Business needs, requirements, scope, KPIs, rules and acceptance criteria |
| [Spécifications techniques détaillées — STD (.docx)](reports/GoVentes_BI_STD_Belghadi_Doha.docx) | Physical environment, data mappings, SQL algorithms, SSIS tasks, deployment, security and monitoring |

See [report notes](reports/README.md) for provenance. The original internal-use classification in the STD is retained; it should not be treated as institutional authorization for public redistribution.

### 10.2 Current portfolio documentation

- [Public project report](docs/project-report.md)
- [Functional specification (SFD)](docs/functional-specification.md)
- [Technical specification (STD)](docs/technical-specification.md)
- [Technical audit](docs/audit.md)
- [Source dataset notes](data/README.md)
- [Data profile](docs/source-profile.json)

### 10.3 Limitations

A single ETL writer and quiescent source snapshot are assumed. ETL phases use local transactions rather than a single distributed transaction; investigate a failed phase, then rerun the pipeline. No application rejection-table subsystem, SSAS cube, Power BI report or production deployment is claimed. Original historical results, the revised build and new offline verification are distinguished throughout.

## Author

**Doha Belghadi**  
Master Big Data & Intelligent Systems  
[GitHub — dohabelghadi](https://github.com/dohabelghadi)

The original source dataset is included with permission confirmed by the project owner. The three original academic documents identify Doha Belghadi as author and retain the academic supervisor attribution. The updated repository includes sanitized copies at the project owner’s request.
