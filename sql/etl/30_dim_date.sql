SET LANGUAGE us_english;
SET DATEFIRST 1;

DECLARE @StartDate DATE;
DECLARE @EndDate DATE;

SELECT
    @StartDate = MIN(CAST(ORDER_DATE AS DATE)),
    @EndDate = MAX(CAST(ORDER_DATE AS DATE))
FROM GoVentes_DWH.dbo.order_header
WHERE IsCurrent = 1;

IF @StartDate IS NULL OR @EndDate IS NULL
    RETURN;

;WITH Dates AS (
    SELECT @StartDate AS FullDate

    UNION ALL

    SELECT DATEADD(DAY, 1, FullDate)
    FROM Dates
    WHERE FullDate < @EndDate
)
INSERT INTO GoVentes_DM.dbo.DimDate (
    sk_Date,
    FullDateAlternateKey,
    DayNumberOfWeek,
    DayNameOfWeek,
    DayNumberOfMonth,
    DayNumberOfYear,
    WeekNumberOfYear,
    MonthName,
    MonthNumberOfYear,
    CalendarQuarter,
    CalendarYear,
    CalendarSemester,
    FiscalQuarter,
    FiscalYear,
    FiscalSemester
)
SELECT
    YEAR(D.FullDate) * 10000
        + MONTH(D.FullDate) * 100
        + DAY(D.FullDate),
    D.FullDate,
    DATEPART(WEEKDAY, D.FullDate),
    DATENAME(WEEKDAY, D.FullDate),
    DAY(D.FullDate),
    DATEPART(DAYOFYEAR, D.FullDate),
    DATEPART(ISO_WEEK, D.FullDate),
    DATENAME(MONTH, D.FullDate),
    MONTH(D.FullDate),
    DATEPART(QUARTER, D.FullDate),
    YEAR(D.FullDate),
    CASE WHEN MONTH(D.FullDate) <= 6 THEN 1 ELSE 2 END,
    DATEPART(QUARTER, D.FullDate),
    YEAR(D.FullDate),
    CASE WHEN MONTH(D.FullDate) <= 6 THEN 1 ELSE 2 END
FROM Dates AS D
WHERE NOT EXISTS (
    SELECT 1
    FROM GoVentes_DM.dbo.DimDate AS T
    WHERE T.FullDateAlternateKey = D.FullDate
)
OPTION (MAXRECURSION 0);
