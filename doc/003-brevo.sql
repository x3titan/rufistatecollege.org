USE msdb;
GO
IF EXISTS (SELECT 1 FROM sys.configurations WHERE is_dynamic=1 AND value<>value_in_use
 AND NOT (name='min server memory (MB)' AND CONVERT(int,value)=0 AND CONVERT(int,value_in_use)=16))
 THROW 50100,'Resolve pending server configuration changes first.',1;
IF EXISTS (SELECT 1 FROM sys.configurations WHERE name='Database Mail XPs' AND value_in_use=0)
BEGIN
 IF EXISTS(SELECT 1 FROM dbo.sysmail_unsentitems) THROW 50101,'Review unsent items first.',1;
 DECLARE @advanced int=(SELECT CONVERT(int,value_in_use) FROM sys.configurations WHERE name='show advanced options');
 BEGIN TRY
  IF @advanced=0 BEGIN EXEC sys.sp_configure 'show advanced options',1; RECONFIGURE; END;
  EXEC sys.sp_configure 'Database Mail XPs',1;
  RECONFIGURE;
 END TRY
 BEGIN CATCH
  IF @advanced=0 BEGIN EXEC sys.sp_configure 'show advanced options',0; RECONFIGURE; END;
  THROW;
 END CATCH;
 IF @advanced=0 BEGIN EXEC sys.sp_configure 'show advanced options',0; RECONFIGURE; END;
END;
IF NOT EXISTS (SELECT 1 FROM dbo.sysmail_profile WHERE name=N'RUFI-Brevo')
 EXEC dbo.sysmail_add_profile_sp @profile_name=N'RUFI-Brevo', @description=N'RUFI notifications via Brevo STARTTLS';
GO
USE RUFI;
GO
IF OBJECT_ID('dbo.SendRufiMail','P') IS NULL EXEC('CREATE PROCEDURE dbo.SendRufiMail AS THROW 50102,''Not configured'',1;');
GO
ALTER PROCEDURE dbo.SendRufiMail
 @Recipient nvarchar(320),
 @Subject nvarchar(255),
 @Body nvarchar(max),
 @MailItemId int=NULL OUTPUT
AS
BEGIN
 SET NOCOUNT ON;
 SET @MailItemId=NULL;
 IF @Recipient IS NULL OR @Recipient NOT LIKE N'%_@_%._%' OR @Recipient LIKE N'%[;, ]%'
   OR @Recipient LIKE '%'+CHAR(13)+'%' OR @Recipient LIKE '%'+CHAR(10)+'%'
   OR NULLIF(LTRIM(RTRIM(@Subject)),N'') IS NULL OR @Subject LIKE '%'+CHAR(13)+'%' OR @Subject LIKE '%'+CHAR(10)+'%'
   OR NULLIF(@Body,N'') IS NULL
  THROW 50103,'Supply one recipient, a single-line subject and a non-empty message.',1;
 IF NOT EXISTS (SELECT 1 FROM msdb.dbo.sysmail_profile p
    JOIN msdb.dbo.sysmail_profileaccount pa ON pa.profile_id=p.profile_id
    JOIN msdb.dbo.sysmail_account a ON a.account_id=pa.account_id
    JOIN msdb.dbo.sysmail_server s ON s.account_id=a.account_id
    WHERE p.name=N'RUFI-Brevo' AND a.name=N'RUFI-Brevo-SMTP' AND s.servername=N'smtp-relay.brevo.com'
      AND s.port=587 AND s.enable_ssl=1 AND s.username IS NOT NULL)
  THROW 50104,'Brevo account not configured. No message queued.',1;
 EXEC msdb.dbo.sp_send_dbmail @profile_name=N'RUFI-Brevo', @recipients=@Recipient,
  @subject=@Subject, @body=@Body, @body_format='TEXT', @mailitem_id=@MailItemId OUTPUT;
END;
GO
