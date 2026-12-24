# ePage 学习记录

`ePageAI/` 用于保存和更新 Codex 对 ePage 的学习记忆，包括工具用法、开发经验、问题排查和验证结果。当前网站的项目文档放在仓库根目录的 `doc/`。

## 学习索引

志愿者联系方式改为私有邮箱。公开 `VolunteerRequest('public')` 的 D 列仅返回是否可联系的标记，邮箱只在管理员列表和数据库端使用。首页 `contactVolunteer` 事务集由服务端获取来源地址并转发留言，`dbo.VolunteerRequest('contact')` 查询已发布志愿者的邮箱并调用 `dbo.SendRufiMail`。同来源 10 分钟限 5 次，代理地址共享时可能影响多个访客。邮件入队不保证送达，Database Mail 保存邮件正文。模拟 SQL 发信与限流、浏览器表单已验证，实际转发待验证。

志愿者管理使用首页和后台各自的 `volunteerTask`，均调用 `dbo.VolunteerRequest`。公开操作只返回已发布资料，修改及照片操作在数据库端验证管理员会话。图片使用现有序列号，保存到 `/uploads/volunteers/`。已通过实际 ePage 事务集验证新增草稿、上传图片、HTTPS 读取、发布后公开可见及删除后不可见。测试资料、账号、会话和图片已清理，操作日志保留。浏览器已用模拟数据检查电脑和手机布局。

活动报名使用 `main/page.xml` 的 `registerEvent` 和 `admin/page.xml` 的 `listRegistrations` 事务集。SQL 过程 `dbo.EventRegistrationRequest` 对提交检查活动发布与时间，并限制来源提交频率。报名列表在数据库端验证管理员会话。SQL 已用回滚事务验证写入和越权拒绝；浏览器提交界面用模拟回执验证，真实访客提交及通过有效管理员会话查看尚待端到端验证。eServer 的 `request.getRemoteAddr()` 如果返回代理地址，多个用户可能共享限流配额，应结合部署拓扑核对。

通过只读反射检查本机 eServer 的 `ScriptRequest`，发现 `request.getRemoteAddr()`、`getRemoteHost()`、`getRemoteBrowser()` 等服务端方法。其值是否为访客真实地址取决于代理拓扑，不能未经验证就作为独立的防滥用依据。活动报名和留言草稿 `doc/005-community.sql` 已在回滚事务中验证基础数据写入，尚未部署。

活动图片的实际上传范例见 `admin/page.xml` 中的 `eventImage` 事务集。Script 1 用 String32 传 JSON，Script 2 先经数据库验证会话并分配序号，再用 `es.saveBase64AsFile` 写入指定 JPEG，最后通过数据库确认关联。已在本机实际验证自动创建父目录及虚拟目录 HTTPS 读取。更多限制和清理约定见 [EventImages.md](../doc/EventImages.md)。

- 活动图片存储需求见 [EventImages.md](../doc/EventImages.md)。现有 `upload/page.xml` 使用 `es.saveBase64AsFile` 和 `es.saveBase64AsFileEx`，该示例缺少适合正式业务的上传校验，不能原样用于活动后台。

已查看 `D:\core\github\twitterG_V2\faith\pc\main\page.xml` 的 `uploadImage` 和 `uploadImage2` 事务集。示例先从 SQL Server 序列 `SEQImageSn` 获取编号，生成分层路径，再用 `es.saveBase64AsFile` 写入。对本机 eServer 的该方法进行只读反射，发现它调用 `extractFilePath` 和 `System.IO.Directory.CreateDirectory`，再写文件，因此具备创建父目录的实现。实际部署仍需验证 eServer 进程的目标目录写入权限、返回值和异常处理。示例中的 token 日志和用户文件扩展名不能直接用于本项目。

后台邮箱邀请使用 `adminRequest` 事务集和 `dbo.AdminRequest`，通过 URL 片段传递一次性码，浏览器读取后移除地址栏片段。访问链接只查询状态，提交密码才消耗邀请。邮件通过 `dbo.SendRufiMail` 入队，数据库保存哈希、期限及邮件编号。数据库模拟邮件的回滚事务已验证邀请、邮箱绑定、激活和链接复用；实际邮箱投递尚待端到端验证。

- [ePage 浏览器引擎源码笔记](eengine.md) 按源码行号查找控件树、布局、触摸事件、图像、事务集和数据集。含 RUFI 首页执行顺序与离线验证结果。

- [SQL Server Database Mail 通知通道](../doc/Brevo.md) 使用本机 RUFI 库的 `dbo.SendRufiMail`。已验证 STARTTLS、SMTP 登录及邮件提交，测试邮件在 `msdb.dbo.sysmail_allitems` 中状态为 `sent`，收件人另行确认 Gmail 已收到。ePage 业务调用尚未接入。

