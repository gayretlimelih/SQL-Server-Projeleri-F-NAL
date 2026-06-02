/* ============================================================
   BLM4522 - PROJE 7
   VERÝTABANI YEDEKLEME VE OTOMASYON ÇALIÞMASI
   SQL SERVER - TEK DOSYA FINAL KOD
   ============================================================ */

USE master;
GO

IF DB_ID('Proje7_YedeklemeDB') IS NOT NULL
BEGIN
    ALTER DATABASE Proje7_YedeklemeDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Proje7_YedeklemeDB;
END
GO

CREATE DATABASE Proje7_YedeklemeDB;
GO

ALTER DATABASE Proje7_YedeklemeDB SET RECOVERY FULL;
GO

USE Proje7_YedeklemeDB;
GO

/* ============================================================
   1. TABLOLAR
   ============================================================ */

CREATE TABLE Musteriler (
    MusteriID INT IDENTITY(1,1) PRIMARY KEY,
    AdSoyad NVARCHAR(100) NOT NULL,
    Email NVARCHAR(150) NOT NULL,
    Telefon NVARCHAR(20),
    KayitTarihi DATETIME DEFAULT GETDATE()
);

CREATE TABLE Islemler (
    IslemID INT IDENTITY(1,1) PRIMARY KEY,
    MusteriID INT NOT NULL,
    IslemTuru NVARCHAR(50),
    Tutar DECIMAL(18,2),
    IslemTarihi DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (MusteriID) REFERENCES Musteriler(MusteriID)
);

CREATE TABLE YedeklemeLoglari (
    LogID INT IDENTITY(1,1) PRIMARY KEY,
    VeritabaniAdi NVARCHAR(100),
    YedekTipi NVARCHAR(50),
    YedekDosyaYolu NVARCHAR(500),
    Durum NVARCHAR(50),
    Aciklama NVARCHAR(1000),
    BaslamaZamani DATETIME,
    BitisZamani DATETIME,
    OlusturanKullanici NVARCHAR(100) DEFAULT SYSTEM_USER
);

CREATE TABLE YedeklemeUyarilari (
    UyariID INT IDENTITY(1,1) PRIMARY KEY,
    VeritabaniAdi NVARCHAR(100),
    UyariTipi NVARCHAR(100),
    UyariMesaji NVARCHAR(1000),
    UyariTarihi DATETIME DEFAULT GETDATE(),
    Durum NVARCHAR(50) DEFAULT 'Aktif'
);

CREATE TABLE OtomasyonPlanlari (
    PlanID INT IDENTITY(1,1) PRIMARY KEY,
    JobAdi NVARCHAR(150),
    YedekTipi NVARCHAR(50),
    CalismaSikligi NVARCHAR(100),
    Aciklama NVARCHAR(500),
    Aktif BIT DEFAULT 1,
    OlusturmaTarihi DATETIME DEFAULT GETDATE()
);
GO

/* ============================================================
   2. YÜKSEK MÝKTARDA TEST VERÝSÝ
   10000 müþteri + 50000 iþlem
   ============================================================ */

DECLARE @i INT = 1;

WHILE @i <= 10000
BEGIN
    INSERT INTO Musteriler (AdSoyad, Email, Telefon)
    VALUES
    (
        CONCAT('Musteri ', @i),
        CONCAT('musteri', @i, '@mail.com'),
        CONCAT('05', RIGHT('000000000' + CAST(@i AS VARCHAR), 9))
    );

    SET @i = @i + 1;
END
GO

DECLARE @j INT = 1;

WHILE @j <= 50000
BEGIN
    INSERT INTO Islemler (MusteriID, IslemTuru, Tutar)
    VALUES
    (
        ABS(CHECKSUM(NEWID())) % 10000 + 1,
        CASE 
            WHEN @j % 3 = 0 THEN 'Para Yatirma'
            WHEN @j % 3 = 1 THEN 'Para Cekme'
            ELSE 'Havale'
        END,
        ABS(CHECKSUM(NEWID())) % 50000 + 100
    );

    SET @j = @j + 1;
END
GO

/* ============================================================
   3. OTOMASYON PLANI
   SQL Server Agent mantýðýný temsil eder
   ============================================================ */

