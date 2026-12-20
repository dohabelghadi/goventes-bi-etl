SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    -- 1. UPDATE existing retailer contacts
    UPDATE T
    SET
        T.FIRST_NAME = S.FIRST_NAME,
        T.LAST_NAME = S.LAST_NAME,
        T.RETAILER_SITE_CODE = S.RETAILER_SITE_CODE,
        T.EMAIL = S.EMAIL
    FROM GoVentes_DM.dbo.DimRetailerContact AS T
    INNER JOIN GoVentes_DWH.dbo.retailer_contact AS S
        ON T.RETAILER_CONTACT_CODE =
           S.RETAILER_CONTACT_CODE
    WHERE S.IsCurrent = 1 AND S.RETAILER_CONTACT_CODE <> -1
      AND EXISTS (
          SELECT
              S.FIRST_NAME,
              S.LAST_NAME,
              S.RETAILER_SITE_CODE,
              S.EMAIL
          EXCEPT
          SELECT
              T.FIRST_NAME,
              T.LAST_NAME,
              T.RETAILER_SITE_CODE,
              T.EMAIL
      );

    -- 2. INSERT new retailer contacts
    INSERT INTO GoVentes_DM.dbo.DimRetailerContact (
        RETAILER_CONTACT_CODE,
        FIRST_NAME,
        LAST_NAME,
        RETAILER_SITE_CODE,
        EMAIL
    )
    SELECT
        S.RETAILER_CONTACT_CODE,
        S.FIRST_NAME,
        S.LAST_NAME,
        S.RETAILER_SITE_CODE,
        S.EMAIL
    FROM GoVentes_DWH.dbo.retailer_contact AS S
    WHERE S.IsCurrent = 1 AND S.RETAILER_CONTACT_CODE <> -1
      AND NOT EXISTS (
          SELECT 1
          FROM GoVentes_DM.dbo.DimRetailerContact AS T
          WHERE T.RETAILER_CONTACT_CODE =
                S.RETAILER_CONTACT_CODE
      );

    COMMIT TRANSACTION;

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