### 后台密码校验

在 `admin/page.xml` 的 `submitAdmin` 与 `adminRequest` 的 Script 2 中同步校验新密码。仅激活和修改密码时检查长度及字母、数字要求。登录不套用新规则。原有 bcrypt 记录保持兼容。超过 72 个 UTF-8 字节时使用内嵌 js-sha256 0.11.1 的 HMAC 接口，以本次 bcrypt 盐为键处理完整输入，再交给 bcrypt。存储时将前缀标记为 `L2b$`，验证时还原。离线模拟已检查长密码末尾差异及旧密码兼容，浏览器表单测试拦截了实际提交。

- [eServer HTTPS 日志排查](eServer-Logs.md) 按页面、事务集、静态文件及 TLS 问题定位日志。

### 管理后台事务集与 g5

参考 [admin/page.xml](../rufiWebsite/admin/page.xml)。`g5.adminCall` 管理单个在途请求，`adminRequest` 通过 `eio.appendString32` 和 `eio.readString32` 交换 JSON。服务端仅接受预定义操作，调用 RUFI 的 `dbo.AdminRequest`。对文本参数先转成 UTF-16LE 十六进制字面量，再用 SQL 变量调用有类型声明的过程，避免把用户输入直接拼到 SQL 语法中。读取多行时先调用 `db.read`，再按列读取。脚本返回给客户端前需排除内部校验字段。

SQL Server 2012 的样式 126 解析本项目的 datetime-local 值时，只有时分会得到 NULL。事务集对 16 位日期时间追加 `:00` 后，已在浏览器验证编辑保存和日志。另已核验账号激活、本人改密、令牌失效和窄屏页面，未用 Studio 验证画布。

### 从数据库动态生成活动卡片

见 [首页](../rufiWebsite/main/page.xml) 的 `loadPublicEvents` 事务集和 `g5.initEventCards`。Script 1 写入请求标记，Script 2 读取标记，通过 `db.executeQuery("DB", sql)` 执行固定查询，先发送成功标记，再用 `eio.appendDataSet` 指定列顺序。Script 3 读成功标记后才调用 `eio.readDataSet()`。用 `data.rowCount` 遍历行，`data.getData(列, 行)` 从零计数。变更列顺序时同步更新 `g5.receiveEvents`。

Studio 中只保留一个 `/divRoot/events/eventTemplate`。运行时 `g5.createEventCard` 克隆该 Panel 对应的 DOM，替换根 ID，移除子控件的重复 ID，用 `textContent` 填充字段。DOM 克隆不会复制 ePage 事件，实例单独绑定点击与键盘动作。详情来自同一行数据。真实首页已在 Chrome 11 种视口宽度核对六条数据库记录、标签切换和详情。空列表与追加卡片仅在浏览器内模拟。

- [ePage 页面编程规范](ePage-Coding-Style.md) 汇总本项目的控件事件、样式归属、g5 函数组织、首页例外和检查清单。

### ePage 原生 g5 页面函数

在 login/page.xml 中，控件通过 `g5.initButtonV3(sender, ...)` 调用页面函数。`g5Items` 下的 `item` 以 name 命名，type="10" 为变量，使用 varValue，type="20" 为函数，使用 functionParam（逗号分隔的形参）和 functionCode（函数体）。增删项目时同步更新 count。

首页 divRoot.onCreate 只调用 `g5.initPageStyles(sender);`。它复用同一个 style 元素，组合 baseStyles、navigationStyles、sectionStyles、eventStyles 和 formStyles 的返回值。brandImageUrl 与 campusImageUrl 分别保存图标和插画数据。pageHead 仅放元数据。eServer 输出已在 Chrome 页面副本验证，11 种视口宽度下的交互检查通过，未打开 Studio。

### 单个控件的样式归属

首页 24 个控件的独用样式已从 `pageHead` 迁到各自的 `onCreate`。静态属性参考 `navHome`，响应式属性参考 `intro`，在创建和窗口大小变化时执行局部函数 `updateLayout()`。覆盖全局重要规则时用 `sender.style.setProperty("属性", "值", "important")`。设置单侧间距后再写 `margin` 简写会覆盖单侧设置，参考 `upcoming` 直接切换 `marginRight`。

伪元素无法用 `sender.style` 直接操作。参考 `header` 和 `label` 的 `onCreate`，使用当前控件 ID 限定伪元素规则。共享规则现由 g5 函数管理。本次已用 Chrome 的首页副本在 320 至 1536px 共 11 种宽度核对布局及交互。

### 按钮编程规范

