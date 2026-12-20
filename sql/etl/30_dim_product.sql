SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    -- 1. UPDATE existing products
    UPDATE T
    SET
        T.PRODUCT_TYPE_CODE = S.PRODUCT_TYPE_CODE,
        T.PRODUCT_BRAND_CODE = S.PRODUCT_BRAND_CODE,
        T.PRODUCTION_COST = S.PRODUCTION_COST,
        T.GROSS_MARGIN = S.GROSS_MARGIN,
        T.PRODUCT_IMAGE = S.PRODUCT_IMAGE
    FROM GoVentes_DM.dbo.DimProduct AS T
    INNER JOIN GoVentes_DWH.dbo.product AS S
        ON T.PRODUCT_NUMBER = S.PRODUCT_NUMBER
    WHERE S.IsCurrent = 1 AND S.PRODUCT_NUMBER <> -1
      AND EXISTS (
          SELECT
              S.PRODUCT_TYPE_CODE,
              S.PRODUCT_BRAND_CODE,
              S.PRODUCTION_COST,
              S.GROSS_MARGIN,
              S.PRODUCT_IMAGE
          EXCEPT
          SELECT
              T.PRODUCT_TYPE_CODE,
              T.PRODUCT_BRAND_CODE,
              T.PRODUCTION_COST,
              T.GROSS_MARGIN,
              T.PRODUCT_IMAGE
      );

    -- 2. INSERT new products
    INSERT INTO GoVentes_DM.dbo.DimProduct (
        PRODUCT_NUMBER,
        PRODUCT_TYPE_CODE,
        PRODUCT_BRAND_CODE,
        PRODUCTION_COST,
        GROSS_MARGIN,
        PRODUCT_IMAGE
    )
    SELECT
        S.PRODUCT_NUMBER,
        S.PRODUCT_TYPE_CODE,
        S.PRODUCT_BRAND_CODE,
        S.PRODUCTION_COST,
        S.GROSS_MARGIN,
        S.PRODUCT_IMAGE
    FROM GoVentes_DWH.dbo.product AS S
    WHERE S.IsCurrent = 1 AND S.PRODUCT_NUMBER <> -1
      AND NOT EXISTS (
          SELECT 1
          FROM GoVentes_DM.dbo.DimProduct AS T
          WHERE T.PRODUCT_NUMBER = S.PRODUCT_NUMBER
      );

    COMMIT TRANSACTION;

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
