# 本地自签名空格版：编译、安装与回滚记录

本文记录 `feature/native-auto-spacing` 分支上“鼠须管·空格版”的本地构建与安装方式，以及安装过程对当前 Mac 产生的持久改动。

该版本仅供当前 Mac 自用，不用于公开分发。官方鼠须管与空格版使用不同的应用名称、Bundle ID、输入源 ID、通知通道、日志目录和 Rime 用户目录，可以并存。

## 当前实现

- 分支：`feature/native-auto-spacing`
- 原生自动空格：`27dfb9b feat: add native automatic spacing`
- 独立本地版本：`311d4af build: isolate and self-sign local spacing variant`
- 安装与注册修复：`96e491c fix: preserve input method metadata and refresh registration`
- 应用名称：`SquirrelSpacing.app`
- 显示名称：`鼠须管·空格版`
- Bundle ID：`local.jayden.inputmethod.SquirrelSpacing`
- 简体输入源：`local.jayden.inputmethod.SquirrelSpacing.Hans`
- 繁体输入源：`local.jayden.inputmethod.SquirrelSpacing.Hant`
- InputMethodKit 连接名：`SquirrelSpacing_Connection`
- Rime 用户目录：`/Users/jayden/Library/Rime-SquirrelSpacing`
- 日志目录：`$TMPDIR/rime.squirrel-spacing`
- 安装位置：`/Library/Input Methods/SquirrelSpacing.app`
- 代码签名身份：`Jayden Local Code Signing`

主程序由当前 Apple Silicon Mac 上的 Swift 编译器生成，是 `arm64` 架构。应用包中沿用的 librime、插件和 Sparkle 组件来自官方通用版本。

自动空格由 Swift 原生代码实现。用户目录中没有自动空格 Lua 脚本或 Lua 引用；应用包仍包含鼠须管上游自带的通用 `librime-lua.dylib` 插件。

## 安装产生的改动

### 系统级

- `/Library/Input Methods/SquirrelSpacing.app`：约 46 MB，所有者为 `root:wheel`。
- macOS Text Input Services 中注册空格版 Bundle 和简繁输入模式。
- InputMethodKit 在选中空格版时按需启动 `SquirrelSpacing` 进程。

没有添加 LaunchDaemon、LaunchAgent 或登录项，也没有修改官方 `/Library/Input Methods/Squirrel.app`。

### 当前用户

- 登录钥匙串中新增 `Jayden Local Code Signing` 证书及私钥。
- 当前用户信任设置中新增仅限 `Code Signing` 的信任项。
- `com.apple.HIToolbox` 中新增空格版输入源的历史和选择记录。
- `/Users/jayden/Library/Rime-SquirrelSpacing`：从现有 `/Users/jayden/Library/Rime` 复制后独立使用。
- `$TMPDIR/rime.squirrel-spacing`：运行时日志，可由系统或用户清理。

### 源码工作区

- `/Users/jayden/repo/squirrel/manual-build`：本地构建产物，已加入 `.gitignore`。
- `scripts/build-local-spacing.sh`：可复现编译、组装和签名脚本。

Gatekeeper 评估和 SIP 均保持启用；没有执行 `spctl --master-disable`，也没有关闭其他系统安全机制。

## 前置条件

1. macOS 13 或更高版本；当前环境为 Apple Silicon。
2. 已安装 Xcode Command Line Tools：

   ```bash
   xcode-select -p
   xcrun --find swiftc
   xcrun --show-sdk-path
   ```

3. 已安装官方鼠须管 1.1.2。构建脚本将官方应用包用作资源和依赖模板，但不会修改官方应用：

   ```bash
   test -d "/Library/Input Methods/Squirrel.app"
   ```

4. 仓库依赖已经准备好。如果 `Frameworks`、`lib` 或 `librime/dist` 尚未生成，先运行：

   ```bash
   cd /Users/jayden/repo/squirrel
   ./action-install.sh
   ```

5. 登录钥匙串中存在有效的本地代码签名身份：

   ```bash
   security find-identity -p codesigning -v
   ```

   当前应看到：

   ```text
   "Jayden Local Code Signing"
   1 valid identities found
   ```

## 首次创建本地代码签名证书

当前 Mac 已经创建证书，无需重复执行。若将来在另一台 Mac 上重建，可使用“钥匙串访问”的证书助理创建代码签名证书，也可执行以下 Bash 流程。

该流程使用 Homebrew OpenSSL 3，生成 10 年期本地证书，将证书和私钥导入当前用户登录钥匙串，并仅为代码签名添加信任。临时私钥、证书和 PKCS#12 文件会在导入后删除。

