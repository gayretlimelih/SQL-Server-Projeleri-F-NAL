SELECT dp1.name AS RolAdi,
       dp2.name AS KullaniciAdi
FROM sys.database_role_members drm
JOIN sys.database_principals dp1
ON drm.role_principal_id = dp1.principal_id
JOIN sys.database_principals dp2
ON drm.member_principal_id = dp2.principal_id;