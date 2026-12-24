# ePage 浏览器引擎源码笔记

源码位于 `D:\core\www\eServerHttps\Scripts\eengine.js`。本次从服务器本机通过 HTTPS 读取 RUFI 首页，再读取页面实际引用的 `/Scripts/eengine.js?v=0.501`。响应正文与磁盘文件的 93,737 字节完全一致。SHA-256 为 `EA8001F12E5464D56CFC22F1A7168BD2D918BD78770EAFB2205CC9C62B05D817`。

下文的行号指向这份 JS 文件。升级后先按函数名定位。除特别注明的浏览器检查外，以下结论来自本版源码。eServer 生成的页面脚本、Studio 属性以及服务端 Script 2 各有自己的实现。

## 1. 从页面找到实现

| 想查的问题 | 引擎入口 | 源码行 |
| --- | --- | --- |
| 控件和文字怎样生成 | `createPanel`、`addText`、`eb.createDiv` | 44–94、1501–1513 |
| 图片、链接、皮肤 | `addImageOnLoad`、`addLink`、`addSkin`、`ee.setImage` | 96–245、834–917 |
| 页面变量、动画、图层 | `g5`、`ee.showAni`、`ee.hideAllLayer` | 252–537 |
| 控件定位、文字、输入 | `ee.getControl`、`ee.getText`、`ee.getEditText`、`eb.addEdit` | 538–610、1721–1784 |
| 尺寸、表格、纵向排列 | `ee.setRect`、`ee.tableAppendRow`、`ee.tiledV` | 615–832、1053–1072、1626–1638 |
| 点击、悬停、按钮 | `ee.setOnClick`、`eb.initMouseEvent`、`eb.initButton` | 971–1045、1272–1457 |
| 页面请求与响应 | `ee.post`、`ee.postUrl`、`TamAjax` | 1074–1097、2219–2282 |
| 移动、删除、坐标 | `ee.removeControl`、`ee.changeParent`、`eb.getDivRectSetting` | 1099–1197、1514–1556 |
| 停靠、绑定、字号 | `eb.setDock`、`eb.setBind`、`eb.processDock` | 1684–1720、1824–2029 |
| 数据集及传输 | `EDataSet`、`eio` | 2054–2217 |

### RUFI 首页的实际执行顺序

对照 [main/page.xml](../rufiWebsite/main/page.xml) 与 eServer 返回的 HTML，可看到以下顺序。

1. 引擎声明 `g5`、`g6`、`g7` 空对象和 `ee`、`eb` 等公共对象。项目的 `g5Items` 函数由生成的页面脚本提供。查 `initHome` 要看项目页面。
2. 页面设置 `ee.pureServer=true` 和 `ee.pageUrl="/rufiWebsite/main"`，定义事务集及回调，创建控件和绑定事件。
3. 页面调用 `ee.initLocalName($g("divRoot"),true)`，再执行控件创建事件。首页根控件调用 `g5.initPageStyles(sender)`，加载阶段调用 `g5.initHome()`。
4. 页面生成的 `timeFragment` 检查 `ee.autoResize` 和窗口尺寸，决定是否调用 `eb.processDock()`。首页在延迟执行的 `prepareHomeControls` 中关闭自动布局。手工调用 `eb.processDock()` 本身没有检查该开关。

## 2. 控件树和文字

- `$g(id)` 遇到字符串调用 `document.getElementById`，否则原样返回。`ee.getControl("explore")` 查找 `ee_explore`。页面外层宿主 `divRoot` 和 ePage 根控件 `ee_divRoot` 是两个不同节点。
- `ee.getControlByLocalName(parent, name)` 仅遍历直接子节点，匹配 `ee_LocalName`。`ee.initLocalName(root,true)` 递归逐层把局部名挂到直接父节点上。局部名称用合法的 JS 标识符，避免与父节点已有属性重名。
- `createPanel` 通过 `eb.createDiv` 建立绝对定位的 div，初始样式包括隐藏溢出、不换行、宋体 9pt，再把控件登记进父节点的 `eeChildren`。文字、皮肤和输入框会增加额外 DOM，所以 `childNodes` 与 `eeChildren` 不等价。
- 移动原生控件用 `ee.changeParent(control,newParent,-1)` 追加到末尾，删除用 `ee.removeControl(control)`。后者递归清理子控件、停靠列表和父控件登记。自建的窗口监听和计时器仍需自行清理。
- 首页 `g5.createEventCard` 克隆的是 DOM。它自行更换 ID、填入文字并绑定事件，这些克隆不会自动加入原生 `eeChildren`。不要依赖 `ee.tiledV` 排列这些卡片。

