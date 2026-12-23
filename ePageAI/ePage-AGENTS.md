# ePage 项目开发指南

把本文件复制到新项目根目录并命名为 `AGENTS.md`，供 Codex 开发时读取。已有 `AGENTS.md` 的项目可以把适用的章节合并进去。本文整理自 ePage.dev 项目和 ePage Studio 的实际操作。

## 项目结构和开发入口

- 先读项目的 `project.xml`，确认项目名、页面登记和入口。每个页面有自己的目录，`page.xml` 保存控件树、客户端代码和服务端代码，图片等资源通常与它同目录。
- 优先打开 ePage Studio 的 UI Editor 和 Explorer，读懂现有控件、布局、图层和命名方式。新页面沿用当前项目的目录结构和控件约定。
- 用 eServer 解析和发布页面。项目页面通常按 `/<项目名>/<页面路径>` 访问，域名的根地址由 eServer 配置决定。根据当前部署核对实际地址。

## 页面必须能用 Studio 维护

- 用原生 Panel、布局控件和 Edit 搭建页面。把标题、正文、图片、导航、表单和分区设成 Explorer 里能逐项定位的控件。文案放在控件的 `text` 属性，图片放在资源属性，布局、字体和颜色优先使用 Studio 的可编辑属性。
- 给复用或从脚本访问的控件取有意义的名字。定义清楚父子关系、停靠方式和图层。列表等动态内容需要复用行结构时，在 Studio 里建一个可编辑的 Panel 模板，再由运行时代码按数据生成实例。
- `onCreate` 用于控件初始化和事件绑定，点击等交互优先写在对应事件里。静态页面结构避免用整段 HTML 塞进 `innerHTML` 或 `onCreate`。浏览器独有的行为或窄屏样式可以在相应事件和 `pageHead` 内补充。

## 自定义组件

- 用外层 Panel 和内部子控件组成一个组件。通过控件局部名称或实例的子控件定位内部元素，把状态保存在当前实例，供页面通过公开方法调用。
- `userProperty` 的定义格式是 `//#P:name|category|defaultValue|type|enumData|help`。用 `enum` 和逗号分隔的候选值在 Properties 中生成下拉框，用带参数的 `jsMix` 声明浏览器事件。Studio 会把实例值和事件体保存到对应的 `__U_` 字段。
- 例如，高级 Edit 可公开 `editMaxY`、`editFontSize`、`editMode`、`getEditText()` 和 `setEditText()`。组件高度变化时主动调用自定义事件，让不同页面实例决定如何调整父容器。

## Task Set、数据库和文件

- 页面级 Task Set 由三段脚本组成。Script 1 在浏览器收集输入并写入 `eio`，Script 2 在 eServer 读取、校验、执行并写回结果，Script 3 在浏览器读取结果并更新控件。每一程的字段类型和顺序必须匹配。
- 控件也可以调用自己的 `sender.taskSet()`，走 `taskSet`、`taskSetServer` 和 `taskSetReturn`。分块上传可以给每个文件维护独立的已确认字节数，收到服务器回执后再推进对应进度。单次请求的块大小和文件总大小分别处理。
- 数据库连接由项目在 `dbConnections` 下登记并命名。服务端用 `db.executeQuery(连接名, sql)` 查询，用 `db.executeNoneQuery(连接名, sql)` 执行不返回结果集的写入操作。用 `eio.appendDataSet` 选择返回列及范围，用 `eio.readDataSet` 在浏览器读取。连接凭据留在服务端。写入前校验输入和访问权限，用户提交的文本通过支持参数绑定的数据库访问方式处理。

## 完成前验证

- 检查 `page.xml` 可解析，控件路径有对应父控件，计数准确，新增页面及资源已登记到 `project.xml`。
- 在 Studio 打开改过的页面，检查画布和 Explorer 中的控件是否可见、可逐项编辑。再通过项目实际的 eServer 地址验证浏览器画面、导航、窄屏，以及涉及的服务器请求与回执。
- 仓库的提交、推送和部署按新项目已有的工作约定执行。

## 已验证的参考实例

- ePage.dev 的 `home/page.xml` 和 `main/page.xml` 展示可编辑的页面控件树。 `tutorials/page.xml` 包含 Task Set 和数据库教程，`samples/page.xml` 包含高级 Edit、组件级 Task Set 和多文件上传演示。
- 若环境中提供了 Faith 项目，可以查看 `faith/pc/main/page.xml` 的分层页面和高级 Edit。若提供了 ProjectAdmin，可以查看 `main/page.xml` 的数据库操作和 `upload/page.xml` 的分块上传。这些项目用于查证实例，路径按当前环境定位。
