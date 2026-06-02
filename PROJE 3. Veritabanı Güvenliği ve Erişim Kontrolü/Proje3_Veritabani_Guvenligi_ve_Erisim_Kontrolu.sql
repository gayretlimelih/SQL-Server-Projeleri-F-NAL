/* ============================================================
   BLM4522 - PROJE 3
   VERÝTABANI GÜVENLÝÐÝ VE ERÝÞÝM KONTROLÜ

USE master;
GO

IF DB_ID('Proje3_GuvenlikDB') IS NOT NULL
BEGIN
    ALTER DATABASE Proje3_GuvenlikDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Proje3_GuvenlikDB;
END
GO

CREATE DATABASE Proje3_GuvenlikDB;
GO

USE Proje3_GuvenlikDB;
GO

/* ============================================================
   1. TABLOLAR
   ============================================================ */

CREATE TABLE Musteriler (
    MusteriID INT IDENTITY(1,1) PRIMARY KEY,
    AdSoyad NVARCHAR(100) NOT NULL,
    Email NVARCHAR(150) NOT NULL,
    Telefon NVARCHAR(20),
    TCKimlikNo NVARCHAR(11),
    KrediKartNo NVARCHAR(19),
    Bakiye DECIMAL(18,2),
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

CREATE TABLE GuvenlikLoglari (
    LogID INT IDENTITY(1,1) PRIMARY KEY,
    KullaniciAdi NVARCHAR(100),
    IslemTuru NVARCHAR(100),
    Aciklama NVARCHAR(500),
    IslemTarihi DATETIME DEFAULT GETDATE()
);
GO

/* ============================================================
   2. YÜKSEK MÝKTARDA VERÝ EKLEME
   5000 müþteri + 20000 iþlem
   ============================================================ */

DECLARE @i INT = 1;

WHILE @i <= 5000
BEGIN
    INSERT INTO Musteriler
    (
        AdSoyad, Email, Telefon, TCKimlikNo, KrediKartNo, Bakiye
    )
    VALUES
    (
        CONCAT('Musteri ', @i),
        CONCAT('musteri', @i, '@mail.com'),
        CONCAT('05', RIGHT('000000000' + CAST(@i AS VARCHAR), 9)),
        RIGHT('10000000000' + CAST(@i AS VARCHAR), 11),
        CONCAT('5520-0000-0000-', RIGHT('0000' + CAST(@i AS VARCHAR), 4)),
        ABS(CHECKSUM(NEWID())) % 100000 + 1000
    );

    SET @i = @i + 1;
END
GO

DECLARE @j INT = 1;

WHILE @j <= 20000
BEGIN
    INSERT INTO Islemler
    (
        MusteriID, IslemTuru, Tutar
    )
    VALUES
    (
        ABS(CHECKSUM(NEWID())) % 5000 + 1,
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
   3. SQL SERVER AUTHENTICATION
   LOGIN - USER - ROLE - YETKÝ
   ============================================================ */

USE master;
GO

IF EXISTS (SELECT * FROM sys.sql_logins WHERE name = 'guvenlik_admin')
    DROP LOGIN guvenlik_admin;
GO

IF EXISTS (SELECT * FROM sys.sql_logins WHERE name = 'rapor_kullanici')
    DROP LOGIN rapor_kullanici;
GO

IF EXISTS (SELECT * FROM sys.sql_logins WHERE name = 'sinirli_kullanici')
    DROP LOGIN sinirli_kullanici;
GO

CREATE LOGIN guvenlik_admin 
WITH PASSWORD = 'Admin12345!', CHECK_POLICY = OFF;

CREATE LOGIN rapor_kullanici 
WITH PASSWORD = 'Rapor12345!', CHECK_POLICY = OFF;

CREATE LOGIN sinirli_kullanici 
WITH PASSWORD = 'Sinirli12345!', CHECK_POLICY = OFF;
GO

USE Proje3_GuvenlikDB;
GO

CREATE USER guvenlik_admin FOR LOGIN guvenlik_admin;
CREATE USER rapor_kullanici FOR LOGIN rapor_kullanici;
CREATE USER sinirli_kullanici FOR LOGIN sinirli_kullanici;
GO

CREATE ROLE Rol_Admin;
CREATE ROLE Rol_Raporlama;
CREATE ROLE Rol_Sinirli;
GO

ALTER ROLE Rol_Admin ADD MEMBER guvenlik_admin;
ALTER ROLE Rol_Raporlama ADD MEMBER rapor_kullanici;
ALTER ROLE Rol_Sinirli ADD MEMBER sinirli_kullanici;
GO

GRANT SELECT, INSERT, UPDATE, DELETE ON Musteriler TO Rol_Admin;
GRANT SELECT, INSERT, UPDATE, DELETE ON Islemler TO Rol_Admin;
GRANT SELECT ON GuvenlikLoglari TO Rol_Admin;

GRANT SELECT ON Musteriler TO Rol_Raporlama;
GRANT SELECT ON Islemler TO Rol_Raporlama;

GRANT SELECT ON Musteriler TO Rol_Sinirli;

DENY SELECT ON Musteriler(TCKimlikNo) TO Rol_Sinirli;
DENY SELECT ON Musteriler(KrediKartNo) TO Rol_Sinirli;
DENY INSERT, UPDATE, DELETE ON Musteriler TO Rol_Sinirli;
GO

/* ============================================================
   4. WINDOWS AUTHENTICATION
   Kendi Windows kullanýcýn için eriþim tanýmlama
   ============================================================ */

USE master;
GO

IF NOT EXISTS 
(
    SELECT * FROM sys.server_principals 
    WHERE name = 'DESKTOP-EMBG70K\Melih'
)
BEGIN
    CREATE LOGIN [DESKTOP-EMBG70K\Melih] FROM WINDOWS;
END
GO

USE Proje3_GuvenlikDB;
GO

IF NOT EXISTS 
(
    SELECT * FROM sys.database_principals 
    WHERE name = 'DESKTOP-EMBG70K\Melih'
)
BEGIN
    CREATE USER [DESKTOP-EMBG70K\Melih] FOR LOGIN [DESKTOP-EMBG70K\Melih];
END
GO

ALTER ROLE Rol_Admin ADD MEMBER [DESKTOP-EMBG70K\Melih];
GO

/* ============================================================
   5. HASSAS VERÝ ÞÝFRELEME
   AES_256 + CERTIFICATE + SYMMETRIC KEY
   ============================================================ */

CREATE MASTER KEY 
ENCRYPTION BY PASSWORD = 'MasterKey12345!';
GO

CREATE CERTIFICATE MusteriSertifikasi
WITH SUBJECT = 'Musteri Hassas Veri Sertifikasi';
GO

CREATE SYMMETRIC KEY MusteriSimetrikAnahtar
WITH ALGORITHM = AES_256
ENCRYPTION BY CERTIFICATE MusteriSertifikasi;
GO

ALTER TABLE Musteriler
ADD 
    SifreliTCKimlik VARBINARY(MAX),
    SifreliKrediKart VARBINARY(MAX);
GO

OPEN SYMMETRIC KEY MusteriSimetrikAnahtar
DECRYPTION BY CERTIFICATE MusteriSertifikasi;

UPDATE Musteriler
SET 
    SifreliTCKimlik = EncryptByKey(Key_GUID('MusteriSimetrikAnahtar'), TCKimlikNo),
    SifreliKrediKart = EncryptByKey(Key_GUID('MusteriSimetrikAnahtar'), KrediKartNo);

CLOSE SYMMETRIC KEY MusteriSimetrikAnahtar;
GO

OPEN SYMMETRIC KEY MusteriSimetrikAnahtar
DECRYPTION BY CERTIFICATE MusteriSertifikasi;

SELECT TOP 10
    MusteriID,
    AdSoyad,
    CONVERT(NVARCHAR(11), DecryptByKey(SifreliTCKimlik)) AS CozulmusTCKimlik,
    CONVERT(NVARCHAR(19), DecryptByKey(SifreliKrediKart)) AS CozulmusKrediKart
FROM Musteriler;

CLOSE SYMMETRIC KEY MusteriSimetrikAnahtar;
GO

/* ============================================================
   6. TDE - TRANSPARENT DATA ENCRYPTION
   SQL Server Express sürümde desteklenmeyebilir.
   Hata verirse proje yine kolon þifreleme ile devam eder.
   ============================================================ */

USE master;
GO

IF NOT EXISTS 
(
    SELECT * FROM sys.certificates 
    WHERE name = 'Proje3_TDE_Certificate'
)
BEGIN
    CREATE CERTIFICATE Proje3_TDE_Certificate
    WITH SUBJECT = 'Proje3 TDE Certificate';
END
GO

USE Proje3_GuvenlikDB;
GO

BEGIN TRY
    CREATE DATABASE ENCRYPTION KEY
    WITH ALGORITHM = AES_256
    ENCRYPTION BY SERVER CERTIFICATE Proje3_TDE_Certificate;

    ALTER DATABASE Proje3_GuvenlikDB
    SET ENCRYPTION ON;
END TRY
BEGIN CATCH
    PRINT 'TDE bu SQL Server sürümünde desteklenmiyor olabilir. Kolon bazlý AES þifreleme uygulanmýþtýr.';
    PRINT ERROR_MESSAGE();
END CATCH;
GO

SELECT 
    DB_NAME(database_id) AS VeritabaniAdi,
    encryption_state,
    percent_complete,
    key_algorithm,
    key_length
FROM sys.dm_database_encryption_keys;
GO

/* ============================================================
   7. SQL INJECTION TESTLERÝ
   Güvensiz prosedür + güvenli prosedür
   ============================================================ */

USE Proje3_GuvenlikDB;
GO

CREATE OR ALTER PROCEDURE Sp_GuvensizMusteriAra
    @Email NVARCHAR(150)
AS
BEGIN
    DECLARE @SQL NVARCHAR(MAX);

    SET @SQL = 
    'SELECT MusteriID, AdSoyad, Email, Telefon 
     FROM Musteriler 
     WHERE Email = ''' + @Email + '''';

    EXEC(@SQL);
END;
GO

CREATE OR ALTER PROCEDURE Sp_GuvenliMusteriAra
    @Email NVARCHAR(150)
AS
BEGIN
    SELECT MusteriID, AdSoyad, Email, Telefon
    FROM Musteriler
    WHERE Email = @Email;
END;
GO

PRINT 'Normal güvenli arama sonucu';
EXEC Sp_GuvenliMusteriAra @Email = 'musteri10@mail.com';
GO

PRINT 'SQL Injection denemesi - güvenli prosedür';
EXEC Sp_GuvenliMusteriAra @Email = ''' OR 1=1 --';
GO

PRINT 'SQL Injection denemesi - güvensiz prosedür';
EXEC Sp_GuvensizMusteriAra @Email = ''' OR 1=1 --';
GO

/* ============================================================
   8. AUDIT LOG TRIGGERLARI
   INSERT - UPDATE - DELETE aktiviteleri izlenir
   ============================================================ */

CREATE OR ALTER TRIGGER Trg_Musteri_Insert_Log
ON Musteriler
AFTER INSERT
AS
BEGIN
    INSERT INTO GuvenlikLoglari
    (
        KullaniciAdi, IslemTuru, Aciklama
    )
    SELECT 
        SYSTEM_USER,
        'INSERT',
        CONCAT('Yeni müþteri eklendi. MusteriID: ', MusteriID)
    FROM inserted;
END;
GO

CREATE OR ALTER TRIGGER Trg_Musteri_Update_Log
ON Musteriler
AFTER UPDATE
AS
BEGIN
    INSERT INTO GuvenlikLoglari
    (
        KullaniciAdi, IslemTuru, Aciklama
    )
    SELECT 
        SYSTEM_USER,
        'UPDATE',
        CONCAT('Müþteri bilgisi güncellendi. MusteriID: ', MusteriID)
    FROM inserted;
END;
GO

CREATE OR ALTER TRIGGER Trg_Musteri_Delete_Log
ON Musteriler
AFTER DELETE
AS
BEGIN
    INSERT INTO GuvenlikLoglari
    (
        KullaniciAdi, IslemTuru, Aciklama
    )
    SELECT 
        SYSTEM_USER,
        'DELETE',
        CONCAT('Müþteri silindi. MusteriID: ', MusteriID)
    FROM deleted;
END;
GO

INSERT INTO Musteriler
(
    AdSoyad, Email, Telefon, TCKimlikNo, KrediKartNo, Bakiye
)
VALUES
(
    'Audit Test Kullanici',
    'audit@test.com',
    '05555555555',
    '12345678901',
    '5520-1111-2222-3333',
    50000
);
GO

UPDATE Musteriler
SET Bakiye = 75000
WHERE Email = 'audit@test.com';
GO

SELECT TOP 20 *
FROM GuvenlikLoglari
ORDER BY LogID DESC;
GO

/* ============================================================
   9. SQL SERVER AUDIT
   C:\SQLAudit klasörü önceden oluþturulmuþ olmalý
   ============================================================ */

USE master;
GO

IF EXISTS 
(
    SELECT * FROM sys.server_file_audits 
    WHERE name = 'Proje3_Server_Audit'
)
BEGIN
    ALTER SERVER AUDIT Proje3_Server_Audit 
    WITH (STATE = OFF);

    DROP SERVER AUDIT Proje3_Server_Audit;
END
GO

CREATE SERVER AUDIT Proje3_Server_Audit
TO FILE 
(
    FILEPATH = 'C:\SQLAudit\',
    MAXSIZE = 100 MB,
    MAX_ROLLOVER_FILES = 10
)
WITH 
(
    ON_FAILURE = CONTINUE
);
GO

ALTER SERVER AUDIT Proje3_Server_Audit
WITH (STATE = ON);
GO

USE Proje3_GuvenlikDB;
GO

IF EXISTS 
(
    SELECT * FROM sys.database_audit_specifications 
    WHERE name = 'Proje3_Database_Audit'
)
BEGIN
    ALTER DATABASE AUDIT SPECIFICATION Proje3_Database_Audit 
    WITH (STATE = OFF);

    DROP DATABASE AUDIT SPECIFICATION Proje3_Database_Audit;
END
GO

CREATE DATABASE AUDIT SPECIFICATION Proje3_Database_Audit
FOR SERVER AUDIT Proje3_Server_Audit
ADD (SELECT ON DATABASE::Proje3_GuvenlikDB BY public),
ADD (INSERT ON DATABASE::Proje3_GuvenlikDB BY public),
ADD (UPDATE ON DATABASE::Proje3_GuvenlikDB BY public),
ADD (DELETE ON DATABASE::Proje3_GuvenlikDB BY public)
WITH (STATE = ON);
GO

SELECT TOP 100
    event_time,
    action_id,
    succeeded,
    server_principal_name,
    database_name,
    statement
FROM sys.fn_get_audit_file('C:\SQLAudit\*.sqlaudit', DEFAULT, DEFAULT)
ORDER BY event_time DESC;
GO

/* ============================================================
   10. GÜVENLÝK RAPOR SORGULARI
   Hocaya gösterilecek çýktýlar
   ============================================================ */

SELECT 
    COUNT(*) AS ToplamMusteriSayisi
FROM Musteriler;
GO

SELECT 
    COUNT(*) AS ToplamIslemSayisi
FROM Islemler;
GO

SELECT 
    name AS KullaniciAdi,
    type_desc AS KullaniciTipi,
    create_date
FROM sys.database_principals
WHERE type IN ('S', 'U');
GO

SELECT 
    dp1.name AS RolAdi,
    dp2.name AS KullaniciAdi
FROM sys.database_role_members drm
JOIN sys.database_principals dp1 
    ON drm.role_principal_id = dp1.principal_id
JOIN sys.database_principals dp2 
    ON drm.member_principal_id = dp2.principal_id;
GO

SELECT 
    OBJECT_NAME(major_id) AS NesneAdi,
    USER_NAME(grantee_principal_id) AS YetkiVerilen,
    permission_name AS Yetki,
    state_desc AS Durum
FROM sys.database_permissions
ORDER BY NesneAdi;
GO

SELECT TOP 20 *
FROM GuvenlikLoglari
ORDER BY IslemTarihi DESC;
GO

SELECT 
    audit_id,
    name,
    create_date,
    is_state_enabled
FROM sys.server_file_audits;
GO

SELECT 
    name,
    is_state_enabled
FROM sys.database_audit_specifications;
GO