USE RUFI;
GO
IF OBJECT_ID('dbo.EventRegistrations','U') IS NULL
BEGIN
 CREATE TABLE dbo.EventRegistrations(
  RegistrationId bigint IDENTITY PRIMARY KEY,
  EventId int NOT NULL REFERENCES dbo.Events(EventId),
  FullName nvarchar(120) NOT NULL,
  Email nvarchar(254) NOT NULL,
  Phone nvarchar(40) NULL,
  GuestCount smallint NOT NULL CHECK (GuestCount BETWEEN 1 AND 20),
  NeedsRide bit NOT NULL,
  CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME()
 );
 CREATE INDEX IX_EventRegistrations_Event ON dbo.EventRegistrations(EventId,CreatedAt);
END;
IF OBJECT_ID('dbo.EventPosts','U') IS NULL
BEGIN
 CREATE TABLE dbo.EventPosts(
  PostId bigint IDENTITY PRIMARY KEY,
  EventId int NOT NULL REFERENCES dbo.Events(EventId),
  DisplayName nvarchar(80) NOT NULL,
  Body nvarchar(1000) NOT NULL,
  CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME(),
  HiddenAt datetime2 NULL,
  HiddenBy int NULL REFERENCES dbo.Administrators(AdminId)
 );
 CREATE INDEX IX_EventPosts_Event ON dbo.EventPosts(EventId,PostId);
END;
IF OBJECT_ID('dbo.Volunteers','U') IS NULL
BEGIN
 CREATE TABLE dbo.Volunteers(
  VolunteerId int IDENTITY PRIMARY KEY,
  DisplayName nvarchar(120) NOT NULL,
  Biography nvarchar(2000) NOT NULL,
  PublicContact nvarchar(254) NULL,
  ImagePath varchar(100) NULL,
  DisplayOrder int NOT NULL DEFAULT 0,
  IsPublished bit NOT NULL DEFAULT 0,
  DeletedAt datetime2 NULL,
  DeletedBy int NULL REFERENCES dbo.Administrators(AdminId)
 );
END;
GO
IF OBJECT_ID('dbo.CommunityAttempts','U') IS NULL
BEGIN
 CREATE TABLE dbo.CommunityAttempts(AddressHash binary(32) NOT NULL, CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME());
 CREATE INDEX IX_CommunityAttempts_Address ON dbo.CommunityAttempts(AddressHash,CreatedAt);
