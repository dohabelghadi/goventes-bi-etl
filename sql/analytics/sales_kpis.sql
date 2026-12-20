USE GoVentes_DM;
GO
-- Revenue, cost, margin and weighted margin rate by year.
SELECT DD.CalendarYear, COUNT_BIG(*) AS OrderLines, SUM(F.Quantity) AS Units,
 SUM(F.TotalAmount) AS Revenue, SUM(F.TotalCost) AS Cost, SUM(F.Margin) AS Margin,
 CAST(100.0*SUM(F.Margin)/NULLIF(SUM(F.TotalAmount),0) AS DECIMAL(9,4)) AS MarginPct
FROM dbo.FactSales AS F JOIN dbo.DimDate AS DD ON F.sk_Date=DD.sk_Date
GROUP BY DD.CalendarYear ORDER BY DD.CalendarYear;
-- Geography (Unknown remains visible).
SELECT B.COUNTRY_CODE, SUM(F.TotalAmount) AS Revenue, SUM(F.Margin) AS Margin
FROM dbo.FactSales AS F JOIN dbo.DimBranch AS B ON F.sk_Branch=B.sk_Branch
GROUP BY B.COUNTRY_CODE ORDER BY Revenue DESC;
-- Product type and brand.
SELECT P.PRODUCT_TYPE_CODE,P.PRODUCT_BRAND_CODE,SUM(F.Quantity) AS Units,
 SUM(F.TotalAmount) AS Revenue,SUM(F.Margin) AS Margin
FROM dbo.FactSales AS F JOIN dbo.DimProduct AS P ON F.sk_Product=P.sk_Product
GROUP BY P.PRODUCT_TYPE_CODE,P.PRODUCT_BRAND_CODE ORDER BY Revenue DESC;
