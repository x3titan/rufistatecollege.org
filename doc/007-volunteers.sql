USE RUFI;
GO
IF OBJECT_ID('dbo.Volunteers','U') IS NULL
BEGIN
 CREATE TABLE dbo.Volunteers(
  VolunteerId int IDENTITY PRIMARY KEY, DisplayName nvarchar(120) NOT NULL,
  Biography nvarchar(2000) NOT NULL, PublicContact nvarchar(254) NULL,
  ImagePath varchar(100) NULL, DisplayOrder int NOT NULL DEFAULT 0,
  IsPublished bit NOT NULL DEFAULT 0, DeletedAt datetime2 NULL,
  DeletedBy int NULL REFERENCES dbo.Administrators(AdminId)
 );
END;
GO
IF OBJECT_ID('dbo.VolunteerContactAttempts','U') IS NULL
BEGIN
 CREATE TABLE dbo.VolunteerContactAttempts(AddressHash binary(32) NOT NULL,CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME());
 CREATE INDEX IX_VolunteerContactAttempts_Address ON dbo.VolunteerContactAttempts(AddressHash,CreatedAt);
END;
GO
IF OBJECT_ID('dbo.VolunteerRequest','P') IS NULL EXEC('CREATE PROCEDURE dbo.VolunteerRequest AS RETURN 0');
GO
ALTER PROCEDURE dbo.VolunteerRequest
 @op varchar(20),@token varchar(64)='',@id int=0,@name nvarchar(120)='',
 @bio nvarchar(2000)='',@contact nvarchar(254)='',@sort int=0,@published bit=0,@imageId bigint=0,
 @visitorName nvarchar(120)='',@visitorEmail nvarchar(254)='',@message nvarchar(2000)='',@remote varchar(128)=''
