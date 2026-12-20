# GoVentes BI — Public technical specification (STD)

**Author: Doha Belghadi**

This public version documents the actual archived SSIS design and the reproducibility changes prepared for GitHub. The original academic STD is included as an anonymized reference copy in [reports](../reports); it describes the earlier implementation.

## 1. Technology and deployment

- SQL Server 2025 Developer on a local development instance; Visual Studio with SQL Server Integration Services extension.
- Windows integrated authentication, OLE DB connection managers to four databases on the same server; original local named instance retained as an editable default.
- SQL Server Agent + SSISDB for scheduling, execution and diagnostics, separate from data layers.
- Recreated source/bootstrap DDL, equivalent SQL-only runner, and static tests independent of SQL Server.

![Architecture](images/architecture.png)

## 2. Data contract

Source schemas are taken from the training SQL scripts. STG mirrors all 77 source columns in total plus one VARBINARY(32) RowHash per table. DWH contains the same attributes plus VersionID, IsCurrent, DateDebutValidite, DateFinValidite and DateChargementETL. Date boundaries use UTC in the improved SQL. One active version per natural key is enforced by a filtered unique index; closed history remains queryable.

| Table | Business key | Source rows |
|---|---|---:|
| branch | BRANCH_CODE | 29 |
| product | PRODUCT_NUMBER | 274 |
| retailer_contact | RETAILER_CONTACT_CODE | 847 |
| order_header | ORDER_NUMBER | 53,267 |
| order_details | ORDER_DETAIL_CODE | 446,024 |

STG row hashes use SHA2_256 over a deterministic JSON serialization including NULL attributes, preserving changes that simple string concatenation could obscure. The actual extraction expressions from the original Data Flow Tasks are also used by the SQL-only runner.

## 3. Control flow and execution

| Stage | Implementation |
|---|---|
| Purge_STG | Truncate five staging tables |
| Load_Staging | Five OLE DB source/destination data flows; derive RowHash in source query |
| Load_DataWarehouse | Five transaction-scoped close-and-insert SCD2 tasks |
| Load_DM | Four dimensions, Type 1 updates for business attribute dimensions and a contiguous date dimension |
| SQL_Load_FactSales | Resolve current dimension keys, synchronize order-line snapshot |

The archived package uses one-item Foreach containers; they organize fixed parallel tasks rather than dynamically iterating over the five tables. Success constraints enforce the order; the SQL-only runner executes tasks sequentially. Both are intended for a single writer, against a quiescent source snapshot.

## 4. History and datamart

![SCD2 lifecycle](images/scd2.png)

The improved task closes changed or disappeared active records before inserting staged keys without an active version. This avoids matching reappearing keys to inactive versions and is atomic per table. The current-state Datamart retains Type 1 dimension records, maps missing current lookups to -1, and refreshes facts with INSERT/UPDATE/DELETE using ORDER_DETAIL_CODE as a unique key. Historical order versions remain in the DWH. It does not provide historical point-in-time star joins.

![Datamart schema](images/star-schema.png)

## 5. Quality and error policy

- PKs at source/staging; filtered uniqueness in DWH; unique natural keys in dimensions and fact; non-null foreign keys in fact.
- Source-to-staging count checks fail the SCD task on incomplete copies.
- Reconciliation checks active warehouse key/hash sets, counts and per-order-line/aggregate monetary measures.
- SQL transactions roll back each failed stage/task; rerun the full pipeline after investigation. It is **not** a single atomic distributed ETL transaction.
- Unknown rows are created at initial schema setup; original reports already documented a missing product reference.
- No new rejected-row subsystem or app logging table is claimed; SQL Server/SSISDB diagnostic views are supplied.
- SQL Agent job is intentionally disabled until an authorized user checks connection configuration, permissions, catalog deployment and a successful local run.

## 6. Runtime acceptance plan

1. Fresh isolated instance: restore all five source tables and create empty STG/DWH/DM.
2. Run package manually; run reconciliation. Expect 446,024 facts, one unknown product lookup, no duplicate line keys, exact monetary agreement with the current source.
3. Rerun unchanged; expect stable active/history counts and unchanged sales facts.
4. On a disposable instance, use the optional rollback regression script to modify a branch and order quantity, test unchanged rerun and deletion/reappearance.
5. Build and deploy the SSIS project; inspect SSISDB status and SQL Agent logs.

The offline tests in this repository verify package SQL text and metadata, static constraints and exact dataset profiling. The updated SQL Server runtime, Visual Studio build, and SSISDB deployment remain local acceptance steps.