INSERT INTO OtomasyonPlanlari
(JobAdi, YedekTipi, CalismaSikligi, Aciklama)
VALUES
('Gunluk_Tam_Yedekleme_Job', 'FULL', 'Her gün 23:00', 'Veritabanýnýn günlük tam yedeðini alýr.'),
('Saatlik_Log_Yedekleme_Job', 'LOG', 'Her saat', 'Transaction log yedeði alýr.'),
('Haftalik_Fark_Yedekleme_Job', 'DIFFERENTIAL', 'Her pazar 22:00', 'Haftalýk fark yedeði alýr.'),
('Yedekleme_Raporlama_Job', 'REPORT', 'Her gün 23:30', 'Yedekleme sonuçlarýný kontrol eder ve raporlar.');
GO

/* ============================================================
   4. TAM YEDEK ALMA PROSEDÜRÜ
   ============================================================ */

CREATE OR ALTER PROCEDURE Sp_TamYedekAl
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Baslama DATETIME = GETDATE();
    DECLARE @Bitis DATETIME;
    DECLARE @Dosya NVARCHAR(500);

    SET @Dosya = 'C:\SQLBackups\Proje7_YedeklemeDB_FULL.bak';

    BEGIN TRY
        BACKUP DATABASE Proje7_YedeklemeDB
        TO DISK = @Dosya
        WITH INIT, COMPRESSION, STATS = 10;

        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'FULL', @Dosya, 'Baþarýlý',
            'Tam veritabaný yedeði baþarýyla alýndý.',
            @Baslama, @Bitis
        );
    END TRY
    BEGIN CATCH
        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'FULL', @Dosya, 'Baþarýsýz',
            ERROR_MESSAGE(),
            @Baslama, @Bitis
        );

        INSERT INTO YedeklemeUyarilari
        (
            VeritabaniAdi, UyariTipi, UyariMesaji
        )
        VALUES
        (
            'Proje7_YedeklemeDB',
            'Tam Yedekleme Hatasý',
            ERROR_MESSAGE()
        );
    END CATCH
END;
GO

/* ============================================================
   5. FARK YEDEK ALMA PROSEDÜRÜ
   ============================================================ */

CREATE OR ALTER PROCEDURE Sp_FarkYedekAl
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Baslama DATETIME = GETDATE();
    DECLARE @Bitis DATETIME;
    DECLARE @Dosya NVARCHAR(500);

    SET @Dosya = 'C:\SQLBackups\Proje7_YedeklemeDB_DIFF.bak';

    BEGIN TRY
        BACKUP DATABASE Proje7_YedeklemeDB
        TO DISK = @Dosya
        WITH DIFFERENTIAL, INIT, COMPRESSION, STATS = 10;

        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'DIFFERENTIAL', @Dosya, 'Baþarýlý',
            'Fark yedeði baþarýyla alýndý.',
            @Baslama, @Bitis
        );
    END TRY
    BEGIN CATCH
        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'DIFFERENTIAL', @Dosya, 'Baþarýsýz',
            ERROR_MESSAGE(),
            @Baslama, @Bitis
        );

        INSERT INTO YedeklemeUyarilari
        (
            VeritabaniAdi, UyariTipi, UyariMesaji
        )
        VALUES
        (
            'Proje7_YedeklemeDB',
            'Fark Yedekleme Hatasý',
            ERROR_MESSAGE()
        );
    END CATCH
END;
GO

/* ============================================================
   6. LOG YEDEK ALMA PROSEDÜRÜ
   ============================================================ */

CREATE OR ALTER PROCEDURE Sp_LogYedekAl
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Baslama DATETIME = GETDATE();
    DECLARE @Bitis DATETIME;
    DECLARE @Dosya NVARCHAR(500);

    SET @Dosya = 'C:\SQLBackups\Proje7_YedeklemeDB_LOG.trn';

    BEGIN TRY
        BACKUP LOG Proje7_YedeklemeDB
        TO DISK = @Dosya
        WITH INIT, COMPRESSION, STATS = 10;

        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'LOG', @Dosya, 'Baþarýlý',
            'Transaction log yedeði baþarýyla alýndý.',
            @Baslama, @Bitis
        );
    END TRY
    BEGIN CATCH
        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'LOG', @Dosya, 'Baþarýsýz',
            ERROR_MESSAGE(),
            @Baslama, @Bitis
        );

        INSERT INTO YedeklemeUyarilari
        (
            VeritabaniAdi, UyariTipi, UyariMesaji
        )
        VALUES
        (
            'Proje7_YedeklemeDB',
            'Log Yedekleme Hatasý',
            ERROR_MESSAGE()
        );
    END CATCH
