# RUFI State College 网站

## 新增需求（待完成）

活动报名现由本站处理，收集姓名、邮箱、可选电话、人数和是否需要接送，管理员可在活动卡片选择 Registrations 查看。已发布、未结束的活动可报名，每次 1–20 人。该功能取代 V2 中报名由 Jotform 处理的约定。

每个活动支持无需注册的公开留言，尚未实现。志愿者介绍和后台维护已上线，发布后出现在首页 Local ministry 区域。

活动分享链接目前使用首页 `#event-活动编号`，适用于已发布的未来活动及本年度的已结束活动。其他活动打开时显示不可用。

## 邮件通道

[Brevo 与 SQL Server Database Mail 配置及验证](Brevo.md)

## 管理后台

[后台入口](https://rufistatecollege.org/admin) · [账号、活动、日志和恢复说明](Admin.md)

## 首页活动数据

首页通过 ePage 连接 `DB` 查询 `RUFI.dbo.Events`。[首次建表脚本](001-events.sql) 仅在表不存在时建表并导入六条 2026 年示例，重复运行不会重置数据。

- `StartsAt`、`EndsAt` 按 State College 当地时间填写。首页按 SQL Server 本地时间判断，过了结束时间即归入 Past events。未填结束时间时按开始时间判断。
- 显示已发布的未来活动及本年度已结束活动，按开始时间和编号升序排列。单次最多读取 1000 条。数据库修改后刷新首页即可读取新内容。
- 停止展示时将 `IsPublished` 改为 0。历史 `IsSample` 字段保留以兼容旧数据，页面不再使用该标记。
- 卡片显示 `Title`、时间和 `Location`。详情使用 `Description`，地图链接由地点生成。

## 所属机构与素材来源

项目负责人确认，本站是 [RUF 官网](https://ruf.org/) 体系下的本地子站，使用独立域名。品牌和机构介绍优先参考官网及 [About RUF](https://ruf.org/about/)。

本地介绍、团队和图片优先查阅 [Penn State University RUF International](https://ruf.org/ministry/penn-state-university-ruf-international/)，注意与普通 Penn State RUF 页面区分。官网记载本地国际学生事工始于 2015 年，以 Welcome、Explore、Equip 为主线。可参考 International Cafe 晚餐与讨论活动。具体学期安排、报名入口和表单收件人上线前另行核实。

## 当前开发范围调整

首期暂缓相册及相关功能，包括活动相册展示、相册管理、照片移除申请及审核通知。首页配图和活动封面仍按 V2 需求保留。

## 网站访问地址

- https://rufistatecollege.org
- https://www.rufistatecollege.org

两个域名均已上线，可通过 HTTPS 访问。主域名和重定向方向尚未指定。

## 线上目录和页面入口

**对 `rufiWebsite/` 的任何改动都会立即在线上生效。** 项目初始文件是用于学习 ePage 的示例，正式网站需求以项目需求文档及后续确认为准。

网站入口为 `main`，对应 `rufiWebsite/main/page.xml`。页面地址使用 `https://rufistatecollege.org/rufiWebsite/目录名/子目录名`，按实际目录层级拼接，省略 `page.xml`。也可使用带 `www` 的域名。

| 页面文件 | 访问地址 |
| --- | --- |
| `rufiWebsite/main/page.xml` | https://rufistatecollege.org/rufiWebsite/main |
| `rufiWebsite/samples/button1/page.xml` | https://rufistatecollege.org/rufiWebsite/samples/button1 |