按钮自身样式写在控件的 `onCreate`，使用 `sender.style`。点击逻辑写在控件自己的 `onClick`，不要在根控件重复绑定。父容器布局单独处理。

实例见 `rufiWebsite/main/page.xml` 的 `/divRoot/hero/intro/explore`。在 `onCreate` 中设置 `sender.style.backgroundColor`、圆角、响应式内边距及悬停效果。键盘激活调用 `sender.click()`，复用 `onClick` 中的 `ee.getControl("events").scrollIntoView();`。

当前首页的初始化脚本会移除内联样式，故示例用 `data-local-style` 标记跳过清理。该标记为本页约定。已在 Chrome 的首页副本上验证 11 种宽度下的样式、点击及回车触发。

### 响应式预览页实例

见 `rufiWebsite/main/page.xml` 的 DivRoot。该页将主要文案保存在 Panel 的 `text`，在 `pageHead` 内提供 viewport，在 g5 函数中管理共享 CSS 网格和媒体查询。浏览器检查发现，ePage 生成的 Panel 自带绝对定位、宋体和 9pt 等内联样式。本例在 `onControlLoad` 中延迟到控件创建后，关闭 `ee.autoResize`，将纯文本 Panel 内容转为文本节点，移除页面内 Panel 的内联样式，交给 CSS 布局。此做法只适合整页由 CSS 接管且文本控件无子控件的场景，不能直接套用到含原生 Edit 或依赖停靠的页面。

已通过本机 HTTPS 在 Chrome 桌面及 390px 视口查看，另用返回页面副本验证活动切换、详情开关和联系表单预览。尚未用 Studio 验证画布。表单字段是运行时创建的 HTML 控件。

### 数据库示例

已通过临时网页实测，当前项目连接名为 `DB`，实际数据库为 `RUFI`。旧示例中的 `PJ` 不适用于此连接。临时页面在 `project.xml` 登记并更新计数后才正常返回，撤销登记后地址回退到默认页面，HTTP 状态仍为 200。应检查实际返回内容。

实测流程如下。DivRoot 的 `onControlLoad` 延迟调用页面事务集 `verifyCatalog()`。Script 1 执行 `eio.appendByte(1);`，Script 2 使用下列只读查询，Script 3 以 `eio.readByte()` 读取结果。浏览器收到 1，确认当前数据库名匹配。测试页已撤下。

```js
eio.readByte();
var result = db.executeQuery("DB", "SELECT DB_NAME() AS catalogName");
var ok = 0;
if (result != null) {
    db.read(result);
    if (db.getString(result, "catalogName") == "RUFI") ok = 1;
}
eio.appendByte(ok);
```

项目负责人确认 ePage 通过 ODBC 连接数据库。本机有 32 位和 64 位 SQL Server Native Client 11.0 驱动。经授权在沙箱外使用 Windows 集成身份验证，通过 ODBC 对 localhost 默认实例执行只读查询成功。版本为 11.0.2100.60 Enterprise Edition (64-bit)，当前 Windows 身份具有 sysadmin 和建库权限。沙箱内无法使用该凭据。网页连接已按上例验证，未测试写入权限。

在本项目的 `rufiWebsite/project.xml` 中，`dbConnections/connection` 通过 `name` 和 `connectionString` 属性登记连接。示例页面的 SQL 可搜索 `SELECT TOP` 和 `GETDATE()`，语法与 SQL Server 一致。仅核对了源码，未连接数据库，不能据此判断线上已安装的平台或版本。笔记不保存连接凭据。

每学到新内容或发现典型范例，立即记录在本目录。已有同类笔记就补充原文，新建笔记则在这里添加链接。

学习具体功能时优先查现有项目代码，结合集成开发环境的提示核对参数和用法。项目负责人说明，目前没有新版说明书，很多新增功能只在开发界面提供提示。旧手册用于理解基础概念，不能据此判断某个函数是否可用。

### 原始主页面代码范例（已被新版首页替换）

以下调用均来自 `rufiWebsite/main/page.xml`，已核对源码，未在运行环境中验证。旧编程手册正文未收录这些调用，参数含义需结合上下文或开发界面提示确认。

| 控件路径 | 事件 | 示例 |
| --- | --- | --- |
| `/divRoot` | `onControlLoad` | `eb.processDock();` |
| `/divRoot/panel114/panel115/panel130` | `onCreate` | `ee.tiledV(sender, 0, rect.h, 500);`，同一事件中还使用了 `eb.getClientSize().h` 计算高度 |
| `/divRoot/panel114/panel115/panel130` | `onCreate` | `ee.tiledResizeV(this, 2);` |
| `/divRoot/panel140/panel323` | `onCreate` | 用 `ee.setOnClick(c, function(sender, event) { ... });` 绑定点击回调（省略函数体） |

