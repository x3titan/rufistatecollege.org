SET XACT_ABORT ON;
IF DB_NAME() <> 'RUFI' THROW 50000,'Expected RUFI',1;
BEGIN TRAN;
IF OBJECT_ID('dbo.Administrators') IS NULL
BEGIN
 CREATE TABLE dbo.Administrators(
  AdminId int IDENTITY PRIMARY KEY, LoginName nvarchar(48) NOT NULL UNIQUE,
  PasswordHash varchar(60), InviteHash binary(32), InviteUntil datetime2,
  CreatedAt datetime2 DEFAULT SYSDATETIME() NOT NULL, CreatedBy int,
  DeletedAt datetime2, DeletedBy int, Revision rowversion
 );
 CREATE TABLE dbo.AdminSessions(
  TokenHash binary(32) PRIMARY KEY, AdminId int NOT NULL REFERENCES dbo.Administrators,
  ExpiresAt datetime2 NOT NULL
 );
 CREATE TABLE dbo.AdminLog(
  LogId bigint IDENTITY PRIMARY KEY, AtTime datetime2 NOT NULL DEFAULT SYSDATETIME(),
  ActorId int, LoginName nvarchar(48), Operation varchar(32) NOT NULL,
  Target nvarchar(240), Outcome varchar(32) NOT NULL
 );
 CREATE INDEX IX_AdminLog_Attempts ON dbo.AdminLog(LoginName,AtTime);
