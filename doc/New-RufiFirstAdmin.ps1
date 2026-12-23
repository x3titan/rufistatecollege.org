param([ValidatePattern('^[A-Za-z0-9_.@-]{3,48}$')][string]$Name = 'admin')
$ErrorActionPreference = 'Stop'
$cn = New-Object System.Data.SqlClient.SqlConnection('Server=localhost;Database=RUFI;Integrated Security=SSPI;')
try {
    $cn.Open()
    $cmd = $cn.CreateCommand()
    $cmd.CommandText = @"
SET XACT_ABORT ON;
BEGIN TRAN;
IF EXISTS(SELECT 1 FROM dbo.Administrators WITH (UPDLOCK,HOLDLOCK) WHERE DeletedAt IS NULL AND PasswordHash IS NOT NULL)
    THROW 50001,'Active administrator exists. Use the admin panel.',1;
DECLARE @code varchar(48)=CONVERT(varchar(48),CRYPT_GEN_RANDOM(24),2);
INSERT dbo.Administrators(LoginName,InviteHash,InviteUntil)
VALUES(@name,HASHBYTES('SHA2_256',@code),DATEADD(hour,24,SYSDATETIME()));
INSERT dbo.AdminLog(LoginName,Operation,Target,Outcome) VALUES('local-server','bootstrap',@name,'ok');
COMMIT;
SELECT @code;
"@
    $null = $cmd.Parameters.Add('@name',[Data.SqlDbType]::NVarChar,48)
    $cmd.Parameters['@name'].Value = $Name
    $code = $cmd.ExecuteScalar()
    Write-Host "Username $Name"
    Write-Host "Activation code (valid 24 hours) $code"
} finally {
    $cn.Dispose()
}
