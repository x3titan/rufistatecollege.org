USE RUFI;
GO
IF OBJECT_ID('dbo.EventRegistrations','U') IS NULL
BEGIN
 CREATE TABLE dbo.EventRegistrations(
  RegistrationId bigint IDENTITY PRIMARY KEY, EventId int NOT NULL REFERENCES dbo.Events(EventId),
  FullName nvarchar(120) NOT NULL, Email nvarchar(254) NOT NULL, Phone nvarchar(40) NULL,
  GuestCount smallint NOT NULL CHECK(GuestCount BETWEEN 1 AND 20),
  NeedsRide bit NOT NULL, CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME()
 );
 CREATE INDEX IX_EventRegistrations_Event ON dbo.EventRegistrations(EventId,CreatedAt);
END;
IF OBJECT_ID('dbo.RegistrationAttempts','U') IS NULL
BEGIN
 CREATE TABLE dbo.RegistrationAttempts(AddressHash binary(32) NOT NULL,CreatedAt datetime2 NOT NULL DEFAULT SYSDATETIME());
 CREATE INDEX IX_RegistrationAttempts_Address ON dbo.RegistrationAttempts(AddressHash,CreatedAt);
END;
GO
IF OBJECT_ID('dbo.EventRegistrationRequest','P') IS NULL EXEC('CREATE PROCEDURE dbo.EventRegistrationRequest AS RETURN 0');
GO
ALTER PROCEDURE dbo.EventRegistrationRequest
 @op varchar(12),@eventId int,@name nvarchar(120)='',@email nvarchar(254)='',
 @phone nvarchar(40)='',@count int=0,@ride bit=0,@remote varchar(128)='',@token varchar(64)=''
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @now datetime2=SYSDATETIME(),@key binary(32)=HASHBYTES('SHA2_256',@remote);
 IF @op='list'
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM dbo.AdminSessions s JOIN dbo.Administrators a ON a.AdminId=s.AdminId
    WHERE s.TokenHash=HASHBYTES('SHA2_256',@token) AND s.ExpiresAt>@now AND a.DeletedAt IS NULL)
   BEGIN SELECT 'expired' S; RETURN; END;
  SELECT 'row' S,FullName A,Email B,ISNULL(Phone,'') C,CONVERT(varchar,GuestCount) D,
   CONVERT(varchar,NeedsRide) E,CONVERT(varchar,CreatedAt,120) F
   FROM dbo.EventRegistrations WHERE EventId=@eventId ORDER BY RegistrationId DESC;
  RETURN;
 END;
 IF @op<>'register' OR @remote='' BEGIN SELECT 'invalid' S; RETURN; END;
 BEGIN TRAN;
 IF (SELECT COUNT(*) FROM dbo.RegistrationAttempts WITH(UPDLOCK,HOLDLOCK)
      WHERE AddressHash=@key AND CreatedAt>DATEADD(minute,-10,@now))>=10
  BEGIN COMMIT; SELECT 'limited' S; RETURN; END;
 INSERT dbo.RegistrationAttempts(AddressHash) VALUES(@key);
 IF NOT EXISTS(SELECT 1 FROM dbo.Events WITH(UPDLOCK,HOLDLOCK) WHERE EventId=@eventId AND IsPublished=1
      AND COALESCE(EndsAt,StartsAt)>=@now)
  BEGIN COMMIT; SELECT 'unavailable' S; RETURN; END;
 IF LEN(LTRIM(RTRIM(@name)))=0 OR @email NOT LIKE '%_@_%._%' OR @email LIKE '%[;, ]%' OR @count NOT BETWEEN 1 AND 20
  BEGIN COMMIT; SELECT 'invalid' S; RETURN; END;
 INSERT dbo.EventRegistrations(EventId,FullName,Email,Phone,GuestCount,NeedsRide)
  VALUES(@eventId,@name,@email,NULLIF(@phone,''),@count,@ride);
 COMMIT;
 SELECT 'ok' S;
END;
GO