END;
COMMIT;
GO
IF OBJECT_ID('dbo.AdminRequest') IS NULL EXEC('CREATE PROCEDURE dbo.AdminRequest AS RETURN 0');
GO
ALTER PROCEDURE dbo.AdminRequest
 @op varchar(32), @session varchar(64)='', @name nvarchar(48)='', @code varchar(64)='',
 @phase int=0, @rev varchar(16)='', @hash varchar(60)='', @id int=0, @cursor bigint=0,
 @title nvarchar(200)='', @loc nvarchar(300)='', @body nvarchar(max)='',
 @start varchar(19)='', @finish varchar(19)='', @published bit=0, @sample bit=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @now datetime2=SYSDATETIME(), @uid int, @who nvarchar(48), @target nvarchar(240)='',
  @status varchar(32)='ok', @secret varchar(64)='', @pwd varchar(60), @version varchar(16),
  @pending binary(32), @until datetime2, @key binary(32)=HASHBYTES('SHA2_256',@session),
  @startTime datetime2(0), @endTime datetime2(0);
 BEGIN TRAN;
 IF @op IN ('login','activate')
 BEGIN
  SET @who=@name;
  SELECT @uid=AdminId FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK)
   WHERE LoginName=@name AND DeletedAt IS NULL;
 END
 ELSE
 BEGIN
  SELECT @uid=a.AdminId,@who=a.LoginName FROM dbo.Administrators a WITH(UPDLOCK,HOLDLOCK)
    JOIN dbo.AdminSessions s ON s.AdminId=a.AdminId
    WHERE s.TokenHash=@key AND s.ExpiresAt>@now AND a.DeletedAt IS NULL;
  IF @uid IS NULL SET @status='expired';
 END;
 IF @status='ok' AND @op IN ('login','activate','password')
 BEGIN
  SELECT @pwd=PasswordHash,@pending=InviteHash,@until=InviteUntil,@version=CONVERT(varchar(16),Revision,2)
   FROM dbo.Administrators WHERE AdminId=@uid;
  IF @phase=0 AND (SELECT COUNT(*) FROM dbo.AdminLog WHERE LoginName=@who AND AtTime>DATEADD(minute,-10,@now)
      AND Operation IN ('login','activate','password') AND Outcome='denied')>=8 SET @status='limited';
  ELSE IF @uid IS NULL OR (@op='activate' AND (@pending IS NULL OR @until<=@now OR @pending<>HASHBYTES('SHA2_256',@code)))
    OR (@op<>'activate' AND @pwd IS NULL) SET @status='denied';
  ELSE IF @phase=0
  BEGIN
   COMMIT;
   SELECT 'verify' S,ISNULL(@pwd,'') A,@version B,CONVERT(varchar(32),CRYPT_GEN_RANDOM(16),2) C;
   RETURN;
  END
  ELSE IF @version<>@rev OR @phase<>1 SET @status='denied';
  ELSE IF @op IN ('password','activate')
  BEGIN
   IF LEN(@hash)<>60 SET @status='invalid';
   ELSE BEGIN
    UPDATE dbo.Administrators SET PasswordHash=@hash, InviteHash=NULL,InviteUntil=NULL WHERE AdminId=@uid;
    DELETE dbo.AdminSessions WHERE AdminId=@uid;
   END;
  END;
  IF @status='ok' AND @op IN ('login','activate')
  BEGIN
   SET @secret=CONVERT(varchar(64),CRYPT_GEN_RANDOM(32),2);
   DELETE dbo.AdminSessions WHERE ExpiresAt<=@now;
   INSERT dbo.AdminSessions(TokenHash,AdminId,ExpiresAt) VALUES(HASHBYTES('SHA2_256',@secret),@uid,DATEADD(hour,8,@now));
  END;
 END
 ELSE IF @status='ok'
 BEGIN
  IF @op='logout' DELETE dbo.AdminSessions WHERE TokenHash=@key;
  ELSE IF @op='createAdmin'
  BEGIN
   SET @target=@name;
   IF EXISTS(SELECT 1 FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK) WHERE LoginName=@name) SET @status='taken';
   ELSE BEGIN
    SET @secret=CONVERT(varchar(48),CRYPT_GEN_RANDOM(24),2);
    INSERT dbo.Administrators(LoginName,InviteHash,InviteUntil,CreatedBy)
     VALUES(@name,HASHBYTES('SHA2_256',@secret),DATEADD(hour,24,@now),@uid);
   END;
  END
  ELSE IF @op='deleteAdmin'
  BEGIN
   SET @target=CONCAT('#',@id);
   UPDATE dbo.Administrators SET DeletedAt=@now,DeletedBy=@uid,InviteHash=NULL,InviteUntil=NULL,PasswordHash=NULL
    WHERE AdminId=@id AND DeletedAt IS NULL;
   IF @@ROWCOUNT=0 SET @status='missing';
   ELSE DELETE dbo.AdminSessions WHERE AdminId=@id;
  END
  ELSE IF @op IN ('newEvent','editEvent')
  BEGIN
   SET @startTime=TRY_CONVERT(datetime2(0),NULLIF(@start,''),126);
   SET @endTime=TRY_CONVERT(datetime2(0),NULLIF(@finish,''),126);
   IF @startTime IS NULL OR (@finish<>'' AND @endTime IS NULL) OR @endTime<@startTime OR @loc='' OR @title='' SET @status='invalid';
   ELSE IF @op='newEvent'
   BEGIN
    INSERT dbo.Events(Title,Location,Description,StartsAt,EndsAt,IsPublished,IsSample)
     VALUES(@title,@loc,@body,@startTime,@endTime,@published,@sample);
    SET @id=SCOPE_IDENTITY();
   END
   ELSE BEGIN
    UPDATE dbo.Events SET Title=@title,Location=@loc,Description=@body,StartsAt=@startTime,EndsAt=@endTime,
     IsPublished=@published,IsSample=@sample WHERE EventId=@id;
    IF @@ROWCOUNT=0 SET @status='missing';
   END;
   SET @target=CONCAT('#',@id,' ',@title,CASE WHEN @published=1 THEN ' (published)' ELSE ' (draft)' END);
  END
  ELSE IF @op IN ('viewEvent','hideEvent','publishEvent')
  BEGIN
   SELECT @target=CONCAT('#',EventId,' ',Title) FROM dbo.Events WHERE EventId=@id;
   IF @@ROWCOUNT=0 SET @status='missing';
   ELSE IF @op<>'viewEvent' UPDATE dbo.Events SET IsPublished=CASE WHEN @op='publishEvent' THEN 1 ELSE 0 END WHERE EventId=@id;
  END
  ELSE IF @op='logs' SET @target=CONCAT('before ',@cursor);
  ELSE IF @op NOT IN ('admins','events','account','cancel','newForm','refresh','invalid') SET @status='invalid';
  ELSE IF @op='invalid' SET @status='invalid';
 END;
 INSERT dbo.AdminLog(ActorId,LoginName,Operation,Target,Outcome) VALUES(@uid,@who,@op,@target,@status);
 COMMIT;
 IF @status='ok' AND @op='admins'
  SELECT 'admin' S,CONVERT(varchar,AdminId) A,LoginName B,
    CASE WHEN DeletedAt IS NOT NULL THEN 'Deleted' WHEN PasswordHash IS NOT NULL THEN 'Active'
         WHEN InviteUntil<@now THEN 'Expired' ELSE 'Pending' END C,CONVERT(varchar,CreatedAt,120) D
   FROM dbo.Administrators ORDER BY AdminId DESC;
 ELSE IF @status='ok' AND @op='logs'
  SELECT TOP(50) 'log' S,CONVERT(varchar,LogId) A,CONVERT(varchar,AtTime,120) B,ISNULL(LoginName,'-') C,
   Operation D,ISNULL(Target,'') E,Outcome F FROM dbo.AdminLog WHERE @cursor=0 OR LogId<@cursor ORDER BY LogId DESC;
 ELSE IF @status='ok' AND @op='events' AND EXISTS(SELECT 1 FROM dbo.Events)
  SELECT 'event' S,CONVERT(varchar,EventId) A,Title B,CONVERT(varchar(16),StartsAt,126) C,Location D,
   CONVERT(char(1),IsPublished) E,CONVERT(char(1),IsSample) F FROM dbo.Events ORDER BY StartsAt DESC;
 ELSE IF @status='ok' AND @op='viewEvent'
  SELECT 'detail' S,CONVERT(varchar,EventId) A,Title B,CONVERT(varchar(16),StartsAt,126) C,Location D,
   CONVERT(char(1),IsPublished) E,CONVERT(char(1),IsSample) F,ISNULL(CONVERT(varchar(16),EndsAt,126),'') G,Description H
   FROM dbo.Events WHERE EventId=@id;
 ELSE SELECT @status S,@secret A,ISNULL(@who,'') B,ISNULL(CONVERT(varchar,@uid),'') C;
END;
GO
