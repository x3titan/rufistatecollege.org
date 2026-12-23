# RUFI State College 项目约定

**`rufiWebsite/` 是线上目录，任何改动都会立即生效。** 初始文件仅供学习 ePage，不能据此推定正式网站的功能需求。学习和分析时只读查看示例。

- 域名和 HTTPS 已上线。入口为 `rufiWebsite/main/`，页面访问路径为 `/rufiWebsite/目录名/子目录名`，保留大小写和层级。
- 项目文档放在 `doc/`，域名和访问示例见 [项目说明](doc/README.md)。
- ePage 学习记录放在 `ePageAI/`，开发前参考 [ePage 页面编程规范](ePageAI/ePage-Coding-Style.md) 和 [ePage 开发指南](ePageAI/ePage-AGENTS.md)。
- 每学到一项 ePage 新知识或发现典型范例，立即在 `ePageAI/` 新增或更新笔记，注明来源、用法和验证状态。新建笔记时同步更新 `ePageAI/README.md` 索引。

- 网站版本直接发布到 rufiWebsite/main，两个域名默认使用该页面，无需另设 preview。
- 每次页面改动都要同时兼顾电脑和手机。检查窄屏及桌面布局、文字换行、触控操作和相关交互，避免横向溢出、遮挡或只能依靠鼠标悬停操作。
- 按钮自身样式在控件的 `onCreate` 中用 `sender.style` 设置，点击逻辑写在按钮自身的 `onClick` 事件里。参考首页 `explore` 控件。
- 所有控件独用的 CSS（含响应式样式）放入各自的 `onCreate`，通过 `sender.style` 设置。页面级和共享样式按用途写入 ePage 原生 g5 函数，由 divRoot.onCreate 调用。pageHead 仅保留元数据。

- divRoot 的 onControlLoad 只调用 g5 入口函数，具体初始化按功能拆分到 g5Items。