AS
BEGIN
 SET NOCOUNT ON;SET XACT_ABORT ON;
 DECLARE @uid int,@who nvarchar(48),@n bigint,@path varchar(100),@changed bit=0;
 IF @op='public'
 BEGIN
  SELECT 'volunteer' S,CONVERT(varchar,VolunteerId) A,DisplayName B,Biography C,
   CASE WHEN PublicContact LIKE '%_@_%._%' AND PublicContact NOT LIKE '%[;, ]%' THEN '1' ELSE '0' END D,ISNULL(ImagePath,'') E
  FROM dbo.Volunteers WHERE IsPublished=1 AND DeletedAt IS NULL ORDER BY DisplayOrder,VolunteerId;
  RETURN;
 END;
 IF @op='contact'
 BEGIN
  DECLARE @recipient nvarchar(254),@mailId int,@mailBody nvarchar(max),@addressHash binary(32)=HASHBYTES('SHA2_256',@remote);
  IF @remote='' OR LEN(LTRIM(RTRIM(@visitorName)))=0 OR LEN(LTRIM(RTRIM(@message)))=0
    OR @visitorEmail NOT LIKE '%_@_%._%' OR @visitorEmail LIKE '%[;, ]%'
    OR @visitorEmail LIKE '%'+CHAR(13)+'%' OR @visitorEmail LIKE '%'+CHAR(10)+'%'
   BEGIN SELECT 'invalid' S; RETURN; END;
  BEGIN TRAN;
  IF (SELECT COUNT(*) FROM dbo.VolunteerContactAttempts WITH(UPDLOCK,HOLDLOCK)
       WHERE AddressHash=@addressHash AND CreatedAt>DATEADD(minute,-10,SYSDATETIME()))>=5
   BEGIN COMMIT;SELECT 'limited' S;RETURN;END;
  INSERT dbo.VolunteerContactAttempts(AddressHash) VALUES(@addressHash);
  SELECT @recipient=PublicContact FROM dbo.Volunteers WITH(UPDLOCK,HOLDLOCK)
   WHERE VolunteerId=@id AND IsPublished=1 AND DeletedAt IS NULL;
  IF @recipient IS NULL OR @recipient NOT LIKE '%_@_%._%' OR @recipient LIKE '%[;, ]%'
   BEGIN COMMIT;SELECT 'unavailable' S;RETURN;END;
  SET @mailBody=N'A visitor sent you a message through the RUFI website.'+CHAR(13)+CHAR(10)+CHAR(13)+CHAR(10)
   +N'Name: '+@visitorName+CHAR(13)+CHAR(10)+N'Reply email: '+@visitorEmail+CHAR(13)+CHAR(10)+CHAR(13)+CHAR(10)+@message;
  BEGIN TRY
   EXEC dbo.SendRufiMail @Recipient=@recipient,@Subject=N'RUFI volunteer contact',@Body=@mailBody,@MailItemId=@mailId OUTPUT;
   IF @mailId IS NULL THROW 50206,'Unable to queue',1;
   COMMIT;SELECT 'ok' S;RETURN;
  END TRY
  BEGIN CATCH
   IF @@TRANCOUNT>0 ROLLBACK;
   SELECT 'error' S;RETURN;
  END CATCH;
 END;
 BEGIN TRAN;
 SELECT @uid=a.AdminId,@who=a.LoginName FROM dbo.Administrators a WITH(UPDLOCK,HOLDLOCK)
 JOIN dbo.AdminSessions s ON s.AdminId=a.AdminId
 WHERE s.TokenHash=HASHBYTES('SHA2_256',@token) AND s.ExpiresAt>SYSDATETIME() AND a.DeletedAt IS NULL;
 IF @uid IS NULL BEGIN COMMIT;SELECT 'expired' S;RETURN;END;
 IF @op='list'
 BEGIN
  COMMIT;
  SELECT 'volunteer' S,CONVERT(varchar,VolunteerId) A,DisplayName B,Biography C,
   ISNULL(PublicContact,'') D,ISNULL(ImagePath,'') E,CONVERT(varchar,DisplayOrder) F,
   CONVERT(char(1),IsPublished) G
  FROM dbo.Volunteers WHERE DeletedAt IS NULL ORDER BY DisplayOrder,VolunteerId;
  RETURN;
 END;
 IF @op='save'
 BEGIN
  IF LEN(LTRIM(RTRIM(@name)))=0 OR LEN(LTRIM(RTRIM(@bio)))=0
   BEGIN COMMIT;SELECT 'invalid' S;RETURN;END;
  IF @id=0
  BEGIN
   INSERT dbo.Volunteers(DisplayName,Biography,PublicContact,DisplayOrder,IsPublished)
    VALUES(@name,@bio,NULLIF(@contact,''),@sort,@published);
   SET @id=SCOPE_IDENTITY();SET @changed=1;
  END
  ELSE
  BEGIN
   UPDATE dbo.Volunteers SET DisplayName=@name,Biography=@bio,PublicContact=NULLIF(@contact,''),
    DisplayOrder=@sort,IsPublished=@published WHERE VolunteerId=@id AND DeletedAt IS NULL;
   IF @@ROWCOUNT>0 SET @changed=1;
  END;
 END
 ELSE IF @op='delete'
 BEGIN
  UPDATE dbo.Volunteers SET DeletedAt=SYSDATETIME(),DeletedBy=@uid,IsPublished=0 WHERE VolunteerId=@id AND DeletedAt IS NULL;
  IF @@ROWCOUNT>0 SET @changed=1;
 END
 ELSE IF @op IN ('reserve','image','removeImage')
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM dbo.Volunteers WITH(UPDLOCK,HOLDLOCK) WHERE VolunteerId=@id AND DeletedAt IS NULL)
   BEGIN COMMIT;SELECT 'missing' S;RETURN;END;
  IF @op='reserve'
  BEGIN
   SET @n=NEXT VALUE FOR dbo.EventImageSequence;
   COMMIT;SELECT 'ok' S,CONVERT(varchar(20),@n) A;RETURN;
  END;
  IF @op='image' AND @imageId BETWEEN 1 AND 999999999999
  BEGIN
   SET @path='/uploads/volunteers/'+RIGHT('000000'+CONVERT(varchar(20),(@imageId-1)/1000),6)+'/'+RIGHT('000000000000'+CONVERT(varchar(20),@imageId),12)+'.jpg';
   UPDATE dbo.Volunteers SET ImagePath=@path WHERE VolunteerId=@id;SET @changed=1;
  END
  ELSE IF @op='removeImage'
  BEGIN
   UPDATE dbo.Volunteers SET ImagePath=NULL WHERE VolunteerId=@id AND ImagePath IS NOT NULL;
   IF @@ROWCOUNT>0 SET @changed=1;
  END
  ELSE BEGIN COMMIT;SELECT 'invalid' S;RETURN;END;
 END
 ELSE BEGIN COMMIT;SELECT 'invalid' S;RETURN;END;
 IF @changed=0 BEGIN COMMIT;SELECT 'missing' S;RETURN;END;
 INSERT dbo.AdminLog(ActorId,LoginName,Operation,Target,Outcome)
 VALUES(@uid,@who,'volunteer'+@op,CONCAT('#',@id),'ok');
 COMMIT;SELECT 'ok' S,ISNULL(@path,'') A,CONVERT(varchar,@id) B;
END;
GO
