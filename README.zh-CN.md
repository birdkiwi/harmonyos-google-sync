<p align="center">
  <img src="docs/logo.png" width="160" alt="Synchronizer 标志：手持同步箭头的鳄鱼">
</p>

# Synchronizer

[English](README.md) · [Русский](README.ru.md) · **简体中文** · [Español](README.es.md)

将 Google 通讯录和 Google 日历与 HarmonyOS 的通讯录和日历同步（API 26）。

<p align="center">
  <img src="docs/screenshots/contacts.png" width="240" alt="通讯录标签页">
  <img src="docs/screenshots/calendar.png" width="240" alt="日历标签页">
  <img src="docs/screenshots/settings.png" width="240" alt="设置标签页">
</p>

## 配置

### 1. Google Cloud

1. 在 https://console.cloud.google.com 创建项目，并启用 **People API** 和 **Google Calendar API**。
2. 配置 OAuth 同意屏幕：用户类型选 *External*，范围为 `openid`、`email`、
   `https://www.googleapis.com/auth/contacts` 和 `https://www.googleapis.com/auth/calendar`。将您的账号添加为测试用户。
3. 创建类型为 **iOS** 的 OAuth 客户端 ID，以本应用的包名（bundle name）作为 bundle ID。Google 没有 HarmonyOS
   类型；iOS 类型允许自定义 scheme 回调，且不需要客户端密钥。
4. 在以下**两个**文件中，将 `YOUR_CLIENT_ID` 替换为 `.apps.googleusercontent.com` 之前的部分：
   - `products/default/src/main/ets/config/GoogleConfig.ets`
   - `products/default/src/main/module.json5`（回调 scheme）

同意屏幕处于 *Testing* 状态时，Google 会在 7 天后使登录失效。

#### 无需重新构建即可使用自己的客户端

用户也可以在已安装的应用中使用自己的 Google 客户端：**设置 → 高级设置**。在自己的项目中创建类型为
**Desktop app**（不是 iOS）的客户端 ID，按第 1–2 步启用 API，然后输入客户端 ID（带不带
`.apps.googleusercontent.com` 均可）和客户端密钥。只有在退出登录后才能更换客户端，因为 Google 会将登录与签发它的
客户端绑定。面向用户的分步说明在应用内：**高级设置 → 如何获取客户端 ID 和密钥**（`pages/ClientHelp.ets`，
文本为 `scripts/strings.py` 中的 `client_help_*`）。

iOS 客户端只能将浏览器跳转回 `com.googleusercontent.apps.<prefix>`。应用只能接收 `module.json5` 中的那一个 scheme，
因此其他客户端无法返回应用。Desktop app 客户端则返回到 `http://127.0.0.1:<port>`：登录期间，应用监听一个空闲的
本地端口（`google/Loopback.ets`），请求系统延迟挂起，然后显示一个带按钮的页面，点击即可重新打开应用。

### 2. 华为签名

`READ_CONTACTS` 和 `WRITE_CONTACTS` 是受限（`system_basic`）权限。日历权限（`READ_CALENDAR`、`WRITE_CALENDAR`）
是普通权限，无需审批。在 `AppScope/app.json5` 中设置您的包名，在 AppGallery Connect 中申请这两项权限，并使用包含
这些权限的 profile 签名。否则应用无法安装。

仓库中的 `build-profile.json5` 不包含签名配置。在 DevEco Studio 中打开 **File → Project Structure →
Signing Configs** 并登录（或选择您自己的证书和 profile），DevEco 会在本地添加配置。

## 同步方式

设置中可以分别为通讯录和日历选择方向：双向、仅 Google → 本设备、仅本设备 → Google，或关闭。

- 双向：不同字段的修改会合并。如果两边修改了同一个值，以 Google 为准。
  一侧删除的记录会在另一侧也删除，除非它在另一侧被编辑过；那样的话会被恢复。
- 单向：只复制源端的更改，且源端始终优先。在目标端删除的记录保持删除；只存在于目标端的记录不受影响。
- 首次同步以及每次涉及删除的同步都会显示摘要，并等待确认。
- 只有在应用打开时按下按钮才会同步。没有后台同步。

### 通讯录
- 同步：姓名、昵称、备注、公司、职位、生日、电话、电子邮件、地址、网站。
- 不同步且保持原样：照片、群组/标签、没有年份的生日、其他日期、即时通讯账号、关系。

### 日历
- 每个选中的 Google 日历都会在手机上拥有自己的日历，名为“<名称> (Google)”。只同步这些日历中的日程；
  手机上的其他日历不受影响。
- 同步：标题、时间、时区、全天、地点、描述、提醒、重复规则和跳过的日期。参与者和会议链接只复制到手机。
  绝不会发送邀请邮件。
- 结束超过 90 天的日程保持不变。
- 会复制到手机但绝不会在 Google 上更改的日程：您无法编辑的日历中的日程、他人组织的日程、特殊日程（不在办公室、
  生日等），以及手机无法表示其规则的重复日程，例如“每月最后一个星期五”。这些日程会作为未来一年内的单次日程复制。
- 重复日程中被修改的某一次，在手机上是一个单独的日程。

## 代码（`products/default/src/main/ets`）

| 路径 | 用途 |
| --- | --- |
| `model/`、`sync/Merge.ets`、`sync/Planner.ets` | 匹配、合并和同步模式；不使用系统 API |
| `calendar/` | 日程转换、重复规则、时区 |
| `sync/ContactSync.ets`、`sync/CalendarSync.ets` | 读取两端数据，执行同步计划 |
| `google/` | 登录、People API、Calendar API |
| `device/` | 权限、手机通讯录和日历 |
| `store/` | 存储配对关系和设置的加密数据库 |
| `view/`、`pages/` | 标签页：通讯录、日历、设置 |

单元测试位于 `products/default/src/test`。`hvigorw test` 需要 DevEco 的预览器；要在普通 Node 中运行：
`node scripts/run-unit-tests.cjs`。

## 语言

应用支持英语、俄语、简体中文和西班牙语，并跟随设备语言（其他语言显示英语）。所有文本都在 `scripts/strings.py`
的一张表中。要修改或添加文本，请编辑该表并运行 `python3 scripts/strings.py`：它会生成所有
`resources/<language>/element/string.json`，并检查每种语言是否包含全部文本以及相同的 `%s` 和 `%d` 占位符。
请勿手动编辑这些 JSON 文件。

## 许可证

[MIT](LICENSE)
