# RUFI State College 后台操作说明

登录地址为 [RUFI Administration](https://rufistatecollege.org/admin)。管理员权限相同。公开首页仍为 `main`。

## 账号与密码

1. 第一次使用时选 **Activate account**，输入用户名、一次性激活码和自行选择的密码。激活码在创建后 24 小时内有效，只能使用一次。首次安装的激活码由服务器管理员保管。
2. 以后选 **Sign in**。密码至少 12 个字符，最多 72 个 UTF-8 字节。连续尝试失败时会触发限制，按同一用户名最近 10 分钟内的 8 次失败计算。
3. 在 **Administrators** 输入新用户名并选择 **Create invitation**。将用户名和一次性激活码私下交给本人。创建者不能为已激活账号设置或重置密码。
4. **My password** 要求原密码。成功后该账号的全部会话失效。会话最长 8 小时，令牌保存在浏览器标签页的 sessionStorage 中。使用完毕选择 **Sign out**。
5. **Delete** 经确认后停用账号、清除凭据并结束全部会话。保留原账号编号、用户名、删除人和时间。已用过的用户名不再分配。允许删除本人和最后一个管理员。

激活码丢失或账号忘记密码时，由其他管理员停用旧账号并邀请一个新用户名。如果已没有任何已激活账号，在服务器项目根目录使用有 RUFI 数据库管理权限的 Windows 身份执行以下命令，选用未占用的用户名。

```powershell
.\doc\New-RufiFirstAdmin.ps1 -Name rufi.recovery
```

本机脚本仅在没有可用的已激活账号时创建邀请，不会修改已有密码。激活后请检查并清理不再使用的待激活账号。

## 活动

在 **Events** 选择 **New event** 或 **Edit**。按 State College 当地时间填写，取消 **Published** 可存为草稿。勾选 **Sample event** 表示演示内容。**Hide** 和 **Publish** 可直接更改公开状态。首页刷新后读取当年已发布活动。

## 日志与维护

**Activity log** 按时间倒序显示，每页 50 条，可查看更早记录。记录后台请求的时间、账号、操作、对象和结果，包括登录失败、激活、退出、查看列表和详情、账号管理、活动写入、修改密码和读取日志。此处记录服务端业务操作，未提交的本地输入和浏览器滚动不记录。后台不提供修改日志或删除日志的功能。

- 数据库脚本见 [002-admin.sql](002-admin.sql)。`dbo.AdminRequest` 通过会话确定操作者，账号软删除字段为 `DeletedAt` 和 `DeletedBy`。数据库表还有 `Administrators`、`AdminSessions`、`AdminLog`。
- [后台页面](../rufiWebsite/admin/page.xml) 的事务集 `adminRequest` 在服务端使用 bcryptjs 3.0.2 同步接口，库和许可证随 Script 2 保存。密码散列成本为 11。激活码和会话令牌由数据库生成，数据库只保留摘要。
- 测试账号 `rufi.qa01` 至 `rufi.qa05` 已软删除。验收记录保留在日志中。
