# RUFI 通知邮件

本机 SQL Server 的 Database Mail 已启用，私有配置名为 `RUFI-Brevo`。2026-12-22 已绑定 Brevo 凭据并通过 `RUFI.dbo.SendRufiMail` 发送测试邮件。邮件编号 1 的状态为 `sent`，收件人已确认在 Gmail 收到。使用免费套餐，不开通付费选项。

1. 在 Brevo 验证发件人或域名，确认事务邮件可用。在 [SMTP & API](https://app.brevo.com/settings/keys/smtp) 的 SMTP 页查找 SMTP login，生成单独的 SMTP key。不要使用网站登录密码或 API key。
2. 在服务器项目根目录打开有 SQL 管理权限的 PowerShell，运行 `.\doc\Set-RufiBrevo.ps1`，按提示依次输入已验证发件地址、SMTP login 和 SMTP key。最后一项隐藏输入。密钥只在本机输入，不放在命令行参数、源码、聊天或截图中。相同脚本也可用于更换凭据。
3. 配置脚本不发信。确认测试地址后，在 SSMS 中将下列占位地址替换为授权的测试收件人再执行。保存输出编号，用于核对结果。

```sql
USE RUFI;
DECLARE @id int;
EXEC dbo.SendRufiMail @Recipient=N'替换成测试邮箱',
    @Subject=N'RUFI mail test', @Body=N'RUFI notification delivery check',
    @MailItemId=@id OUTPUT;
SELECT @id AS MailItemId;
```

稍后按实际编号检查发送情况。

```sql
DECLARE @id int = 0;
SELECT mailitem_id, sent_status, sent_date FROM msdb.dbo.sysmail_allitems WHERE mailitem_id=@id;
SELECT log_date, event_type, description FROM msdb.dbo.sysmail_event_log
WHERE mailitem_id=@id ORDER BY log_date DESC;
```

入队不代表已投递。继续检查 Brevo 事务邮件日志和收件箱。实例为 SQL Server 2012，若 TLS 握手失败，应核对 DatabaseMail.exe 所用的 .NET 和系统 TLS 设置，不要关闭加密。Database Mail 会保留消息内容，避免在测试邮件中放敏感数据。

部署脚本 [003-brevo.sql](003-brevo.sql) 在本机安装邮件配置和 RUFI 发信过程。绑定脚本使用 [Brevo SMTP](https://help.brevo.com/hc/en-us/articles/7924908994450-Send-transactional-emails-using-Brevo-SMTP) 的 587 端口并启用 STARTTLS。`-CheckOnly` 使用占位值测试 SQL 绑定后回滚，不验证 Brevo 登录。未授权公共访问，未修改网站联系表单。接入业务功能时应限制收件人，使用服务端参数化调用，并核对执行身份的 msdb 权限。
