/* ============================================================
   BLM4522 - PROJE 6
   VERÝTABANI YÜKSELTME VE SÜRÜM YÖNETÝMÝ
   SQL SERVER - TEK DOSYA FINAL KOD
   ============================================================ */

USE master;
GO

IF DB_ID('Proje6_SurumYonetimiDB') IS NOT NULL
BEGIN
    ALTER DATABASE Proje6_SurumYonetimiDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Proje6_SurumYonetimiDB;
END
GO

CREATE DATABASE Proje6_SurumYonetimiDB;
GO

USE Proje6_SurumYonetimiDB;
GO

/* ============================================================
   1. V1 VERÝTABANI YAPISI
   Eski sürüm veritabaný
   ============================================================ */

CREATE TABLE Musteriler (
    MusteriID INT IDENTITY(1,1) PRIMARY KEY,
    AdSoyad NVARCHAR(100) NOT NULL,
    Email NVARCHAR(150) NOT NULL,
    KayitTarihi DATETIME DEFAULT GETDATE()
);

CREATE TABLE Urunler (
    UrunID INT IDENTITY(1,1) PRIMARY KEY,
    UrunAdi NVARCHAR(150) NOT NULL,
    Fiyat DECIMAL(18,2) NOT NULL,
    Stok INT NOT NULL
);

CREATE TABLE Siparisler (
    SiparisID INT IDENTITY(1,1) PRIMARY KEY,
    MusteriID INT NOT NULL,
    UrunID INT NOT NULL,
    Adet INT NOT NULL,
    SiparisTarihi DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (MusteriID) REFERENCES Musteriler(MusteriID),
    FOREIGN KEY (UrunID) REFERENCES Urunler(UrunID)
);
GO

/* ============================================================
   2. SÜRÜM LOG TABLOLARI
   ============================================================ */

CREATE TABLE VeritabaniSurumleri (
    SurumID INT IDENTITY(1,1) PRIMARY KEY,
    SurumNo NVARCHAR(20),
    Aciklama NVARCHAR(500),
    UygulamaTarihi DATETIME DEFAULT GETDATE(),
    UygulayanKullanici NVARCHAR(100) DEFAULT SYSTEM_USER
);

CREATE TABLE SemaDegisiklikLoglari (
    LogID INT IDENTITY(1,1) PRIMARY KEY,
    EventType NVARCHAR(100),
    ObjectName NVARCHAR(255),
    ObjectType NVARCHAR(100),
    TSQLCommand NVARCHAR(MAX),
    DegisiklikTarihi DATETIME DEFAULT GETDATE(),
    KullaniciAdi NVARCHAR(100) DEFAULT SYSTEM_USER
);
GO

INSERT INTO VeritabaniSurumleri (SurumNo, Aciklama)
VALUES 
('V1.0', 'Ýlk veritabaný sürümü oluþturuldu. Musteriler, Urunler ve Siparisler tablolarý eklendi.');
GO

/* ============================================================
   3. DDL TRIGGER
   Þema deðiþikliklerini otomatik takip eder
   ============================================================ */

CREATE TRIGGER Trg_Sema_Degisiklik_Takip
ON DATABASE
FOR 
    CREATE_TABLE,
    ALTER_TABLE,
    DROP_TABLE,
    CREATE_INDEX,
    DROP_INDEX,
    CREATE_PROCEDURE,
    ALTER_PROCEDURE,
    DROP_PROCEDURE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @EventData XML = EVENTDATA();

    INSERT INTO SemaDegisiklikLoglari
    (
        EventType,
        ObjectName,
        ObjectType,
        TSQLCommand
    )
    VALUES
    (
        @EventData.value('(/EVENT_INSTANCE/EventType)[1]', 'NVARCHAR(100)'),
        @EventData.value('(/EVENT_INSTANCE/ObjectName)[1]', 'NVARCHAR(255)'),
        @EventData.value('(/EVENT_INSTANCE/ObjectType)[1]', 'NVARCHAR(100)'),
        @EventData.value('(/EVENT_INSTANCE/TSQLCommand/CommandText)[1]', 'NVARCHAR(MAX)')
    );
END;
GO

/* ============================================================
   4. YÜKSEK MÝKTARDA TEST VERÝSÝ
   10000 müþteri + 3000 ürün + 50000 sipariþ
   ============================================================ */

DECLARE @i INT = 1;

WHILE @i <= 10000
BEGIN
    INSERT INTO Musteriler (AdSoyad, Email)
    VALUES 
    (
        CONCAT('Musteri ', @i),
        CONCAT('musteri', @i, '@mail.com')
    );

    SET @i = @i + 1;
END
GO

DECLARE @u INT = 1;

WHILE @u <= 3000
BEGIN
    INSERT INTO Urunler (UrunAdi, Fiyat, Stok)
    VALUES
    (
        CONCAT('Urun ', @u),
        ABS(CHECKSUM(NEWID())) % 10000 + 100,
        ABS(CHECKSUM(NEWID())) % 500 + 10
    );

    SET @u = @u + 1;
