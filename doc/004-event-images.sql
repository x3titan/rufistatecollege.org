USE RUFI;
GO
IF COL_LENGTH('dbo.Events','ImagePath') IS NULL ALTER TABLE dbo.Events ADD ImagePath varchar(100) NULL;
IF OBJECT_ID('dbo.EventImageSequence','SO') IS NULL EXEC('CREATE SEQUENCE dbo.EventImageSequence AS bigint START WITH 1 INCREMENT BY 1');
GO
IF OBJECT_ID('dbo.EventImageRequest','P') IS NULL EXEC('CREATE PROCEDURE dbo.EventImageRequest AS RETURN 0');
GO
ALTER PROCEDURE dbo.EventImageRequest @token varchar(64), @eventId int, @phase varchar(12), @imageId bigint=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @admin int,@username nvarchar(48),@path varchar(100),@n bigint;
 BEGIN TRAN;
 SELECT @admin=a.AdminId,@username=a.LoginName FROM dbo.Administrators a WITH(UPDLOCK,HOLDLOCK)
 JOIN dbo.AdminSessions s ON s.AdminId=a.AdminId
 WHERE s.TokenHash=HASHBYTES('SHA2_256',@token) AND s.ExpiresAt>SYSDATETIME() AND a.DeletedAt IS NULL;
 IF @admin IS NULL BEGIN COMMIT; SELECT 'expired' S,'' A; RETURN; END;
 IF NOT EXISTS(SELECT 1 FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventId=@eventId)
 BEGIN COMMIT; SELECT 'missing' S,'' A; RETURN; END;
 IF @phase='reserve'
 BEGIN
  SET @n=NEXT VALUE FOR dbo.EventImageSequence;
  COMMIT; SELECT 'ok' S,CONVERT(varchar(20),@n) A; RETURN;
 END;
 IF @phase='save' AND @imageId>0 AND @imageId<=999999999999
 BEGIN
  SET @path='/uploads/events/'+RIGHT('000000'+CONVERT(varchar(20),(@imageId-1)/1000),6)+'/'+RIGHT('000000000000'+CONVERT(varchar(20),@imageId),12)+'.jpg';
  UPDATE dbo.Events SET ImagePath=@path WHERE EventId=@eventId;
  INSERT dbo.AdminLog(ActorId,LoginName,Operation,Target,Outcome)
   VALUES(@admin,@username,'eventImage',CONCAT('#',@eventId),'ok');
  COMMIT; SELECT 'ok' S,@path A; RETURN;
 END;
 IF @phase='remove'
 BEGIN
  UPDATE dbo.Events SET ImagePath=NULL WHERE EventId=@eventId AND ImagePath IS NOT NULL;
  IF @@ROWCOUNT>0 INSERT dbo.AdminLog(ActorId,LoginName,Operation,Target,Outcome)
   VALUES(@admin,@username,'eventImageRemoved',CONCAT('#',@eventId),'ok');
  COMMIT; SELECT 'ok' S,'' A; RETURN;
 END;
 COMMIT; SELECT 'invalid' S,'' A;
END;
GO
