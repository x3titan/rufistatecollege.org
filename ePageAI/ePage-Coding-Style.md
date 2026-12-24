# ePage 页面编程规范

适用于 RUFI State College 项目的新增页面和现有页面维护。示例取自 [首页 page.xml](../rufiWebsite/main/page.xml)。这是本项目的开发约定。文中提到的 `initHome` 等函数由项目定义。

维护者在 Studio 中选中控件后，应当能找到它的文案、独有样式和点击入口。涉及多个控件的逻辑放到有明确名称的 g5 函数里。

## 1. 代码放在哪里

`page.xml` 中每个 `control` 的直接子字段按字段名字母顺序排列。控件本身的顺序和脚本内容保持不变。

| 要修改的内容 | 在 Studio 中查找的位置 | 首页示例 |
| --- | --- | --- |
| 页面结构、文案、图片 | Explorer 中的原生控件及其属性 | `explore.text` |
| 单个控件独用的样式、窄屏变化和悬停效果 | 该控件的 `onCreate`，使用 `sender.style` | `explore`、`intro` |
| 子控件的排列、对齐和间距 | 负责排列的父控件属性或其 `onCreate` | `hero` 控制图文排列 |
| 点击后的动作 | 该控件的 `onClick`，复杂操作调用 g5 | `explore.onClick` |
| 页面主题、多个控件共用的样式 | 按用途分组的 g5 函数 | `baseStyles()`、`eventStyles()` |
| 依赖多个控件的初始化 | `divRoot.onControlLoad` 调用 g5 入口 | `initHome()` |
| 页面元数据 | `divRoot.pageHead` | `viewport`、`robots` |

优先用 Studio 原生属性表达布局和外观。需要补充脚本时，避免在多个位置重复设置同一属性。静态页面用原生控件搭建，避免把整页 HTML 放进脚本。

## 2. 按钮范例

在 Explorer 中找到 `/divRoot/hero/intro/explore`。这是一个 Panel，文字由 `text` 属性维护。以下摘录展示事件分工。

**控件的 onCreate**

```js
sender.setAttribute("data-local-style", "");
sender.style.display = "inline-block";
sender.style.backgroundColor = "#154b40";
sender.style.borderRadius = "40px";
sender.style.cursor = "pointer";

function updateButtonSize() {
    var width = window.innerWidth;
    sender.style.padding = width <= 820 ? "13px 17px" :
        width <= 1050 ? "13px 16px" : "13px 24px";
    sender.style.fontSize = width <= 420 ? "14px" : "inherit";
}
updateButtonSize();
window.addEventListener("resize", updateButtonSize);
```

**控件的 onClick**

```js
ee.getControl("events").scrollIntoView();
```

- 使用 `sender` 操作当前实例。访问其他控件时优先使用 `ee.getControl("控件名")`。
- 同一点击动作只绑定一次。用 Panel 作为按钮时，同时提供按钮角色、键盘焦点以及回车和空格键操作。触屏分支的 `ee.setOnClick` 不监听 DOM click，键盘操作不能一概依赖 `sender.click()`。可将共同动作提取到 g5，参考[引擎源码笔记](eengine.md)。
- 首页的 `prepareHomeControls()` 会清除未标记控件的内联样式。`data-local-style` 是本页用于保留样式的标记。其他页面如无此清理逻辑，可省略它。
- 示例适用于随页面常驻的控件。反复创建的控件要避免重复注册窗口事件，并在销毁时移除监听。

## 3. divRoot 只保留入口

**onCreate** 负责启动共享样式初始化。

```js
g5.initPageStyles(sender);
```

**onControlLoad** 负责启动页面功能初始化。

```js
g5.initHome();
```

`pageHead` 只保留元数据。控件专属 CSS、共享 CSS 和业务脚本均按上表归位。

## 4. g5 函数的组织

函数名用小驼峰，尽量体现用途。用 `init` 表示初始化，用 `bind` 表示事件绑定。多个控件重复使用的逻辑、跨控件协作和较长的事件体拆成独立函数。通过参数传入所需控件或回调，避免依赖某个固定实例。

**首页初始化顺序**

```js
// g5.initHome 的函数体
setTimeout(function() {
    g5.prepareHomeControls();
    var showDialog = g5.initHomeDialog();
    g5.initContactForm(showDialog);
    g5.initEventCards(showDialog);
    g5.initHomeNavigation();
}, 0);
```

首页延迟到当前控件创建流程结束后再初始化。弹窗函数返回的回调由表单和活动卡片共用。其他页面按实际依赖确定顺序。

**共享样式的查找路径**

`initPageStyles(sender)` 复用同一个样式节点，按顺序合并下列函数的返回值。维护样式时注意顺序可能影响 CSS 优先级相同的规则。

| 函数 | 负责内容 |
| --- | --- |
| `baseStyles()` | 页面基础布局、颜色、字体和通用状态 |
| `navigationStyles()` | 导航及共用按钮样式 |
| `sectionStyles()` | 分区、标题和多栏布局 |
| `eventStyles()` | 活动卡片、日期及列表切换状态 |
| `formStyles()` | 表单输入和选择控件 |

较长的插画数据单独封装。首页通过 `brandImageUrl()` 和 `campusImageUrl()` 返回图像地址，避免在控件事件里展开整段 SVG。

**直接维护 XML 时**，在 `g5Items` 下登记函数。下例为独立的结构示例。

```xml
<g5Items count="1">
  <item name="applyButtonStyle" type="20">
    <varValue />
    <functionParam>sender</functionParam>
    <functionCode><![CDATA[
sender.style.borderRadius = "40px";
    ]]></functionCode>
  </item>
</g5Items>
```

控件通过 `g5.applyButtonStyle(sender);` 调用。函数使用 `type="20"`，多个形参以逗号分隔，`functionCode` 只写函数体。变量使用 `type="10"`，初始值写入 `varValue`。新增时合并到已有的 `g5Items`，同步更新实际计数。

## 5. 当前首页的例外

首页的 `g5.homeControl(name)` 通过浏览器元素 ID 查找控件。当前首页的 `explore`、`upcoming` 和 `past` 已使用控件自己的 `onClick`。动态活动卡片在 `g5.createEventCard` 中为克隆实例绑定事件。导航和弹窗等仍有通过 `g5.bindHomeAction` 集中绑定的代码。后续迁移某个控件时，同时移除旧绑定，防止覆盖或重复执行。

首页还有脚本接管布局和动态创建联系表单的代码。Studio 画布可能与浏览器显示不同。维护时分别检查控件树和运行效果。

## 6. 提交改动前自查

- [ ] 控件名称有明确含义，父子路径正确，文案可在 Studio 中定位。
- [ ] 单个控件的样式和点击入口可直接找到，根事件保持简短。
- [ ] XML 可解析，`controls`、`g5Items` 和项目登记项计数准确，函数名无重复。
- [ ] 同时检查电脑和手机。调整窗口宽度后确认布局能恢复，文字不溢出、弹窗可关闭、触控无需悬停。
- [ ] 分别检查 Studio 编辑效果和浏览器交互，记录尚未验证的部分。

本项目的 `rufiWebsite/` 是线上目录，修改会立即生效。网站入口为 `main`。部署和访问约定见[项目说明](../doc/README.md)。
