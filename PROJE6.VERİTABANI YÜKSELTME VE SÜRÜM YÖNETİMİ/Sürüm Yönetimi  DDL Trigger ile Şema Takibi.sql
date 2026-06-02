SELECT TOP 20
    EventType,
    ObjectName,
    ObjectType,
    KullaniciAdi,
    DegisiklikTarihi
FROM SemaDegisiklikLoglari
ORDER BY LogID DESC;