```bash
identity="Jayden Local Code Signing"
keychain="/Users/jayden/Library/Keychains/login.keychain-db"
tmpdir=$(mktemp -d /tmp/jayden-codesign.XXXXXX)
trap 'rm -rf "$tmpdir"' EXIT
password=$(/opt/homebrew/bin/openssl rand -hex 24)

/opt/homebrew/bin/openssl req \
  -newkey rsa:3072 \
  -x509 \
  -sha256 \
  -days 3650 \
  -nodes \
  -keyout "$tmpdir/codesign.key" \
  -out "$tmpdir/codesign.crt" \
  -subj "/CN=$identity/O=Jayden Local Development" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,digitalSignature,keyCertSign" \
  -addext "extendedKeyUsage=critical,codeSigning"

/opt/homebrew/bin/openssl pkcs12 \
  -export \
  -legacy \
  -out "$tmpdir/codesign.p12" \
  -inkey "$tmpdir/codesign.key" \
  -in "$tmpdir/codesign.crt" \
  -name "$identity" \
  -passout "pass:$password"

security import "$tmpdir/codesign.p12" \
  -k "$keychain" \
  -P "$password" \
  -T /usr/bin/codesign \
  -T /usr/bin/security

security add-trusted-cert \
  -r trustRoot \
  -p codeSign \
  -k "$keychain" \
  "$tmpdir/codesign.crt"

security find-identity -p codesigning -v
```

不要导出或分享钥匙串中的私钥。获得该私钥的人可以生成具有相同本地代码身份的程序。

## 编译和签名

执行仓库脚本：

```bash
cd /Users/jayden/repo/squirrel
./scripts/build-local-spacing.sh
```

脚本执行以下操作：

1. 使用 Command Line Tools 的 `swiftc` 编译全部 Swift 源码。
2. 使用模块名 `SquirrelSpacing`，避免与官方 Swift 模块冲突。
3. 从官方 `Squirrel.app` 复制资源、librime、插件和 Sparkle 框架。
4. 将主程序替换为本地编译的 `SquirrelSpacing`。
5. 保留官方 Xcode 生成的完整平台和 SDK 元数据。
6. 替换 Bundle ID、输入源 ID、InputMethodKit 连接名及本地化名称。
7. 关闭空格版的 Sparkle 自动更新，避免被官方更新覆盖。
8. 写入包含 `auto_spacing: true` 的 `data/squirrel.yaml`。
9. 使用 `Jayden Local Code Signing` 签署应用包。
10. 执行深度签名验证。

默认输出：

```text
/Users/jayden/repo/squirrel/manual-build/SquirrelSpacing.app
```

使用其他本地签名身份时：

```bash
CODE_SIGN_IDENTITY="证书名称" ./scripts/build-local-spacing.sh
```

## 验证构建结果

```bash
cd /Users/jayden/repo/squirrel

codesign --verify --deep --strict --verbose=2 \
  manual-build/SquirrelSpacing.app

codesign --verify --strict --verbose=2 \
  -R='anchor trusted' \
  manual-build/SquirrelSpacing.app

codesign -dv --verbose=4 \
  manual-build/SquirrelSpacing.app 2>&1 | \
  grep -E 'Identifier|Authority|TeamIdentifier|Signature'
```

预期结果包括：

```text
valid on disk
satisfies its Designated Requirement
explicit requirement satisfied
Identifier=local.jayden.inputmethod.SquirrelSpacing
Authority=Jayden Local Code Signing
```

自签名应用执行 `spctl --assess` 时仍会显示 `rejected`，因为它没有 Apple Developer ID 和公证。这不等于本机签名无效；本地验证以 `codesign` 和 `anchor trusted` 的结果为准。不要关闭 Gatekeeper 来绕过这个差异。

## 首次安装

先切换到官方鼠须管、ABC 或其他输入法，然后执行：

```bash
cd /Users/jayden/repo/squirrel

pkill -x SquirrelSpacing 2>/dev/null || true

sudo rm -rf "/Library/Input Methods/SquirrelSpacing.app"
sudo ditto \
  manual-build/SquirrelSpacing.app \
  "/Library/Input Methods/SquirrelSpacing.app"
sudo chown -R root:wheel "/Library/Input Methods/SquirrelSpacing.app"
```

首次安装时创建独立 Rime 目录：

