[CmdletBinding()]
param([switch]$CheckOnly, [string]$SenderEmail, [string]$SmtpLogin)
$ErrorActionPreference = 'Stop'
if ($CheckOnly) {
    $senderAddress = 'check@example.invalid'
    $login = 'offline-check'
    $password = [guid]::NewGuid().ToString()
} else {
    if (!$SenderEmail) { $SenderEmail = Read-Host 'Brevo verified sender email' }
    if (!$SmtpLogin) { $SmtpLogin = Read-Host 'Brevo SMTP login (not the sender address)' }
    $senderAddress = $SenderEmail.Trim()
    $login = $SmtpLogin.Trim()
    if (!$login -or $login.Length -gt 128 -or $senderAddress.Length -gt 128 -or
        ([Net.Mail.MailAddress]::new($senderAddress)).Address -ne $senderAddress) { throw 'Invalid sender or login' }
    $key = Read-Host 'Brevo SMTP key (hidden; not your account password or API key)' -AsSecureString
    if (!$key.Length -or $key.Length -gt 128) { throw 'This Database Mail instance accepts 1-128 characters. Use a compatible SMTP key.' }
    $password = [Net.NetworkCredential]::new('', $key).Password
}
$db = [Data.SqlClient.SqlConnection]::new('Server=lpc:localhost;Database=msdb;Integrated Security=SSPI;Pooling=false')
try {
    $db.Open()
    $tx = $db.BeginTransaction()
    $cmd = $db.CreateCommand()
    $cmd.Transaction = $tx
    $cmd.CommandText = @'
SET XACT_ABORT ON;
DECLARE @profile sysname=N'RUFI-Brevo',@account sysname=N'RUFI-Brevo-SMTP',@id int,@pid int,@rc int;
SELECT @pid=profile_id FROM dbo.sysmail_profile WHERE name=@profile;
SELECT @id=account_id FROM dbo.sysmail_account WHERE name=@account;
IF @pid IS NULL THROW 50201,'Install 003-brevo.sql first.',1;
IF EXISTS(SELECT 1 FROM dbo.sysmail_profileaccount WHERE (profile_id=@pid AND (@id IS NULL OR account_id<>@id)) OR (account_id=@id AND profile_id<>@pid))
 THROW 50202,'Unexpected account association.',1;
IF EXISTS(SELECT 1 FROM dbo.sysmail_unsentitems WHERE profile_id=@pid) THROW 50203,'Review pending RUFI mail before changing credentials.',1;
IF @id IS NULL
 EXEC @rc=dbo.sysmail_add_account_sp @account_name=@account,@email_address=@sender,@display_name=N'RUFI State College',
  @mailserver_name=N'smtp-relay.brevo.com',@port=587,@enable_ssl=1,@use_default_credentials=0,
  @username=@login,@password=@key,@account_id=@id OUTPUT;
ELSE
 EXEC @rc=dbo.sysmail_update_account_sp @account_id=@id,@email_address=@sender,@display_name=N'RUFI State College',
  @mailserver_name=N'smtp-relay.brevo.com',@port=587,@enable_ssl=1,@use_default_credentials=0,
  @username=@login,@password=@key;
IF @rc<>0 THROW 50204,'Account setup failed.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.sysmail_profileaccount WHERE profile_id=@pid AND account_id=@id)
 EXEC @rc=dbo.sysmail_add_profileaccount_sp @profile_id=@pid,@account_id=@id,@sequence_number=1;
IF @rc<>0 OR NOT EXISTS(SELECT 1 FROM dbo.sysmail_profileaccount pa JOIN dbo.sysmail_server s ON s.account_id=pa.account_id
 WHERE pa.profile_id=@pid AND s.servername='smtp-relay.brevo.com' AND s.port=587 AND s.enable_ssl=1 AND s.username=@login)
 THROW 50205,'Profile validation failed.',1;
'@
    foreach ($item in @{sender=$senderAddress;login=$login;key=$password}.GetEnumerator()) {
        $cmd.Parameters.Add('@'+$item.Key,[Data.SqlDbType]::NVarChar,128).Value = $item.Value
    }
    [void]$cmd.ExecuteNonQuery()
    if ($CheckOnly) {
        $tx.Rollback()
        Write-Host 'Database Mail configuration test passed. Rolled back. No email sent.'
    } else {
        $tx.Commit()
        Write-Host 'RUFI-Brevo configured. No email sent. SMTP delivery still requires a test.'
    }
} finally {
    if ($cmd) { $cmd.Parameters.Clear(); $cmd.Dispose() }
    $db.Dispose()
    $password = $null
    if ($key) { $key.Dispose() }
}