### 如何选择文字接口

| 场景 | 做法 |
| --- | --- |
| Studio 静态文案 | 维护控件 `text` 属性。运行时 `addText` 建立内层表格，`panel.label` 指向该表格 |
| 已有原生标签，需要显示访客或数据库纯文本 | `ee.getLabel(panel)` 取得单元格，判空后写 `textContent` |
| 已由项目改成纯文本的叶子节点 | 直接写可见节点的 `textContent`。若初始化已替换子树，原来的 `panel.label` 可能仍引用脱离页面的表格 |
| 原生 Edit | `ee.getEditText(edit)`、`ee.setEditText(edit,value)` 处理 `_input.value` 和提示状态。RichEdit 分支读写 HTML |

`ee.setText` 写的是 `innerHTML`，没有标签时会调用 `addText` 创建标签。对未经处理的外部文本可采用以下写法，保留 Panel 内部其他子控件。

```js
var cell = ee.getLabel(sender);
if (cell) cell.textContent = eventTitle;
```

## 3. 布局、滚动与可见性

- `eb.getDivRect` 读取 offset 系列属性。`eb.getDivRectSetting` 优先读取内联像素值并取整数，缺少像素值时回退到 offset。CSS 布局出现偏差时，同时检查两个结果。
- `eb.setDivRect` 只写入数值参数对应的内联像素坐标或尺寸。`ee.setRect(panel,x,y,w,h,refresh)` 还处理尺寸回调、皮肤、标签、图片、Layout 和表格。传 `null` 可保留该项。宽高与原值相等且未强制刷新时会走快速路径。
- `LayoutX` 与 `LayoutY` 先扣除固定项，再按参与分配的 `heavy / totalHeavy` 计算剩余空间。启用权重时确保总权重大于零。
- `eb.setDock`、`eb.setBind` 将控件加入 `dockItem`，`processDock` 逐轮计算，直到矩形不再变化。根控件参考视口，普通控件参考父控件。避免循环绑定和反复登记同一控件。
- 自动字号取外层 `divRoot` 宽高较小值。第 2020–2027 行的公式为 `parseInt(短边 * 3 / 属性值 / 4) + "pt"`。相同屏幕下属性值越大，计算出的字号越小。
- `ee.setVisible(panel,false)` 设置 `visibility:hidden`，传 `true` 恢复为 `inherit`。这与 `display:none` 的占位行为不同。`ee.hideAllLayer(parent)` 只检查直接子节点上的 `layerName`。
- **滚动参数应传布尔值。** 第 918–926 行先把参数按真假转换为 `auto` 或 `hidden`，再依次选择输入框、标签外层或控件本身。字符串 `"hidden"` 为真，会开启滚动。后续关闭滚动请写 `ee.setAutoScroll(panel,false)`。

### 纵向排列的四个参数

```js
ee.tiledV(sender, 6, 10, 8);
ee.tiledResizeV(sender, 2);
```

第一行依次指定容器、项间距、顶部留白和底部留白，并调整容器高度。第二行从当前容器开始处理两层，包含直接父容器。已保存排列参数时重新排列，否则按最大底边调整高度。

本版只跳过内联 `style.visibility == "hidden"` 的子项。间距判断用数组下标 `i != 0`。如果第一个子项隐藏，第二项仍会带项间距。这个细节会影响折叠列表的顶部留白。

## 4. 点击与移动端

`ee.setOnClick(div,func)` 将回调保存为 `div.eeOnClick`，参数为控件和事件。源码用 `"ontouchstart" in window` 选择分支。

| 环境 | 此版本的绑定行为 |
| --- | --- |
| 非触摸分支 | 注册 DOM `click` |
| 触摸分支 | 监听 `touchstart`、`touchmove`、`touchend`。结束时位移小于 20 个屏幕坐标单位、耗时小于 600 毫秒且未取消才执行。途中位移大于 20 会取消本次点击 |
| 悬停 | `setOnMouseEnter` 和 `setOnMouseLeave` 只在非触摸分支注册，同时使用两种鼠标事件。回调应能重复执行 |

