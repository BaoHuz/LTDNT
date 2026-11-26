IF DB_ID(N'PersonalFinance') IS NULL
BEGIN
    CREATE DATABASE PersonalFinance;
END;
GO

USE PersonalFinance;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF OBJECT_ID(N'dbo.Role', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Role(
        RoleId TINYINT NOT NULL CONSTRAINT PK_Role PRIMARY KEY,
        RoleName VARCHAR(16) NOT NULL CONSTRAINT UQ_Role_Name UNIQUE
    );

    INSERT INTO dbo.Role(RoleId, RoleName) 
    VALUES (1, 'Member'), (2, 'Admin');
END;
GO

IF OBJECT_ID(N'dbo.Member', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Member(
        MemberId CHAR(32) NOT NULL CONSTRAINT PK_Member PRIMARY KEY,
        Email VARCHAR(254) NOT NULL,
        PasswordHash VARCHAR(128) NOT NULL,
        DisplayName NVARCHAR(80) NOT NULL,
        RoleId TINYINT NOT NULL CONSTRAINT DF_Member_Role DEFAULT 1,
        IsActive BIT NOT NULL CONSTRAINT DF_Member_Active DEFAULT 1,
        ResetOtp VARCHAR(10) NULL,
        ResetOtpExpiry DATETIME2(0) NULL,
        CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Member_Created DEFAULT SYSUTCDATETIME(),
        CONSTRAINT UQ_Member_Email UNIQUE(Email),
        CONSTRAINT FK_Member_Role FOREIGN KEY(RoleId) REFERENCES dbo.Role(RoleId)
    );
END;
GO

IF COL_LENGTH(N'dbo.Member', N'ResetOtp') IS NULL
BEGIN
    ALTER TABLE dbo.Member ADD ResetOtp VARCHAR(10) NULL, ResetOtpExpiry DATETIME2(0) NULL;
END;
GO

IF COL_LENGTH(N'dbo.Member', N'Email') < 254
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        ALTER TABLE dbo.Member DROP CONSTRAINT UQ_Member_Email;
        ALTER TABLE dbo.Member ALTER COLUMN Email VARCHAR(254) NOT NULL;
        ALTER TABLE dbo.Member ADD CONSTRAINT UQ_Member_Email UNIQUE(Email);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

IF OBJECT_ID(N'dbo.ExternalLogin', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ExternalLogin(
        ExternalLoginId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ExternalLogin PRIMARY KEY,
        MemberId CHAR(32) NOT NULL,
        Provider VARCHAR(20) NOT NULL,
        ProviderUserId NVARCHAR(128) NOT NULL,
        CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_ExternalLogin_Created DEFAULT SYSUTCDATETIME(),
        CONSTRAINT FK_ExternalLogin_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId),
        CONSTRAINT UQ_ExternalLogin_Provider_User UNIQUE(Provider, ProviderUserId)
    );
    CREATE INDEX IX_ExternalLogin_Member ON dbo.ExternalLogin(MemberId);
END;
GO

IF OBJECT_ID(N'dbo.TransactionCategory', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.TransactionCategory(
        CategoryId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_TransactionCategory PRIMARY KEY,
        MemberId CHAR(32) NULL,
        CategoryName NVARCHAR(80) NOT NULL,
        Type TINYINT NOT NULL,
        Icon VARCHAR(48) NOT NULL CONSTRAINT DF_Category_Icon DEFAULT 'category',
        ColorHex CHAR(7) NOT NULL CONSTRAINT DF_Category_Color DEFAULT '#607D8B',
        IsSystem BIT NOT NULL CONSTRAINT DF_Category_System DEFAULT 0,
        ImageUrl VARCHAR(260) NULL,
        CONSTRAINT FK_Category_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId),
        CONSTRAINT CK_Category_Type CHECK(Type IN (1,2)),
        CONSTRAINT CK_Category_Owner CHECK((IsSystem=1 AND MemberId IS NULL) OR (IsSystem=0 AND MemberId IS NOT NULL))
    );
    CREATE UNIQUE INDEX UX_Category_System ON dbo.TransactionCategory(CategoryName, Type) WHERE MemberId IS NULL;
    CREATE UNIQUE INDEX UX_Category_Member ON dbo.TransactionCategory(MemberId, CategoryName, Type) WHERE MemberId IS NOT NULL;
END;
GO

IF COL_LENGTH(N'dbo.TransactionCategory', N'ImageUrl') IS NULL
BEGIN
    ALTER TABLE dbo.TransactionCategory ADD ImageUrl VARCHAR(260) NULL;
END;
GO

MERGE dbo.TransactionCategory AS target
USING (VALUES
    (N'Lương', 1, 'payments', '#2E7D32'),
    (N'Thưởng', 1, 'card_giftcard', '#00897B'),
    (N'Đầu tư', 1, 'trending_up', '#1565C0'),
    (N'Ăn uống', 2, 'restaurant', '#E53935'),
    (N'Di chuyển', 2, 'directions_bus', '#FB8C00'),
    (N'Mua sắm', 2, 'shopping_bag', '#8E24AA'),
    (N'Hóa đơn', 2, 'receipt_long', '#3949AB'),
    (N'Giáo dục', 2, 'school', '#00897B'),
    (N'Y tế', 2, 'medical_services', '#D81B60'),
    (N'Giải trí', 2, 'sports_esports', '#6D4C41')
) AS seed(CategoryName, Type, Icon, ColorHex)
ON target.MemberId IS NULL AND target.IsSystem = 1 AND target.Icon = seed.Icon AND target.Type = seed.Type
WHEN MATCHED AND target.CategoryName <> seed.CategoryName THEN
    UPDATE SET target.CategoryName = seed.CategoryName
WHEN NOT MATCHED THEN
    INSERT (MemberId, CategoryName, Type, Icon, ColorHex, IsSystem)
    VALUES (NULL, seed.CategoryName, seed.Type, seed.Icon, seed.ColorHex, 1);
GO

IF OBJECT_ID(N'dbo.FK_Transaction_Wallet', N'F') IS NOT NULL
BEGIN
    ALTER TABLE dbo.FinanceTransaction DROP CONSTRAINT FK_Transaction_Wallet;
END;
GO

IF COL_LENGTH(N'dbo.FinanceTransaction', N'WalletId') IS NOT NULL
BEGIN
    ALTER TABLE dbo.FinanceTransaction DROP COLUMN WalletId;
END;
GO

IF OBJECT_ID(N'dbo.Wallet', N'U') IS NOT NULL
BEGIN
    IF OBJECT_ID(N'dbo.Wallet_Backup_Legacy', N'U') IS NULL
    BEGIN
        SELECT * INTO dbo.Wallet_Backup_Legacy FROM dbo.Wallet;
    END;
    DROP TABLE dbo.Wallet;
END;
GO

IF OBJECT_ID(N'dbo.FinanceTransaction', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.FinanceTransaction(
        TransactionId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_FinanceTransaction PRIMARY KEY,
        ClientId UNIQUEIDENTIFIER NOT NULL,
        MemberId CHAR(32) NOT NULL,
        CategoryId INT NOT NULL,
        Type TINYINT NOT NULL,
        Amount DECIMAL(18,2) NOT NULL,
        Note NVARCHAR(500) NULL,
        TransactionDate DATETIME2(0) NOT NULL,
        ReceiptUrl VARCHAR(260) NULL,
        [Status] VARCHAR(16) NOT NULL CONSTRAINT DF_Transaction_Status DEFAULT 'Approved',
        CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Transaction_Created DEFAULT SYSUTCDATETIME(),
        UpdatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Transaction_Updated DEFAULT SYSUTCDATETIME(),
        CONSTRAINT FK_Transaction_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId),
        CONSTRAINT FK_Transaction_Category FOREIGN KEY(CategoryId) REFERENCES dbo.TransactionCategory(CategoryId),
        CONSTRAINT CK_Transaction_Type CHECK(Type IN (1,2)),
        CONSTRAINT CK_Transaction_Amount CHECK(Amount > 0),
        CONSTRAINT CK_Transaction_Status CHECK([Status] IN ('Pending', 'Approved', 'Cancelled')),
        CONSTRAINT UQ_Transaction_Client UNIQUE(MemberId, ClientId)
    );
    CREATE INDEX IX_Transaction_Member_Date ON dbo.FinanceTransaction(MemberId, TransactionDate DESC);
    CREATE INDEX IX_Transaction_Category ON dbo.FinanceTransaction(CategoryId, TransactionDate DESC);
END;
GO

IF COL_LENGTH(N'dbo.FinanceTransaction', N'Status') IS NULL
BEGIN
    ALTER TABLE dbo.FinanceTransaction
    ADD [Status] VARCHAR(16) NOT NULL
        CONSTRAINT DF_Transaction_Status DEFAULT 'Approved'
        CONSTRAINT CK_Transaction_Status CHECK ([Status] IN ('Pending', 'Approved', 'Cancelled'));
END;
GO

IF OBJECT_ID(N'dbo.Budget', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Budget(
        BudgetId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Budget PRIMARY KEY,
        MemberId CHAR(32) NOT NULL,
        CategoryId INT NULL,
        MonthStart DATE NOT NULL,
        LimitAmount DECIMAL(18,2) NOT NULL,
        CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_Budget_Created DEFAULT SYSUTCDATETIME(),
        CONSTRAINT FK_Budget_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId),
        CONSTRAINT FK_Budget_Category FOREIGN KEY(CategoryId) REFERENCES dbo.TransactionCategory(CategoryId),
        CONSTRAINT CK_Budget_Amount CHECK(LimitAmount > 0),
        CONSTRAINT CK_Budget_MonthStart CHECK(DAY(MonthStart)=1),
        CONSTRAINT UQ_Budget_Member_Category_Month UNIQUE(MemberId, CategoryId, MonthStart)
    );
END;
GO

IF EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_NAME = 'Budget' AND COLUMN_NAME = 'CategoryId' AND IS_NULLABLE = 'NO')
BEGIN
    IF OBJECT_ID(N'dbo.UQ_Budget_Member_Category_Month', N'UQ') IS NOT NULL
        ALTER TABLE dbo.Budget DROP CONSTRAINT UQ_Budget_Member_Category_Month;
    ALTER TABLE dbo.Budget ALTER COLUMN CategoryId INT NULL;
    ALTER TABLE dbo.Budget ADD CONSTRAINT UQ_Budget_Member_Category_Month UNIQUE(MemberId, CategoryId, MonthStart);
END;
GO

IF OBJECT_ID(N'dbo.SavingGoal', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.SavingGoal(
        GoalId INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_SavingGoal PRIMARY KEY,
        MemberId CHAR(32) NOT NULL,
        GoalName NVARCHAR(120) NOT NULL,
        TargetAmount DECIMAL(18,2) NOT NULL,
        SavedAmount DECIMAL(18,2) NOT NULL CONSTRAINT DF_SavingGoal_Saved DEFAULT 0,
        Deadline DATE NULL,
        CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_SavingGoal_Created DEFAULT SYSUTCDATETIME(),
        CONSTRAINT FK_SavingGoal_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId),
        CONSTRAINT CK_SavingGoal_Target CHECK(TargetAmount > 0),
        CONSTRAINT CK_SavingGoal_Saved CHECK(SavedAmount >= 0)
    );
END;
GO

IF OBJECT_ID(N'dbo.SavingGoalHistory', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.SavingGoalHistory(
        HistoryId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_SavingGoalHistory PRIMARY KEY,
        GoalId INT NOT NULL,
        MemberId CHAR(32) NOT NULL,
        Amount DECIMAL(18,2) NOT NULL,
        TotalAfter DECIMAL(18,2) NOT NULL,
        Note NVARCHAR(300) NULL,
        CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_SavingGoalHistory_Created DEFAULT SYSUTCDATETIME(),
        CONSTRAINT FK_SavingGoalHistory_Goal FOREIGN KEY(GoalId) REFERENCES dbo.SavingGoal(GoalId) ON DELETE CASCADE,
        CONSTRAINT FK_SavingGoalHistory_Member FOREIGN KEY(MemberId) REFERENCES dbo.Member(MemberId)
    );
    CREATE INDEX IX_SavingGoalHistory_Goal_Date ON dbo.SavingGoalHistory(GoalId, CreatedAt DESC, HistoryId DESC);
    CREATE INDEX IX_SavingGoalHistory_Member_Date ON dbo.SavingGoalHistory(MemberId, CreatedAt DESC, HistoryId DESC);
END;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Member WHERE Email = 'admin@personalfinance.local')
BEGIN
    INSERT INTO dbo.Member (
        MemberId,
        Email,
        PasswordHash,
        DisplayName,
        RoleId,
        IsActive,
        CreatedAt
    )
    VALUES (
        '11111111111111111111111111111111',
        'admin@personalfinance.local',
        '$2a$11$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy',
        N'Quản trị viên',
        2,
        1,
        SYSUTCDATETIME()
    );
END
ELSE
BEGIN
    UPDATE dbo.Member 
    SET RoleId = 2, IsActive = 1 
    WHERE Email = 'admin@personalfinance.local';
END;
GO
