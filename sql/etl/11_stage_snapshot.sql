SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRANSACTION;
TRUNCATE TABLE [GoVentes_STG].[dbo].[order_details];
TRUNCATE TABLE [GoVentes_STG].[dbo].[order_header];
TRUNCATE TABLE [GoVentes_STG].[dbo].[retailer_contact];
TRUNCATE TABLE [GoVentes_STG].[dbo].[product];
TRUNCATE TABLE [GoVentes_STG].[dbo].[branch];
INSERT INTO GoVentes_STG.dbo.[branch] ([BRANCH_CODE], [ADDRESS1], [ADDRESS1_MB], [ADDRESS2], [ADDRESS2_MB], [CITY], [CITY_MB], [PROV_STATE], [PROV_STATE_MB], [POSTAL_ZONE], [COUNTRY_CODE], [ORGANIZATION_CODE], [WAREHOUSE_BRANCH_CODE], [RowHash])
SELECT
    b.*,
    CAST(
        HASHBYTES(
            'SHA2_256',
            (
                SELECT
                    b.BRANCH_CODE,
                    b.ADDRESS1,
                    b.ADDRESS1_MB,
                    b.ADDRESS2,
                    b.ADDRESS2_MB,
                    b.CITY,
                    b.CITY_MB,
                    b.PROV_STATE,
                    b.PROV_STATE_MB,
                    b.POSTAL_ZONE,
                    b.COUNTRY_CODE,
                    b.ORGANIZATION_CODE,
                    b.WAREHOUSE_BRANCH_CODE
                FOR JSON PATH,
                    WITHOUT_ARRAY_WRAPPER,
                    INCLUDE_NULL_VALUES
            )
        ) AS BINARY(32)
    ) AS RowHash
FROM [goventes].[dbo].[branch] AS b;
INSERT INTO GoVentes_STG.dbo.[product] ([PRODUCT_NUMBER], [BASE_PRODUCT_NUMBER], [INTRODUCTION_DATE], [DISCONTINUED_DATE], [PRODUCT_TYPE_CODE], [PRODUCT_COLOR_CODE], [PRODUCT_SIZE_CODE], [PRODUCT_BRAND_CODE], [PRODUCTION_COST], [GROSS_MARGIN], [PRODUCT_IMAGE], [RowHash])
SELECT
    p.*,
    CAST(
        HASHBYTES(
            'SHA2_256',
            (
                SELECT
                    p.PRODUCT_NUMBER,
                    p.BASE_PRODUCT_NUMBER,
                    p.INTRODUCTION_DATE,
                    p.DISCONTINUED_DATE,
                    p.PRODUCT_TYPE_CODE,
                    p.PRODUCT_COLOR_CODE,
                    p.PRODUCT_SIZE_CODE,
                    p.PRODUCT_BRAND_CODE,
                    p.PRODUCTION_COST,
                    p.GROSS_MARGIN,
                    p.PRODUCT_IMAGE
                FOR JSON PATH,
                    WITHOUT_ARRAY_WRAPPER,
                    INCLUDE_NULL_VALUES
            )
        ) AS BINARY(32)
    ) AS RowHash
FROM [goventes].[dbo].[product] AS p;
INSERT INTO GoVentes_STG.dbo.[retailer_contact] ([RETAILER_CONTACT_CODE], [RETAILER_SITE_CODE], [FIRST_NAME], [LAST_NAME], [FIRST_NAME_MB], [LAST_NAME_MB], [GENDER_CODE], [JOB_POSITION_EN], [JOB_POSITION_FR], [JOB_POSITION_DE], [JOB_POSITION_NL], [JOB_POSITION_JA], [JOB_POSITION_CS], [JOB_POSITION_HU], [JOB_POSITION_KO], [JOB_POSITION_PT], [JOB_POSITION_SC], [JOB_POSITION_TC], [JOB_POSITION_DA], [JOB_POSITION_EL], [JOB_POSITION_FI], [JOB_POSITION_IT], [JOB_POSITION_NO], [JOB_POSITION_PL], [JOB_POSITION_RU], [JOB_POSITION_SV], [JOB_POSITION_ES], [JOB_POSITION_TH], [JOB_POSITION_MS], [JOB_POSITION_ID], [PHONE_NUMBER], [EXTENSION], [FAX], [EMAIL], [RowHash])
SELECT
    c.*,
    CAST(
        HASHBYTES(
            'SHA2_256',
            (
                SELECT
                    c.*
                FOR JSON PATH,
                    WITHOUT_ARRAY_WRAPPER,
                    INCLUDE_NULL_VALUES
            )
        ) AS BINARY(32)
    ) AS RowHash
FROM [goventes].[dbo].[retailer_contact] AS c;
INSERT INTO GoVentes_STG.dbo.[order_header] ([ORDER_NUMBER], [RETAILER_NAME], [RETAILER_NAME_MB], [RETAILER_SITE_CODE], [RETAILER_CONTACT_CODE], [SALES_STAFF_CODE], [SALES_BRANCH_CODE], [ORDER_DATE], [ORDER_CLOSE_DATE], [ORDER_METHOD_CODE], [RowHash])
SELECT
    h.*,
    CAST(
        HASHBYTES(
            'SHA2_256',
            (
                SELECT
                    h.ORDER_NUMBER,
                    h.RETAILER_NAME,
                    h.RETAILER_NAME_MB,
                    h.RETAILER_SITE_CODE,
                    h.RETAILER_CONTACT_CODE,
                    h.SALES_STAFF_CODE,
                    h.SALES_BRANCH_CODE,
                    h.ORDER_DATE,
                    h.ORDER_CLOSE_DATE,
                    h.ORDER_METHOD_CODE
                FOR JSON PATH,
                    WITHOUT_ARRAY_WRAPPER,
                    INCLUDE_NULL_VALUES
            )
        ) AS BINARY(32)
    ) AS RowHash
FROM [goventes].[dbo].[order_header] AS h;
INSERT INTO GoVentes_STG.dbo.[order_details] ([ORDER_DETAIL_CODE], [ORDER_NUMBER], [SHIP_DATE], [PRODUCT_NUMBER], [PROMOTION_CODE], [QUANTITY], [UNIT_COST], [UNIT_PRICE], [UNIT_SALE_PRICE], [RowHash])
SELECT
    d.*,
    CAST(
        HASHBYTES(
            'SHA2_256',
            (
                SELECT
                    d.ORDER_DETAIL_CODE,
                    d.ORDER_NUMBER,
                    d.SHIP_DATE,
                    d.PRODUCT_NUMBER,
                    d.PROMOTION_CODE,
                    d.QUANTITY,
                    d.UNIT_COST,
                    d.UNIT_PRICE,
                    d.UNIT_SALE_PRICE
                FOR JSON PATH,
                    WITHOUT_ARRAY_WRAPPER,
                    INCLUDE_NULL_VALUES
            )
        ) AS BINARY(32)
    ) AS RowHash
FROM [goventes].[dbo].[order_details] AS d;
 COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