```bash
if [ ! -d "/Users/jayden/Library/Rime-SquirrelSpacing" ]; then
  ditto \
    "/Users/jayden/Library/Rime" \
    "/Users/jayden/Library/Rime-SquirrelSpacing"
fi
```

注册输入源：

```bash
"/Library/Input Methods/SquirrelSpacing.app/Contents/MacOS/SquirrelSpacing" \
  --register-input-source
```

预期输出：

```text
Registration succeeds ... status=0
```

## 在系统设置中添加

`TISRegisterInputSource` 只会让空格版出现在“可添加输入法”中。当前 macOS 仍要求用户首次在界面中明确添加一次，单独调用 `TISEnableInputSource` 不足以让它出现在菜单栏。

1. 打开“系统设置”。
2. 进入“键盘 → 文字输入 → 编辑”。
3. 点击“添加”。
4. 选择“简体中文”。
5. 选择“鼠须管·空格版”或 `local.jayden.inputmethod.SquirrelSpacing.Hans`。
6. 点击“添加”。

添加完成后可从菜单栏切换，或运行：

```bash
"/Library/Input Methods/SquirrelSpacing.app/Contents/MacOS/SquirrelSpacing" \
  --select-input-source
```

如果菜单没有立即刷新，可以注销并重新登录；开发时也可以重启菜单进程：

```bash
killall TextInputMenuAgent 2>/dev/null || true
```

## 运行验证

确认当前输入源和中英文状态：

```bash
"/Library/Input Methods/SquirrelSpacing.app/Contents/MacOS/SquirrelSpacing" \
  --getascii
```

- `nascii`：Rime 中文状态。
- `ascii`：英文直通状态。

确认进程和自动空格配置：

```bash
pgrep -alf SquirrelSpacing
grep '^auto_spacing:' \
  "/Users/jayden/Library/Rime-SquirrelSpacing/build/squirrel.yaml"
```

先在“文本编辑”中测试以下场景：

- 中文后输入英文字母或数字。
- 英文字母或数字后输入中文。
- 半角标点后输入中文：逗号、冒号等仍补空格；`@ / \ _ #`、开括号（`( [ { <`）和半角引号（双引号、单引号、反引号）不补空格。例如 `@张三`、`/中文`、`#中文话题`、`(中文)` 保持原样。
- 半角单双引号没有左右之分，统一不触发补空格。
- 移动光标后在已有文本中插入中英文。
- Shift 切换中英文。

部分应用若不向 InputMethodKit 提供光标周围文本，基于光标邻接字符的判断仍可能退回保守行为。

## 更新本地版本

保持证书名称、Bundle ID 和输入源 ID 不变，可以让不同构建继续具有稳定的 designated requirement，并保留系统输入法添加记录。

```bash
cd /Users/jayden/repo/squirrel

"/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel" \
  --select-input-source || true
pkill -x SquirrelSpacing 2>/dev/null || true

./scripts/build-local-spacing.sh

sudo rm -rf "/Library/Input Methods/SquirrelSpacing.app"
sudo ditto \
  manual-build/SquirrelSpacing.app \
  "/Library/Input Methods/SquirrelSpacing.app"
sudo chown -R root:wheel "/Library/Input Methods/SquirrelSpacing.app"

"/Library/Input Methods/SquirrelSpacing.app/Contents/MacOS/SquirrelSpacing" \
  --register-input-source
```

通常不需要再次在系统设置中添加。如果名称或菜单仍使用旧缓存，可重启 `TextInputMenuAgent` 或注销登录。

## 完整卸载与回滚

1. 先切换到官方鼠须管或 ABC。
2. 在“系统设置 → 键盘 → 文字输入 → 编辑”中移除“鼠须管·空格版”。
3. 删除应用包：

   ```bash
   pkill -x SquirrelSpacing 2>/dev/null || true
   sudo rm -rf "/Library/Input Methods/SquirrelSpacing.app"
   ```

4. 如果不再需要独立词库和用户数据，可删除：

   ```bash
   rm -rf "/Users/jayden/Library/Rime-SquirrelSpacing"
   ```

5. 如果以后不再编译任何本地签名版本，在“钥匙串访问”中删除：

   - `Jayden Local Code Signing` 证书；
   - 与它配对的私钥；
   - 对应的代码签名信任设置。

6. 可选删除本地构建产物：

   ```bash
   rm -rf "/Users/jayden/repo/squirrel/manual-build"
   ```

源码分支和 Git 提交不会影响系统，可以保留。官方鼠须管、`/Users/jayden/Library/Rime` 及其中的词库不属于空格版卸载范围。
