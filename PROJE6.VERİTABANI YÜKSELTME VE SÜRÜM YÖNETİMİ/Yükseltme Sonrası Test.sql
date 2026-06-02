SELECT TOP 10 
    MusteriID, AdSoyad, Email, Telefon, Adres, Aktif
FROM Musteriler;

SELECT TOP 10
    UrunID, UrunAdi, Fiyat, Stok, Kategori, Aciklama
FROM Urunler;

SELECT COUNT(*) AS ToplamMusteri FROM Musteriler;
SELECT COUNT(*) AS ToplamUrun FROM Urunler;
SELECT COUNT(*) AS ToplamSiparis FROM Siparisler;