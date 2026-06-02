SELECT
    LogID,
    VeritabaniAdi,
    YedekTipi,
    Durum,
    BaslamaZamani,
    BitisZamani,
    Aciklama
FROM YedeklemeLoglari
ORDER BY LogID DESC;
GO