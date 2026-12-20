-- Full-snapshot SCD Type 2; source/staging must be complete and quiescent.
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;

SET XACT_ABORT ON;
DECLARE @Now DATETIME2(7) = SYSUTCDATETIME();
BEGIN TRY
 BEGIN TRANSACTION;
 IF (SELECT COUNT_BIG(*) FROM goventes.dbo.[order_details]) <> (SELECT COUNT_BIG(*) FROM GoVentes_STG.dbo.[order_details])
     THROW 51001, 'Incomplete staging snapshot: order_details.', 1;

 -- Close changed or deleted active versions.
 UPDATE T
 SET IsCurrent = 0, DateFinValidite = @Now
 FROM GoVentes_DWH.dbo.[order_details] AS T WITH (UPDLOCK, HOLDLOCK)
 LEFT JOIN GoVentes_STG.dbo.[order_details] AS S ON T.[ORDER_DETAIL_CODE] = S.[ORDER_DETAIL_CODE]
 WHERE T.IsCurrent = 1 AND (S.[ORDER_DETAIL_CODE] IS NULL OR T.RowHash <> S.RowHash);

 -- Insert new, changed or reappearing business keys.
 INSERT INTO GoVentes_DWH.dbo.[order_details] ([ORDER_DETAIL_CODE], [ORDER_NUMBER], [SHIP_DATE], [PRODUCT_NUMBER], [PROMOTION_CODE], [QUANTITY], [UNIT_COST], [UNIT_PRICE], [UNIT_SALE_PRICE], RowHash, IsCurrent, DateDebutValidite, DateFinValidite, DateChargementETL)
 SELECT S.[ORDER_DETAIL_CODE], S.[ORDER_NUMBER], S.[SHIP_DATE], S.[PRODUCT_NUMBER], S.[PROMOTION_CODE], S.[QUANTITY], S.[UNIT_COST], S.[UNIT_PRICE], S.[UNIT_SALE_PRICE], S.RowHash, 1, @Now, NULL, @Now
 FROM GoVentes_STG.dbo.[order_details] AS S
 WHERE NOT EXISTS (
     SELECT 1 FROM GoVentes_DWH.dbo.[order_details] AS T WITH (UPDLOCK, HOLDLOCK)
     WHERE T.[ORDER_DETAIL_CODE] = S.[ORDER_DETAIL_CODE] AND T.IsCurrent = 1
 );
 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
