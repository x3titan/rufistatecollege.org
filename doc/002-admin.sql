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
IF COL_LENGTH('dbo.Administrators','Email') IS NULL
 ALTER TABLE dbo.Administrators ADD Email nvarchar(254) NULL, Nickname nvarchar(80) NULL, InviteMailId int NULL;
IF OBJECT_ID('dbo.AdminAuthFailures') IS NULL
BEGIN
 CREATE TABLE dbo.AdminAuthFailures(LoginName nvarchar(48) NOT NULL, AtTime datetime2 NOT NULL);
 CREATE INDEX IX_AdminAuthFailures_Name ON dbo.AdminAuthFailures(LoginName,AtTime);
 CREATE INDEX IX_AdminAuthFailures_Time ON dbo.AdminAuthFailures(AtTime);
 INSERT dbo.AdminAuthFailures(LoginName,AtTime)
 SELECT LoginName,AtTime FROM dbo.AdminLog WHERE Operation IN ('login','activate','password')
  AND Outcome='denied' AND LoginName IS NOT NULL AND AtTime>DATEADD(minute,-10,SYSDATETIME());
END;
COMMIT;
GO
IF OBJECT_ID('dbo.AdminRequest') IS NULL EXEC('CREATE PROCEDURE dbo.AdminRequest AS RETURN 0');
GO
ALTER PROCEDURE dbo.AdminRequest
 @op varchar(32), @session varchar(64)='', @name nvarchar(48)='', @code varchar(64)='',
 @phase int=0, @rev varchar(16)='', @hash varchar(60)='', @id int=0, @cursor bigint=0,
 @title nvarchar(200)='', @loc nvarchar(300)='', @body nvarchar(max)='',
 @start varchar(19)='', @finish varchar(19)='', @published bit=0, @sample bit=0,
 @email nvarchar(254)='', @nickname nvarchar(80)=''
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @now datetime2=SYSDATETIME(), @uid int, @who nvarchar(48), @target nvarchar(240)='',
  @status varchar(32)='ok', @secret varchar(64)='', @pwd varchar(60), @version varchar(16),
  @pending binary(32), @until datetime2, @key binary(32)=HASHBYTES('SHA2_256',@session),
  @changed bit=0, @startTime datetime2(0), @endTime datetime2(0);
 DECLARE @byEmail bit=0, @invite binary(32)=HASHBYTES('SHA2_256',@code);
 IF @op='inviteInfo'
 BEGIN
  DECLARE @address nvarchar(254);
  SELECT @address=Email FROM dbo.Administrators WHERE InviteHash=@invite AND PasswordHash IS NULL
    AND DeletedAt IS NULL AND InviteUntil>@now AND Email IS NOT NULL;
  SELECT CASE WHEN @address IS NULL THEN 'badLink' ELSE 'invite' END S,ISNULL(@address,'') A,'' B,'' C;
  RETURN;
 END;
 BEGIN TRAN;
 IF @op='acceptInvite'
 BEGIN
  SET @byEmail=1;
  SET @op='activate';
  SET @who=@name;
  SELECT @uid=AdminId,@target=LEFT(Email,240) FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK)
   WHERE InviteHash=@invite AND Email IS NOT NULL AND PasswordHash IS NULL AND DeletedAt IS NULL AND InviteUntil>@now;
  IF @uid IS NULL SET @status='badLink';
  ELSE IF LEN(@nickname)=0 OR LEN(@name)<3 SET @status='invalid';
  ELSE IF EXISTS(SELECT 1 FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK) WHERE LoginName=@name) SET @status='taken';
 END
 ELSE IF @op IN ('login','activate')
 BEGIN
  SET @who=@name;
  SELECT @uid=AdminId FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK)
   WHERE LoginName=@name AND DeletedAt IS NULL AND (@op='login' OR Email IS NULL);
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
  IF @byEmail=0 AND @phase=0 AND (SELECT COUNT(*) FROM dbo.AdminAuthFailures WHERE LoginName=@who AND AtTime>DATEADD(minute,-10,@now))>=8 SET @status='limited';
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
    UPDATE dbo.Administrators SET PasswordHash=@hash, InviteHash=NULL,InviteUntil=NULL,
     LoginName=CASE WHEN @byEmail=1 THEN @name ELSE LoginName END,
     Nickname=CASE WHEN @byEmail=1 THEN @nickname ELSE Nickname END WHERE AdminId=@uid;
    SET @changed=1;
    DELETE dbo.AdminSessions WHERE AdminId=@uid;
   END;
  END;
  IF @status='ok' AND @op IN ('login','activate')
  BEGIN
   SET @secret=CONVERT(varchar(64),CRYPT_GEN_RANDOM(32),2);
   DELETE dbo.AdminSessions WHERE ExpiresAt<=@now;
   INSERT dbo.AdminSessions(TokenHash,AdminId,ExpiresAt) VALUES(HASHBYTES('SHA2_256',@secret),@uid,DATEADD(hour,8,@now));
   SET @changed=1;
  END;
 END
 ELSE IF @status='ok'
 BEGIN
  IF @op='logout'
  BEGIN
   DELETE dbo.AdminSessions WHERE TokenHash=@key;
   IF @@ROWCOUNT>0 SET @changed=1;
  END
  ELSE IF @op IN ('createAdmin','resendInvite')
  BEGIN
   DECLARE @inviteId int, @mailId int, @linkCode varchar(48), @message nvarchar(max);
   IF @op='resendInvite'
   BEGIN
    SELECT @inviteId=AdminId,@email=Email FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK)
     WHERE AdminId=@id AND Email IS NOT NULL AND PasswordHash IS NULL AND DeletedAt IS NULL;
    IF @inviteId IS NULL SET @status='missing';
   END
   ELSE IF EXISTS(SELECT 1 FROM dbo.Administrators WITH(UPDLOCK,HOLDLOCK)
     WHERE LOWER(Email)=LOWER(@email) AND DeletedAt IS NULL) SET @status='emailTaken';
   IF @status='ok' AND (@email NOT LIKE '%_@_%._%' OR @email LIKE '%[;, ]%') SET @status='badEmail';
   IF @status='ok'
   BEGIN
    SET @linkCode=CONVERT(varchar(48),CRYPT_GEN_RANDOM(24),2);
    SET @target=LEFT(@email,240);
    SET @message=N'You have been invited to administer the RUFI State College website.'
      +CHAR(13)+CHAR(10)+CHAR(13)+CHAR(10)
      +N'Open this link to choose your username, nickname and password:'
      +CHAR(13)+CHAR(10)+N'https://rufistatecollege.org/admin#invite='+@linkCode
      +CHAR(13)+CHAR(10)+CHAR(13)+CHAR(10)
      +N'This single-use link expires in 24 hours. Do not forward it. If you did not expect this invitation, ignore this email.';
    BEGIN TRY
     EXEC dbo.SendRufiMail @Recipient=@email,@Subject=N'Activate your RUFI State College administrator account',
       @Body=@message,@MailItemId=@mailId OUTPUT;
     IF @mailId IS NULL THROW 50206,'No mail item',1;
    END TRY
    BEGIN CATCH
     IF @@TRANCOUNT>0 ROLLBACK;
     SELECT 'mailError' S,'' A,'' B,'' C;
     RETURN;
    END CATCH;
    IF @op='createAdmin'
     INSERT dbo.Administrators(LoginName,Email,InviteHash,InviteUntil,CreatedBy,InviteMailId)
      VALUES(CONCAT('!invite-',NEWID()),@email,HASHBYTES('SHA2_256',@linkCode),DATEADD(hour,24,@now),@uid,@mailId);
    ELSE
     UPDATE dbo.Administrators SET InviteHash=HASHBYTES('SHA2_256',@linkCode),InviteUntil=DATEADD(hour,24,@now),
       InviteMailId=@mailId WHERE AdminId=@inviteId;
    SET @changed=1;
   END;
  END
  ELSE IF @op='deleteAdmin' AND @id=@uid SET @status='selfDelete';
  ELSE IF @op='deleteAdmin' AND EXISTS(SELECT 1 FROM dbo.Administrators WHERE AdminId=@id AND LoginName=N'admin') SET @status='protectedAdmin';
  ELSE IF @op='deleteAdmin'
  BEGIN
   SELECT @target=CONCAT('#',@id,' ',CASE WHEN LoginName LIKE '!invite-%' THEN Email ELSE LoginName END) FROM dbo.Administrators WHERE AdminId=@id;
   UPDATE dbo.Administrators SET DeletedAt=@now,DeletedBy=@uid,InviteHash=NULL,InviteUntil=NULL,PasswordHash=NULL
    WHERE AdminId=@id AND DeletedAt IS NULL;
   IF @@ROWCOUNT=0 SET @status='missing';
   ELSE BEGIN SET @changed=1; DELETE dbo.AdminSessions WHERE AdminId=@id; END;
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
    SET @changed=1;
   END
   ELSE BEGIN
    UPDATE dbo.Events SET Title=@title,Location=@loc,Description=@body,StartsAt=@startTime,EndsAt=@endTime,
     IsPublished=@published,IsSample=@sample WHERE EventId=@id
     AND EXISTS (
       SELECT CONVERT(varbinary(max),Title),CONVERT(varbinary(max),Location),CONVERT(varbinary(max),Description),
              StartsAt,EndsAt,IsPublished,IsSample
       EXCEPT
       SELECT CONVERT(varbinary(max),@title),CONVERT(varbinary(max),@loc),CONVERT(varbinary(max),@body),
              @startTime,@endTime,@published,@sample
     );
    IF @@ROWCOUNT>0 SET @changed=1;
    ELSE IF NOT EXISTS(SELECT 1 FROM dbo.Events WHERE EventId=@id) SET @status='missing';
   END;
   SET @target=CONCAT('#',@id,' ',@title,CASE WHEN @published=1 THEN ' (published)' ELSE ' (draft)' END);
  END
  ELSE IF @op IN ('viewEvent','hideEvent','publishEvent')
  BEGIN
   SELECT @target=CONCAT('#',EventId,' ',Title) FROM dbo.Events WHERE EventId=@id;
   IF @@ROWCOUNT=0 SET @status='missing';
   ELSE IF @op<>'viewEvent'
   BEGIN
    SET @published=CASE WHEN @op='publishEvent' THEN 1 ELSE 0 END;
    UPDATE dbo.Events SET IsPublished=@published WHERE EventId=@id AND IsPublished<>@published;
    IF @@ROWCOUNT>0 SET @changed=1;
   END;
  END
  ELSE IF @op='logs' SET @target=CONCAT('before ',@cursor);
  ELSE IF @op NOT IN ('admins','events','account','cancel','newForm','refresh','invalid') SET @status='invalid';
  ELSE IF @op='invalid' SET @status='invalid';
 END;
 IF @status='denied' AND @op IN ('login','activate','password')
 BEGIN
  DELETE dbo.AdminAuthFailures WHERE AtTime<=DATEADD(minute,-10,@now);
  INSERT dbo.AdminAuthFailures(LoginName,AtTime) VALUES(@who,@now);
 END;
 IF @changed=1 AND @status='ok'
  INSERT dbo.AdminLog(ActorId,LoginName,Operation,Target,Outcome) VALUES(@uid,@who,@op,@target,@status);
 COMMIT;
 IF @status='ok' AND @op='admins'
  SELECT 'admin' S,CONVERT(varchar,AdminId) A,CASE WHEN LoginName LIKE '!invite-%' THEN '' ELSE LoginName END B,
    CASE WHEN DeletedAt IS NOT NULL THEN 'Deleted' WHEN PasswordHash IS NOT NULL THEN 'Active'
         WHEN InviteUntil<@now THEN 'Expired' ELSE 'Pending' END C,CONVERT(varchar,CreatedAt,120) D,
    ISNULL(Email,'') E,ISNULL(Nickname,'') F,ISNULL(CONVERT(varchar,InviteUntil,120),'') G,
    CASE WHEN DeletedAt IS NULL AND PasswordHash IS NULL THEN ISNULL(m.sent_status,'') ELSE '' END H
   FROM dbo.Administrators a LEFT JOIN msdb.dbo.sysmail_allitems m ON m.mailitem_id=a.InviteMailId ORDER BY AdminId DESC;
 ELSE IF @status='ok' AND @op='logs'
  SELECT TOP(50) 'log' S,CONVERT(varchar,LogId) A,CONVERT(varchar,AtTime,120) B,ISNULL(LoginName,'-') C,
   Operation D,ISNULL(Target,'') E,Outcome F FROM dbo.AdminLog
   WHERE (@cursor=0 OR LogId<@cursor) AND Outcome='ok'
    AND Operation IN ('bootstrap','login','logout','activate','password','createAdmin','resendInvite','deleteAdmin',
                      'newEvent','editEvent','hideEvent','publishEvent','eventImage','eventImageRemoved',
                      'volunteersave','volunteerdelete','volunteerimage','volunteerremoveImage')
   ORDER BY LogId DESC;
 ELSE IF @status='ok' AND @op='events' AND EXISTS(SELECT 1 FROM dbo.Events)
  SELECT 'event' S,CONVERT(varchar,EventId) A,Title B,CONVERT(varchar(16),StartsAt,126) C,Location D,
   CONVERT(char(1),IsPublished) E,CONVERT(char(1),IsSample) F FROM dbo.Events ORDER BY StartsAt DESC;
 ELSE IF @status='ok' AND @op='viewEvent'
  SELECT 'detail' S,CONVERT(varchar,EventId) A,Title B,CONVERT(varchar(16),StartsAt,126) C,Location D,
   CONVERT(char(1),IsPublished) E,CONVERT(char(1),IsSample) F,ISNULL(CONVERT(varchar(16),EndsAt,126),'') G,Description H,ISNULL(ImagePath,'') I
   FROM dbo.Events WHERE EventId=@id;
 ELSE SELECT @status S,@secret A,ISNULL(@who,'') B,ISNULL(CONVERT(varchar,@uid),'') C;
END;
GO
