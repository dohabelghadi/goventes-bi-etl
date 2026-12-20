SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    -- 1. UPDATE existing branches if attributes changed
    UPDATE T
    SET
        T.CITY = S.CITY,
        T.PROV_STATE = S.PROV_STATE,
        T.COUNTRY_CODE = S.COUNTRY_CODE
    FROM GoVentes_DM.dbo.DimBranch AS T
    INNER JOIN GoVentes_DWH.dbo.branch AS S
        ON T.BRANCH_CODE = S.BRANCH_CODE
    WHERE S.IsCurrent = 1 AND S.BRANCH_CODE <> -1
      AND EXISTS (
          SELECT
              S.CITY,
              S.PROV_STATE,
              S.COUNTRY_CODE
          EXCEPT
          SELECT
              T.CITY,
              T.PROV_STATE,
              T.COUNTRY_CODE
      );

    -- 2. INSERT new branches
    INSERT INTO GoVentes_DM.dbo.DimBranch (
        BRANCH_CODE,
        CITY,
        PROV_STATE,
        COUNTRY_CODE
    )
    SELECT
        S.BRANCH_CODE,
        S.CITY,
        S.PROV_STATE,
        S.COUNTRY_CODE
    FROM GoVentes_DWH.dbo.branch AS S
    WHERE S.IsCurrent = 1 AND S.BRANCH_CODE <> -1
      AND NOT EXISTS (
          SELECT 1
          FROM GoVentes_DM.dbo.DimBranch AS T
          WHERE T.BRANCH_CODE = S.BRANCH_CODE
      );

    COMMIT TRANSACTION;

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