END;
GO
IF OBJECT_ID('dbo.CommunityRequest','P') IS NULL EXEC('CREATE PROCEDURE dbo.CommunityRequest AS RETURN 0');
GO
ALTER PROCEDURE dbo.CommunityRequest
 @op varchar(24), @eventId int=0, @name nvarchar(120)='', @email nvarchar(254)='',
 @phone nvarchar(40)='', @count int=0, @ride bit=0, @body nvarchar(2000)='',
 @remote varchar(128)='', @token varchar(64)='', @id int=0,
 @contact nvarchar(254)='', @published bit=0, @displayOrder int=0
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @now datetime2=SYSDATETIME(),@uid int,@who nvarchar(48),@target nvarchar(240),@status varchar(24)='ok',@changed bit=0;
 BEGIN TRAN;
 IF @op IN ('register','post')
 BEGIN
  IF @remote='' OR (SELECT COUNT(*) FROM dbo.CommunityAttempts WITH(UPDLOCK,HOLDLOCK)
     WHERE AddressHash=HASHBYTES('SHA2_256',@remote) AND CreatedAt>DATEADD(minute,-10,@now))>=10 SET @status='limited';
  ELSE
  BEGIN
   INSERT dbo.CommunityAttempts(AddressHash) VALUES(HASHBYTES('SHA2_256',@remote));
   IF NOT EXISTS(SELECT 1 FROM dbo.Events WHERE EventId=@eventId AND IsPublished=1
      AND StartsAt>=DATEFROMPARTS(YEAR(@now),1,1) AND StartsAt<DATEFROMPARTS(YEAR(@now)+1,1,1)) SET @status='missing';
   ELSE IF LEN(LTRIM(RTRIM(@name)))=0 SET @status='invalid';
   ELSE IF @op='register'
   BEGIN
    IF @email NOT LIKE '%_@_%._%' OR @email LIKE '%[;, ]%' OR @count NOT BETWEEN 1 AND 20
      OR NOT EXISTS(SELECT 1 FROM dbo.Events WHERE EventId=@eventId AND COALESCE(EndsAt,StartsAt)>=@now) SET @status='invalid';
    ELSE INSERT dbo.EventRegistrations(EventId,FullName,Email,Phone,GuestCount,NeedsRide)
     VALUES(@eventId,@name,@email,NULLIF(@phone,''),@count,@ride);
   END
   ELSE IF LEN(@name)>80 OR LEN(LTRIM(RTRIM(@body)))=0 OR LEN(@body)>1000 SET @status='invalid';
   ELSE INSERT dbo.EventPosts(EventId,DisplayName,Body) VALUES(@eventId,@name,@body);
  END;
 END
 ELSE IF @op NOT IN ('posts','volunteers')
 BEGIN
  SELECT @uid=a.AdminId,@who=a.LoginName FROM dbo.Administrators a WITH(UPDLOCK,HOLDLOCK)
   JOIN dbo.AdminSessions s ON s.AdminId=a.AdminId
   WHERE s.TokenHash=HASHBYTES('SHA2_256',@token) AND s.ExpiresAt>@now AND a.DeletedAt IS NULL;
  IF @uid IS NULL SET @status='expired';
  ELSE IF @op='hidePost'
  BEGIN
   UPDATE dbo.EventPosts SET HiddenAt=@now,HiddenBy=@uid WHERE PostId=@id AND HiddenAt IS NULL;
   IF @@ROWCOUNT>0 BEGIN SET @changed=1;SET @target=CONCAT('#',@id); END ELSE SET @status='missing';
  END
  ELSE IF @op='saveVolunteer'
  BEGIN
   IF LEN(LTRIM(RTRIM(@name)))=0 OR LEN(LTRIM(RTRIM(@body)))=0 SET @status='invalid';
   ELSE IF @id=0
   BEGIN
    INSERT dbo.Volunteers(DisplayName,Biography,PublicContact,DisplayOrder,IsPublished)
      VALUES(@name,@body,NULLIF(@contact,''),@displayOrder,@published);
    SET @id=SCOPE_IDENTITY();SET @changed=1;
   END
   ELSE
   BEGIN
    UPDATE dbo.Volunteers SET DisplayName=@name,Biography=@body,PublicContact=NULLIF(@contact,''),
      DisplayOrder=@displayOrder,IsPublished=@published WHERE VolunteerId=@id AND DeletedAt IS NULL;
    IF @@ROWCOUNT>0 SET @changed=1 ELSE SET @status='missing';
   END;
   SET @target=CONCAT('#',@id,' ',@name);
  END
  ELSE IF @op='deleteVolunteer'
  BEGIN
   UPDATE dbo.Volunteers SET DeletedAt=@now,DeletedBy=@uid,IsPublished=0 WHERE VolunteerId=@id AND DeletedAt IS NULL;
   IF @@ROWCOUNT>0 BEGIN SET @changed=1;SET @target=CONCAT('#',@id); END ELSE SET @status='missing';
  END
  ELSE IF @op NOT IN ('registrations','managePosts','manageVolunteers') SET @status='invalid';
 END;
 IF @changed=1 INSERT dbo.AdminLog(ActorId,LoginName,Operation,Target,Outcome) VALUES(@uid,@who,@op,@target,'ok');
 COMMIT;
 IF @status<>'ok' BEGIN SELECT @status S;RETURN;END;
 IF @op='posts'
  SELECT TOP 200 'post' S,CONVERT(varchar,PostId) A,DisplayName B,Body C,CONVERT(varchar,CreatedAt,120) D
  FROM dbo.EventPosts WHERE EventId=@eventId AND HiddenAt IS NULL
   AND EXISTS(SELECT 1 FROM dbo.Events WHERE EventId=@eventId AND IsPublished=1) ORDER BY PostId DESC;
 ELSE IF @op='registrations'
  SELECT TOP 1000 'registration' S,CONVERT(varchar,RegistrationId) A,FullName B,Email C,ISNULL(Phone,'') D,
   CONVERT(varchar,GuestCount) E,CONVERT(char(1),NeedsRide) F,CONVERT(varchar,CreatedAt,120) G
  FROM dbo.EventRegistrations WHERE EventId=@eventId ORDER BY RegistrationId DESC;
 ELSE IF @op='managePosts'
  SELECT TOP 200 'post' S,CONVERT(varchar,PostId) A,DisplayName B,Body C,CONVERT(varchar,CreatedAt,120) D
  FROM dbo.EventPosts WHERE EventId=@eventId AND HiddenAt IS NULL ORDER BY PostId DESC;
 ELSE IF @op IN ('volunteers','manageVolunteers')
  SELECT 'volunteer' S,CONVERT(varchar,VolunteerId) A,DisplayName B,Biography C,ISNULL(PublicContact,'') D,
   ISNULL(ImagePath,'') E,CONVERT(varchar,DisplayOrder) F,CONVERT(char(1),IsPublished) G
  FROM dbo.Volunteers WHERE DeletedAt IS NULL AND (@op='manageVolunteers' OR IsPublished=1)
  ORDER BY DisplayOrder,VolunteerId;
 ELSE SELECT 'ok' S;
END;
GO