**本项目的示例位于线上目录 `rufiWebsite/`，任何改动都会立即生效。** 学习时只读查看，笔记写在本目录。入口为 `main`，域名和路径规则见 [项目说明](../doc/README.md)。

- [ePage 项目开发指南](ePage-AGENTS.md) 涵盖 Studio 控件编辑、组件封装、Task Set、数据库访问和 eServer 验证。
- 阅读实例时，先查 `rufiWebsite/project.xml` 中的页面登记，再根据路径读取对应的 `page.xml`。例如，`/main` 是主页面，`/mainV1` 是旧版备份。

后续记录注明参考文件或操作步骤，区分从源码读到的行为和在 Studio 或 eServer 中实际验证的结果。

## 两份说明书的阅读笔记

以下是旧版手册的说明，尚未在当前 Studio 或 eServer 中验证。

### [ePage 用户使用指南 v2](ePage用户使用指南v2.docx)（2016）

- 第二章第（五）节说明，编辑器中切换图层只影响设计视图。设置了 `layerName` 的控件在运行时创建后默认隐藏。排查页面内容缺失时，检查父级图层和初始化显示逻辑。
- 第二章第（七）节说明，在控件结构表中选中父控件再粘贴，新增控件会放在该父控件的原点。适用于画布上有遮挡的情况。
- 第三章介绍按比例布局。将 `dockX` 或 `dockY` 设为 `ratio` 可按比例调整对应方向的位置和尺寸。字体可单独使用 `fontSizeAuto`。
- 原始示例 XML 对照检查发现，`rufiWebsite/main/page.xml` 中有 86 个控件设置了 `dockX=ratio`，还有 168 个使用 `fill`。其中“主列表”图层下嵌套了“项目组列表”和“任务列表”图层。

### [ePage 编程参考手册](ePage编程参考手册.docx)（2015）

- 第一章介绍客户端控件操作（`ee`）及底层事件和布局（`eb`）。`ee.tableAppendRow` 按设计时第一行的内容和样式追加表格行。
- 第二章介绍服务端数据库、会话、请求和响应等接口。第三章介绍事务集的 `eio` 数据交换。写入和读取要按相同类型和顺序配对，`eio.clear()` 会同时清空输入和输出缓冲区并重置指针。
- `eio.appendDataSet(sqlResult, fields, rowStart, rowCount)` 按逗号分隔的字段顺序打包，起始行从 0 计数。客户端用 `eio.readDataSet()` 读取。

已通过本机 HTTPS 核对两个域名，根路径 / 和 /rufiWebsite/main 均返回新版首页。后续直接发布到 main，无需另设 preview。

手机适配实例见 main/page.xml 的 g5Items 和控件 onCreate。820px 及以下扩大导航和关闭按钮触控区域，表单字号 16px，弹窗以 90dvh 限高并允许内部滚动。Chrome 对首页副本在 320 至 1536px 共 11 种宽度验证了横向溢出、导航同排、活动切换和表单预览，均通过。未做真机测试。

- 首页 divRoot.onControlLoad 只调用 `g5.initHome();`。入口保留 setTimeout 延迟初始化，先 prepareHomeControls，再由 initHomeDialog 返回控制弹窗的函数，传给 initContactForm 和 initEventCards，最后 initHomeNavigation。homeControl 和 bindHomeAction 提供原有的控件定位与交互绑定。已通过 Chrome 11 种宽度检查。

### eServer HTTPS 短路径映射

项目负责人确认，修改 `virtualUrl` 映射后必须重启对应实例的 `eServer.exe` 才能生效。普通页面文件的更新仍然即时生效。

本机实际使用 `D:\core\www\eServerHttps\config.xml`。在 `root/domains/item` 中找到包含目标域名的节点，保留原有 defaultPage，另加一条映射。RUFI 的两个域名共用此节点。

```xml
<virtualUrl url="/admin" target="/rufiWebsite/admin" />
```

本次写入后运行中的 eServer 仍返回首页，经用户同意重启 HTTPS 实例后生效。该实例还承载其他网站。通过本机 TLS 检查两个域名的 /admin 和原始路径，均返回 ee.pageUrl="/rufiWebsite/admin"，根路径仍是 /rufiWebsite/main。检查页面标识可以区分真正的映射和同样返回 HTTP 200 的默认页。

后台日志实例见 admin/page.xml 的 g5.logList。事务集 adminRequest 对日志空结果返回空数组。日志页使用原生 HTML table 和 textContent，窄屏按 data-label 显示字段名。已用模拟数据在 320 至 1280px 五种宽度验证表格、分页和空状态。SQL 回滚测试已确认查询和重复保存不写日志。
