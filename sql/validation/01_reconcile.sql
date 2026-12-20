-- Run after ETL. Fails on row count, current-state, grain or monetary divergence.
SET NOCOUNT ON;

SELECT N'branch' AS TableName,
 (SELECT COUNT_BIG(*) FROM goventes.dbo.[branch]) AS SourceRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[branch]) AS StagingRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[branch] WHERE IsCurrent=1) AS CurrentRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[branch] WHERE IsCurrent=0) AS HistoricalRows;
IF (SELECT COUNT_BIG(*) FROM goventes.dbo.[branch]) <> (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[branch])
 OR (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[branch]) <> (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[branch] WHERE IsCurrent=1)
 THROW 51002, 'Count mismatch: branch.', 1;
IF EXISTS (
 SELECT [BRANCH_CODE], RowHash FROM GoVentes_STG.dbo.[branch]
 EXCEPT SELECT [BRANCH_CODE], RowHash FROM GoVentes_DWH.dbo.[branch] WHERE IsCurrent=1
)
 THROW 51003, 'Active source hash mismatch: branch.', 1;

SELECT N'product' AS TableName,
 (SELECT COUNT_BIG(*) FROM goventes.dbo.[product]) AS SourceRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[product]) AS StagingRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[product] WHERE IsCurrent=1) AS CurrentRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[product] WHERE IsCurrent=0) AS HistoricalRows;
IF (SELECT COUNT_BIG(*) FROM goventes.dbo.[product]) <> (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[product])
 OR (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[product]) <> (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[product] WHERE IsCurrent=1)
 THROW 51002, 'Count mismatch: product.', 1;
IF EXISTS (
 SELECT [PRODUCT_NUMBER], RowHash FROM GoVentes_STG.dbo.[product]
 EXCEPT SELECT [PRODUCT_NUMBER], RowHash FROM GoVentes_DWH.dbo.[product] WHERE IsCurrent=1
)
 THROW 51003, 'Active source hash mismatch: product.', 1;

SELECT N'retailer_contact' AS TableName,
 (SELECT COUNT_BIG(*) FROM goventes.dbo.[retailer_contact]) AS SourceRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[retailer_contact]) AS StagingRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[retailer_contact] WHERE IsCurrent=1) AS CurrentRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[retailer_contact] WHERE IsCurrent=0) AS HistoricalRows;
IF (SELECT COUNT_BIG(*) FROM goventes.dbo.[retailer_contact]) <> (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[retailer_contact])
 OR (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[retailer_contact]) <> (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[retailer_contact] WHERE IsCurrent=1)
 THROW 51002, 'Count mismatch: retailer_contact.', 1;
IF EXISTS (
 SELECT [RETAILER_CONTACT_CODE], RowHash FROM GoVentes_STG.dbo.[retailer_contact]
 EXCEPT SELECT [RETAILER_CONTACT_CODE], RowHash FROM GoVentes_DWH.dbo.[retailer_contact] WHERE IsCurrent=1
)
 THROW 51003, 'Active source hash mismatch: retailer_contact.', 1;

SELECT N'order_header' AS TableName,
 (SELECT COUNT_BIG(*) FROM goventes.dbo.[order_header]) AS SourceRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_header]) AS StagingRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[order_header] WHERE IsCurrent=1) AS CurrentRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[order_header] WHERE IsCurrent=0) AS HistoricalRows;
IF (SELECT COUNT_BIG(*) FROM goventes.dbo.[order_header]) <> (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_header])
 OR (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_header]) <> (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[order_header] WHERE IsCurrent=1)
 THROW 51002, 'Count mismatch: order_header.', 1;
IF EXISTS (
 SELECT [ORDER_NUMBER], RowHash FROM GoVentes_STG.dbo.[order_header]
 EXCEPT SELECT [ORDER_NUMBER], RowHash FROM GoVentes_DWH.dbo.[order_header] WHERE IsCurrent=1
)
 THROW 51003, 'Active source hash mismatch: order_header.', 1;