END;
GO

/* ============================================================
   7. YEDEKLEME RAPORU PROSEDÜRÜ
   ============================================================ */

CREATE OR ALTER PROCEDURE Sp_YedeklemeRaporu
AS
BEGIN
    SELECT 
        LogID,
        VeritabaniAdi,
        YedekTipi,
        Durum,
        YedekDosyaYolu,
        BaslamaZamani,
        BitisZamani,
        DATEDIFF(SECOND, BaslamaZamani, BitisZamani) AS SureSaniye,
        Aciklama
    FROM YedeklemeLoglari
    ORDER BY LogID DESC;
END;
GO

/* ============================================================
   8. BAÞARISIZ YEDEK UYARI TESTÝ
   Hatalý dosya yolu ile bilinçli baþarýsýzlýk simülasyonu
   ============================================================ */

CREATE OR ALTER PROCEDURE Sp_BasarisizYedekTesti
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Baslama DATETIME = GETDATE();
    DECLARE @Bitis DATETIME;
    DECLARE @Dosya NVARCHAR(500);

    SET @Dosya = 'Z:\OlmayanKlasor\Basarisiz_Yedek.bak';

    BEGIN TRY
        BACKUP DATABASE Proje7_YedeklemeDB
        TO DISK = @Dosya
        WITH INIT, STATS = 10;

        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'TEST', @Dosya, 'Baþarýlý',
            'Beklenmeyen þekilde baþarýlý oldu.',
            @Baslama, @Bitis
        );
    END TRY
    BEGIN CATCH
        SET @Bitis = GETDATE();

        INSERT INTO YedeklemeLoglari
        (
            VeritabaniAdi, YedekTipi, YedekDosyaYolu, Durum,
            Aciklama, BaslamaZamani, BitisZamani
        )
        VALUES
        (
            'Proje7_YedeklemeDB', 'TEST', @Dosya, 'Baþarýsýz',
            ERROR_MESSAGE(),
            @Baslama, @Bitis
        );

        INSERT INTO YedeklemeUyarilari
        (
            VeritabaniAdi, UyariTipi, UyariMesaji
        )
        VALUES
        (
            'Proje7_YedeklemeDB',
            'Otomatik Yedekleme Uyarýsý',
            'Yedekleme iþlemi baþarýsýz oldu: ' + ERROR_MESSAGE()
        );
    END CATCH
END;
GO

/* ============================================================
   9. YEDEKLERÝ ÇALIÞTIRMA
   ============================================================ */

EXEC Sp_TamYedekAl;
GO

INSERT INTO Musteriler (AdSoyad, Email, Telefon)
VALUES ('Yedek Sonrasi Test Kullanici', 'yedektest@mail.com', '05555555555');
GO

EXEC Sp_FarkYedekAl;
GO

INSERT INTO Islemler (MusteriID, IslemTuru, Tutar)
VALUES (1, 'Yedek Test Islemi', 9999);
GO

EXEC Sp_LogYedekAl;
GO

EXEC Sp_BasarisizYedekTesti;
GO

/* ============================================================
   10. FINAL RAPOR SORGULARI
   ============================================================ */

SELECT COUNT(*) AS ToplamMusteriSayisi FROM Musteriler;
GO

SELECT COUNT(*) AS ToplamIslemSayisi FROM Islemler;
GO

SELECT *
FROM OtomasyonPlanlari
ORDER BY PlanID;
GO

EXEC Sp_YedeklemeRaporu;
GO

SELECT *
FROM YedeklemeUyarilari
ORDER BY UyariID DESC;
GO

SELECT 
    database_name,
    backup_start_date,
    backup_finish_date,
    type AS BackupType,
    physical_device_name
FROM msdb.dbo.backupset bs
INNER JOIN msdb.dbo.backupmediafamily bmf
    ON bs.media_set_id = bmf.media_set_id
WHERE database_name = 'Proje7_YedeklemeDB'
ORDER BY backup_finish_date DESC;
GO

