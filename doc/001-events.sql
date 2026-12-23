SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() <> 'RUFI' THROW 50000, 'Expected RUFI', 1;
BEGIN TRANSACTION;
IF OBJECT_ID(N'dbo.Events', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Events (
        EventId int IDENTITY(1,1) PRIMARY KEY,
        Title nvarchar(200) NOT NULL,
        StartsAt datetime2(0) NOT NULL,
        EndsAt datetime2(0) NULL,
        Location nvarchar(300) NOT NULL,
        Description nvarchar(max) NOT NULL,
        IsSample bit NOT NULL DEFAULT (0),
        IsPublished bit NOT NULL DEFAULT (0),
        CHECK (EndsAt IS NULL OR EndsAt >= StartsAt)
    );
    CREATE INDEX IX_Events_Published_Start ON dbo.Events(IsPublished, StartsAt);
    INSERT dbo.Events (Title,StartsAt,Location,Description,IsSample,IsPublished) VALUES
    (N'International dinner',N'2026-12-23T18:00:00',N'Downtown State College',N'Share dinner around a table with other international students and local hosts. Come on your own or bring a friend.',1,1),
    (N'Winter walk',N'2026-12-26T10:00:00',N'The Arboretum at Penn State',N'Meet outside the visitor center for a relaxed walk and conversation. Wear warm layers and comfortable shoes.',1,1),
    (N'Coffee & conversation',N'2026-12-31T16:00:00',N'HUB-Robeson Center',N'Bring a question about life or faith, or just listen over a cup of coffee. No previous Bible study experience is needed.',1,1),
    (N'Welcome picnic',N'2026-08-28T17:00:00',N'Campus lawn',N'Students and volunteers shared a picnic and exchanged tips for getting settled in State College.',1,1),
    (N'Autumn hike',N'2026-10-10T09:00:00',N'Mount Nittany',N'Students explored local trails together as the leaves changed color.',1,1),
    (N'Thanksgiving meal',N'2026-11-26T15:00:00',N'State College',N'Local families welcomed international students to share Thanksgiving dinner.',1,1);
END;
COMMIT;
SELECT EventId,Title,StartsAt FROM dbo.Events WHERE IsSample=1 ORDER BY StartsAt;
