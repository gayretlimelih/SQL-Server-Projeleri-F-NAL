SELECT
    LogID,
    VeritabaniAdi,
    YedekTipi,
    Durum,
    Aciklama,
    BaslamaZamani,
    BitisZamani
FROM YedeklemeLoglari
WHERE Durum = N'Baþarýsýz'
ORDER BY LogID DESC;
GO