END
GO

DECLARE @s INT = 1;

WHILE @s <= 50000
BEGIN
    INSERT INTO Siparisler (MusteriID, UrunID, Adet)
    VALUES
    (
        ABS(CHECKSUM(NEWID())) % 10000 + 1,
        ABS(CHECKSUM(NEWID())) % 3000 + 1,
        ABS(CHECKSUM(NEWID())) % 5 + 1
    );

    SET @s = @s + 1;
END
GO

/* ============================================================
   5. V1 TEST SORGULARI
   ============================================================ */

SELECT COUNT(*) AS ToplamMusteriSayisi FROM Musteriler;
SELECT COUNT(*) AS ToplamUrunSayisi FROM Urunler;
SELECT COUNT(*) AS ToplamSiparisSayisi FROM Siparisler;
GO

SELECT TOP 10 * FROM Musteriler;
SELECT TOP 10 * FROM Urunler;
SELECT TOP 10 * FROM Siparisler;
GO

/* ============================================================
   6. VERÝTABANI YÜKSELTME PLANI
   V1.0 -> V2.0
   Yeni alanlar, yeni tablo, indeks ve prosedür eklenir
   ============================================================ */

INSERT INTO VeritabaniSurumleri (SurumNo, Aciklama)
VALUES
('V2.0', 'Veritabaný V1.0 sürümünden V2.0 sürümüne yükseltildi. Yeni kolonlar, kategori tablosu, indeksler ve raporlama prosedürü eklendi.');
GO

ALTER TABLE Musteriler
ADD 
    Telefon NVARCHAR(20) NULL,
    Adres NVARCHAR(250) NULL,
    Aktif BIT DEFAULT 1;
GO

ALTER TABLE Urunler
ADD 
    Kategori NVARCHAR(100) NULL,
    Aciklama NVARCHAR(300) NULL;
GO

CREATE TABLE Kategoriler (
    KategoriID INT IDENTITY(1,1) PRIMARY KEY,
    KategoriAdi NVARCHAR(100) NOT NULL,
    Aciklama NVARCHAR(300),
    OlusturmaTarihi DATETIME DEFAULT GETDATE()
);
GO

INSERT INTO Kategoriler (KategoriAdi, Aciklama)
VALUES
('Elektronik', 'Elektronik ürünler'),
('Giyim', 'Giyim ürünleri'),
('Kitap', 'Kitap ürünleri'),
('Ev Yasam', 'Ev ve yaþam ürünleri'),
('Spor', 'Spor ürünleri');
GO

UPDATE Musteriler
SET 
    Telefon = CONCAT('05', RIGHT('000000000' + CAST(MusteriID AS VARCHAR), 9)),
    Adres = CONCAT('Adres ', MusteriID, ' - Ankara');

UPDATE Urunler
SET 
    Kategori = 
        CASE 
            WHEN UrunID % 5 = 0 THEN 'Elektronik'
            WHEN UrunID % 5 = 1 THEN 'Giyim'
            WHEN UrunID % 5 = 2 THEN 'Kitap'
            WHEN UrunID % 5 = 3 THEN 'Ev Yasam'
            ELSE 'Spor'
        END,
    Aciklama = CONCAT('Urun ', UrunID, ' icin aciklama bilgisi');
GO

CREATE INDEX IX_Musteriler_Email
ON Musteriler(Email);
GO

CREATE INDEX IX_Siparisler_MusteriID
ON Siparisler(MusteriID);
GO

CREATE INDEX IX_Siparisler_UrunID
ON Siparisler(UrunID);
GO

CREATE OR ALTER PROCEDURE Sp_MusteriSiparisRaporu
AS
BEGIN
    SELECT TOP 100
        m.MusteriID,
        m.AdSoyad,
        m.Email,
        COUNT(s.SiparisID) AS ToplamSiparisSayisi,
        SUM(s.Adet * u.Fiyat) AS ToplamHarcama
    FROM Musteriler m
    INNER JOIN Siparisler s ON m.MusteriID = s.MusteriID
    INNER JOIN Urunler u ON s.UrunID = u.UrunID
    GROUP BY m.MusteriID, m.AdSoyad, m.Email
    ORDER BY ToplamHarcama DESC;
END;
GO

/* ============================================================
   7. V2 TEST SORGULARI
   Yükseltme sonrasý test
   ============================================================ */

SELECT TOP 10 
    MusteriID, AdSoyad, Email, Telefon, Adres, Aktif
FROM Musteriler;
GO

SELECT TOP 10
    UrunID, UrunAdi, Fiyat, Stok, Kategori, Aciklama
FROM Urunler;
GO

SELECT * FROM Kategoriler;
GO

EXEC Sp_MusteriSiparisRaporu;
GO

/* ============================================================
   8. SÜRÜM VE ÞEMA DEÐÝÞÝKLÝK KONTROLÜ
   ============================================================ */