SELECT N'order_details' AS TableName,
 (SELECT COUNT_BIG(*) FROM goventes.dbo.[order_details]) AS SourceRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_details]) AS StagingRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[order_details] WHERE IsCurrent=1) AS CurrentRows,
 (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[order_details] WHERE IsCurrent=0) AS HistoricalRows;
IF (SELECT COUNT_BIG(*) FROM goventes.dbo.[order_details]) <> (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_details])
 OR (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_details]) <> (SELECT COUNT_BIG(*) FROM GoVentes_DWH.dbo.[order_details] WHERE IsCurrent=1)
 THROW 51002, 'Count mismatch: order_details.', 1;
IF EXISTS (
 SELECT [ORDER_DETAIL_CODE], RowHash FROM GoVentes_STG.dbo.[order_details]
 EXCEPT SELECT [ORDER_DETAIL_CODE], RowHash FROM GoVentes_DWH.dbo.[order_details] WHERE IsCurrent=1
)
 THROW 51003, 'Active source hash mismatch: order_details.', 1;

DECLARE @SourceRevenue DECIMAL(38,2), @SourceCost DECIMAL(38,2);
SELECT @SourceRevenue=SUM(CAST(QUANTITY*UNIT_SALE_PRICE AS DECIMAL(19,2))),
       @SourceCost=SUM(CAST(QUANTITY*UNIT_COST AS DECIMAL(19,2)))
FROM goventes.dbo.order_details;
DECLARE @FactRevenue DECIMAL(38,2), @FactCost DECIMAL(38,2), @FactMargin DECIMAL(38,2);
SELECT @FactRevenue=SUM(TotalAmount), @FactCost=SUM(TotalCost), @FactMargin=SUM(Margin)
FROM GoVentes_DM.dbo.FactSales;
IF (SELECT COUNT_BIG(*) FROM goventes.dbo.order_details) <> (SELECT COUNT_BIG(*) FROM GoVentes_DM.dbo.FactSales)
 THROW 51004, 'Sales fact row count mismatch.', 1;
IF EXISTS (
 SELECT ORDER_DETAIL_CODE, QUANTITY, CAST(QUANTITY*UNIT_SALE_PRICE AS DECIMAL(19,2)), CAST(QUANTITY*UNIT_COST AS DECIMAL(19,2)), CAST(QUANTITY*(UNIT_SALE_PRICE-UNIT_COST) AS DECIMAL(19,2))
 FROM goventes.dbo.order_details
 EXCEPT SELECT ORDER_DETAIL_CODE, Quantity, TotalAmount, TotalCost, Margin FROM GoVentes_DM.dbo.FactSales
)
 THROW 51005, 'Fact grain or monetary measure mismatch.', 1;
IF EXISTS (
 SELECT @SourceRevenue,@SourceCost
 EXCEPT SELECT @FactRevenue,@FactCost
) THROW 51006, 'Source and DM totals differ.', 1;
SELECT COUNT_BIG(*) AS FactRows, COUNT_BIG(DISTINCT ORDER_DETAIL_CODE) AS UniqueOrderLines,
 SUM(CASE WHEN sk_Product=-1 THEN 1 ELSE 0 END) AS UnknownProduct,
 SUM(CASE WHEN sk_Branch=-1 THEN 1 ELSE 0 END) AS UnknownBranch,
 SUM(CASE WHEN sk_RetailerContact=-1 THEN 1 ELSE 0 END) AS UnknownContact,
 SUM(CASE WHEN sk_Date=-1 THEN 1 ELSE 0 END) AS UnknownDate,
 @SourceRevenue AS SourceRevenue,@FactRevenue AS FactRevenue,@FactCost AS FactCost,@FactMargin AS FactMargin
FROM GoVentes_DM.dbo.FactSales;
PRINT 'Reconciliation passed.';
