-- Synchronize the current-state fact snapshot: update, insert, delete.
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRANSACTION;
 SELECT
    COALESCE(B.sk_Branch,-1) AS sk_Branch,
    COALESCE(P.sk_Product,-1) AS sk_Product,
    COALESCE(R.sk_RetailerContact,-1) AS sk_RetailerContact,
    COALESCE(DT.sk_Date,-1) AS sk_Date,
    D.ORDER_NUMBER, D.ORDER_DETAIL_CODE, H.ORDER_DATE,
    D.QUANTITY AS Quantity, D.UNIT_PRICE AS UnitPrice, D.UNIT_SALE_PRICE AS UnitSalePrice,
    CAST(D.QUANTITY * D.UNIT_SALE_PRICE AS DECIMAL(19,2)) AS TotalAmount,
    CAST(D.QUANTITY * D.UNIT_COST AS DECIMAL(19,2)) AS TotalCost,
    CAST(D.QUANTITY * (D.UNIT_SALE_PRICE-D.UNIT_COST) AS DECIMAL(19,2)) AS Margin
 INTO #FactSource
 FROM GoVentes_DWH.dbo.order_details AS D
 LEFT JOIN GoVentes_DWH.dbo.order_header AS H ON D.ORDER_NUMBER=H.ORDER_NUMBER AND H.IsCurrent=1
 LEFT JOIN GoVentes_DWH.dbo.branch AS CB ON H.SALES_BRANCH_CODE=CB.BRANCH_CODE AND CB.IsCurrent=1
 LEFT JOIN GoVentes_DWH.dbo.product AS CP ON D.PRODUCT_NUMBER=CP.PRODUCT_NUMBER AND CP.IsCurrent=1
 LEFT JOIN GoVentes_DWH.dbo.retailer_contact AS CR ON H.RETAILER_CONTACT_CODE=CR.RETAILER_CONTACT_CODE AND CR.IsCurrent=1
 LEFT JOIN GoVentes_DM.dbo.DimBranch AS B ON CB.BRANCH_CODE=B.BRANCH_CODE
 LEFT JOIN GoVentes_DM.dbo.DimProduct AS P ON CP.PRODUCT_NUMBER=P.PRODUCT_NUMBER
 LEFT JOIN GoVentes_DM.dbo.DimRetailerContact AS R ON CR.RETAILER_CONTACT_CODE=R.RETAILER_CONTACT_CODE
 LEFT JOIN GoVentes_DM.dbo.DimDate AS DT ON CAST(H.ORDER_DATE AS DATE)=DT.FullDateAlternateKey
 WHERE D.IsCurrent=1;
 CREATE UNIQUE CLUSTERED INDEX IX_FactSource ON #FactSource(ORDER_DETAIL_CODE);
 UPDATE T
 SET T.sk_Branch = S.sk_Branch,
     T.sk_Product = S.sk_Product,
     T.sk_RetailerContact = S.sk_RetailerContact,
     T.sk_Date = S.sk_Date,
     T.ORDER_NUMBER = S.ORDER_NUMBER,
     T.ORDER_DATE = S.ORDER_DATE,
     T.Quantity = S.Quantity,
     T.UnitPrice = S.UnitPrice,
     T.UnitSalePrice = S.UnitSalePrice,
     T.TotalAmount = S.TotalAmount,
     T.TotalCost = S.TotalCost,
     T.Margin = S.Margin
 FROM GoVentes_DM.dbo.FactSales AS T
 JOIN #FactSource AS S ON T.ORDER_DETAIL_CODE=S.ORDER_DETAIL_CODE
 WHERE EXISTS (
  SELECT S.sk_Branch, S.sk_Product, S.sk_RetailerContact, S.sk_Date, S.ORDER_NUMBER, S.ORDER_DATE, S.Quantity, S.UnitPrice, S.UnitSalePrice, S.TotalAmount, S.TotalCost, S.Margin
  EXCEPT SELECT T.sk_Branch, T.sk_Product, T.sk_RetailerContact, T.sk_Date, T.ORDER_NUMBER, T.ORDER_DATE, T.Quantity, T.UnitPrice, T.UnitSalePrice, T.TotalAmount, T.TotalCost, T.Margin
 );
 INSERT INTO GoVentes_DM.dbo.FactSales (ORDER_DETAIL_CODE, sk_Branch, sk_Product, sk_RetailerContact, sk_Date, ORDER_NUMBER, ORDER_DATE, Quantity, UnitPrice, UnitSalePrice, TotalAmount, TotalCost, Margin)
 SELECT S.ORDER_DETAIL_CODE, S.sk_Branch, S.sk_Product, S.sk_RetailerContact, S.sk_Date, S.ORDER_NUMBER, S.ORDER_DATE, S.Quantity, S.UnitPrice, S.UnitSalePrice, S.TotalAmount, S.TotalCost, S.Margin
 FROM #FactSource AS S
 WHERE NOT EXISTS (SELECT 1 FROM GoVentes_DM.dbo.FactSales AS T WITH (UPDLOCK,HOLDLOCK) WHERE T.ORDER_DETAIL_CODE=S.ORDER_DETAIL_CODE);
 -- Datamart is a current snapshot; history remains in the DWH.
 DELETE T FROM GoVentes_DM.dbo.FactSales AS T
 WHERE NOT EXISTS (SELECT 1 FROM #FactSource AS S WHERE S.ORDER_DETAIL_CODE=T.ORDER_DETAIL_CODE);
 DROP TABLE #FactSource;
 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