SELECT *
FROM VeritabaniSurumleri
ORDER BY SurumID;
GO

SELECT 
    LogID,
    EventType,
    ObjectName,
    ObjectType,
    KullaniciAdi,
    DegisiklikTarihi
FROM SemaDegisiklikLoglari
ORDER BY LogID DESC;
GO

/* ============================================================
   9. GERÝ DÖNÜÞ PLANI
   V2.0 -> V1.0 rollback senaryosu
   Not: Bu bölüm kontrollü olarak uygulanýr.
   ============================================================ */

CREATE TABLE RollbackPlani (
    PlanID INT IDENTITY(1,1) PRIMARY KEY,
    SurumNo NVARCHAR(20),
    GeriDonusAdimi NVARCHAR(500),
    OlusturmaTarihi DATETIME DEFAULT GETDATE()
);
GO

INSERT INTO RollbackPlani (SurumNo, GeriDonusAdimi)
VALUES
('V2.0', 'Sp_MusteriSiparisRaporu prosedürü kaldýrýlýr.'),
('V2.0', 'IX_Musteriler_Email, IX_Siparisler_MusteriID ve IX_Siparisler_UrunID indeksleri kaldýrýlýr.'),
('V2.0', 'Kategoriler tablosu kaldýrýlýr.'),
('V2.0', 'Musteriler tablosuna eklenen Telefon, Adres ve Aktif kolonlarý kaldýrýlýr.'),
('V2.0', 'Urunler tablosuna eklenen Kategori ve Aciklama kolonlarý kaldýrýlýr.'),
('V2.0', 'Veritabaný tekrar V1.0 yapýsýna döndürülür.');
GO

SELECT *
FROM RollbackPlani;
GO

/* ============================================================
   10. ROLLBACK TESTÝ ÝÇÝN YEDEK TABLOLAR
   Gerçek rollback öncesi veri güvenliði
   ============================================================ */

SELECT *
INTO Musteriler_V2_Yedek
FROM Musteriler;
GO

SELECT *
INTO Urunler_V2_Yedek
FROM Urunler;
GO

SELECT *
INTO Siparisler_V2_Yedek
FROM Siparisler;
GO

INSERT INTO VeritabaniSurumleri (SurumNo, Aciklama)
VALUES
('V2.0-BACKUP', 'Rollback senaryosu öncesinde Musteriler, Urunler ve Siparisler tablolarýnýn yedekleri oluþturuldu.');
GO

/* ============================================================
   11. GERÝ DÖNÜÞ KOMUTLARI
   DÝKKAT: Aþaðýdaki bölüm gerçek rollback uygular.
   Projede göstermek için yorum satýrý içinde býrakýlmýþtýr.
   ============================================================ */

/*
DROP PROCEDURE IF EXISTS Sp_MusteriSiparisRaporu;
GO

DROP INDEX IF EXISTS IX_Musteriler_Email ON Musteriler;
DROP INDEX IF EXISTS IX_Siparisler_MusteriID ON Siparisler;
DROP INDEX IF EXISTS IX_Siparisler_UrunID ON Siparisler;
GO

DROP TABLE IF EXISTS Kategoriler;
GO

ALTER TABLE Musteriler
DROP COLUMN Telefon, Adres, Aktif;
GO

ALTER TABLE Urunler
DROP COLUMN Kategori, Aciklama;
GO

INSERT INTO VeritabaniSurumleri (SurumNo, Aciklama)
VALUES
('V1.0-ROLLBACK', 'Rollback iþlemi uygulanarak veritabaný V1.0 yapýsýna döndürüldü.');
GO
*/

/* ============================================================
   12. FINAL RAPOR SORGULARI
   Hocaya gösterilecek çýktýlar
   ============================================================ */

SELECT 
    COUNT(*) AS ToplamMusteriSayisi
FROM Musteriler;
GO

SELECT 
    COUNT(*) AS ToplamUrunSayisi
FROM Urunler;
GO

SELECT 
    COUNT(*) AS ToplamSiparisSayisi
FROM Siparisler;
GO

SELECT 
    SurumNo,
    Aciklama,
    UygulamaTarihi,
    UygulayanKullanici
FROM VeritabaniSurumleri
ORDER BY SurumID;
GO

SELECT TOP 20
    EventType,
    ObjectName,
    ObjectType,
    KullaniciAdi,
    DegisiklikTarihi
FROM SemaDegisiklikLoglari
ORDER BY LogID DESC;
GO

SELECT TOP 20 *
FROM RollbackPlani;
GO

SELECT 
    name AS TabloAdi,
    create_date,
    modify_date
FROM sys.tables
ORDER BY modify_date DESC;
GO

SELECT 
    name AS IndexAdi,
    OBJECT_NAME(object_id) AS TabloAdi,
    type_desc
FROM sys.indexes
WHERE name IS NOT NULL
ORDER BY TabloAdi;
GO

