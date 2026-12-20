# GoVentes BI — Public functional specification (SFD)

**Author: Doha Belghadi** · Master Big Data & Intelligent Systems

## Purpose and scope

Provide a decision-support database for analyzing sales, costs and margin from the five GoVentes commercial tables. Design the reporting layer at order-line grain; preserve successive source-row versions separately from the current analytical picture. This is the public portfolio summary of the academic project, not the original internal SFD. The full original academic SFD is included in [reports](../reports) as an anonymized reference copy.

## Stakeholder questions

- How do sales revenue, costs, quantities and margins vary over time?
- Which product types and brands contribute to revenue and profit?
- Which branch and country contribute most to activity?
- How can changes to a branch, retailer, product or order be traced?
- Are all source order lines represented in the Datamart without duplicates?

## Requirements

| ID | Requirement | Acceptance criterion |
|---|---|---|
| F01 | Load the five source tables | Source/staging row counts match for each table |
| F02 | Preserve source history | Changed and deleted active versions close; new or reappearing keys become active |
| F03 | Provide consistent dimensions | Unique natural keys, generated surrogate keys, explicit Unknown members |
| F04 | Represent every active order line | One FactSales row per ORDER_DETAIL_CODE, even when a lookup is missing |
| F05 | Compute sales metrics | TotalAmount = quantity × unit sale price; TotalCost = quantity × unit cost; Margin = amount − cost |
| F06 | Synchronize edited orders | Existing facts are refreshed; source deletions are removed from current Datamart while warehouse history remains |
| F07 | Report temporal/geographic/product aggregates | Calendar, branch, product and contact joins support analytical queries |
| F08 | Automate and monitor | SSIS execution status and SQL Agent job history are observable |

## Analytical model

Four dimensions (branch, product, retailer contact, date) describe each order line. Sales are additive; margin rate is a ratio of aggregated margin and revenue, not an average of row percentages. Missing dimension matches use key -1 in the improved design.

![Star schema](images/star-schema.png)

The original report recorded 446,024 fact rows and zero duplicate order-line keys. The package in this publication has an updated fact synchronization policy; its runtime acceptance criteria are listed in [technical specification](technical-specification.md) and the SQL reconciliation scripts.

## Out of scope

No deployed SSAS cube, Power BI dashboard, row-level security model, or production SLA is claimed. The source dataset is permission-cleared training data, not live commercial operations.
