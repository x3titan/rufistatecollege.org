# eServer HTTPS 日志排查

本机 HTTPS 实例的运行目录是 `D:\core\www\eServerHttps`。其中 `eServer.exe` 是运行程序，`config.xml` 是站点和证书等配置文件。多个网站共用此实例，排查时先确认时间、域名和路径。

## 按问题选日志

| 现象 | 文件 | 本机样本中可查的内容 |
| --- | --- | --- |
| 短地址落到错误页面 | `eServer.all.txt` | `url redirect` 映射过程、`user request page` 实际页面路径 |
| 页面打开失败、事务集不存在 | `eServer.wrn.txt` | 无法载入页面、`taskSetName not exists`、连接被阻止 |
| 活动不显示、后台请求慢 | `eServer.all.txt` | `taskset(loadPublicEvents)`、`taskset(adminRequest)` 和 `complete in …ms`。执行完成仍需查看业务返回结果 |
| 图片或静态资源缺失 | `files.all.txt`、`files.wrn.txt` | 前者可查请求路径和磁盘文件，后者有 `get file info error`。用时间和连接标识回查前者 |
| 证书加载失败 | `network.err.txt`、`network.all.txt` | 文件打开失败、证书成功加载记录。注意比较时间，旧错误可能已经解决 |
| 连接、TLS 握手异常 | `network.wrn.txt`、`network.all.txt` | 握手、扩展、超时、连接创建与关闭。单条警告不能证明请求失败 |

`console.all.txt` 也存在，本次只见较早的输出。部分日志有 `*.bak.txt` 备份，当前文件没有目标时段时再查。未核实轮换周期。`eServerOld.*` 属于旧名称，排查当前实例时优先使用上表文件。

## 查询示例

在本机 PowerShell 中读取最近记录。样本使用 UTF-8，常见时间格式为 `MM-dd HH:mm:ss.fff`。

```powershell
$dir = 'D:\core\www\eServerHttps'
Get-Content -LiteralPath (Join-Path $dir 'eServer.all.txt') -Encoding UTF8 -Tail 3000 |
    Select-String -Pattern 'rufistatecollege\.org|/rufiWebsite/|/admin\b|adminRequest|loadPublicEvents'
```

实时跟踪时给 `Get-Content` 加 `-Wait`，复现一次后用 Ctrl+C 停止。网络层或文件层记录可能没有域名，需按相近时间及同一连接标识交叉核对。管理员执行了什么业务操作、结果如何，另查后台 Activity log 对应的 `RUFI.dbo.AdminLog`。

2026-12-22 已抽查上述日志，确认能找到本项目的短路径映射以及两个事务集的执行耗时。排查以只读为主，不把原始日志、客户端地址、请求参数、凭据或其他站点数据复制到仓库。