**对现有按钮规范的补充**：在触摸分支，单独调用 `sender.click()` 无法触发只绑定了触摸事件的引擎回调。带键盘的触屏设备要单独测试。若需兼容，将共同动作提取到 g5，由原生 `onClick` 和键盘处理分别调用，避免同一动作执行两次。重复调用 `ee.setOnClick` 还会增加监听器，不要在每次刷新时重新绑定同一实例。

## 5. 图片、皮肤和动画

- `ee.setImage(panel,imgUrl,imgMode,alt,title)` 识别 `url:` 前缀并去掉它。其他非空路径按缓存规则拼接。在本项目的 `pureServer` 模式且未设置 `relatedCache` 时，会在前面加 `/cache`。排查图片时先看浏览器最终请求地址。
- 图片模式 `trim` 默认等比铺满并居中裁切；`fill` 等比放入并居中，可能留白；`stretch` 拉伸到容器尺寸；`center` 按原尺寸居中；`normal` 从左上角显示。不要把图片的 `fill` 和控件停靠的 `fill` 混用。
- `addSkin` 与 `ee.setRect` 配合处理九宫格 `9x` 及水平三段 `LR3x`。只改外层宽高可能遗漏皮肤和文字的重排。
- `ee.showAni` 用引擎计时器处理透明度、位置和尺寸，支持 `onAniStart` 与 `onAniEnd`。第 1200 行的 `ee.setAnimationEnd` 监听的是 CSS transition 结束事件。

## 6. 事务集、数据集和表格

首页生成脚本的请求链为 `loadPublicEvents()` → `eio.clear()` → Script 1 写入 → `ee.post("loadPublicEvents")` → 服务器 Script 2 → Ajax 回调准备输入缓存 → Script 3 读取。当前纯服务器分支使用 `ee.pageUrl` 和查询参数 `_T_`。后台 [admin/page.xml](../rufiWebsite/admin/page.xml) 的 `adminRequest` 通过 String32 往返 JSON。

- `eio.clear()` 同时重置 `buffi`、`buffo` 和输入指针 `sp`。接收处理中先取完字段再启动下一事务，避免覆盖共享缓存。
- 数值的每个字节写成两个十六进制字符，Word 和 Int32 先写低位。字符串先写长度再写内容，长度按 JS 的 UTF-16 代码单元计。String8 超过 255、String16 超过 65535 时会直接截断。字段类型和读写顺序必须一致。
- `ee.post` 对输出缓存中的 `^` 和 `<` 做替换。`ee.postUrl` 直接使用输出缓存。两条路径不可直接假设编码完全相同。
- `TamAjax` 每个实例只有一个 `handle`。POST 回调按 `readyState == 4` 触发，没有在此处验证 HTTP 成功状态。后台的 `busy` 标记用于限制重复提交。界面仍需考虑超时、响应解析失败和业务失败。
- `eio.readDataSet()` 先读两个 Word，依次为列数和行数，然后逐行逐列读 String16。内存访问为 `data.getData(列, 行)`，下标从 0 开始。超过列数或行数上界会得到空字符串，字段突然为空时先核对列顺序。
- `ee.getTableCell` 以 `行号 * 列数 + 列号` 索引 `eeChildren`。动态行由 `tableAppendRow` 使用生成的 `jsCreateRow` 创建，`eb.initTableBody` 更新行列标记。`ee.setTableData(tableBody,data,0)` 在动态模式按数据集行数调整控件并执行布局。列定义了 `onUpdate` 时优先调用它，否则默认走 `ee.setText`。

## 7. 验证范围

用临时 HTML 直接载入这份磁盘脚本，在无界面 Chrome 中完成 17 项离线断言。覆盖控件登记与定位、局部名、HTML 文本、滚动真假值、纵向排列、可见性、空值判断、点击与模拟触摸、字符串截断和 Unicode 往返、数据集列行顺序、换父节点及删除。全部通过。

触摸检查通过构造事件触发分支，未使用真机。未在 Studio 打开画布，未执行新的业务事务。核对页面生成顺序时只读取首页和 JS。此次没有修改引擎或线上页面。
