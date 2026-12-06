# iwings-parent-android

非官方 iWings 家长端 WebView 客户端（家长端网站：`school.iwingscom.com`）。

本项目只是一个极简的 Android 原生 WebView 壳：启动后直接加载学校家长端网页，保留网页登录状态，支持返回键、作业图片上传与附件下载。应用本身不包含推送、统计、定位等额外功能。

> 本项目为个人自用/家庭内部分发，**非学校或 iWings 官方客户端**，与官方无关。

## 下载与安装

- 从本仓库的 **Releases** 页面下载 `iwings-parent-1.0.0.apk`。
- Android 手机允许「安装未知来源应用」后安装。最低支持 Android 7.0（API 24）。
- 首次打开会加载固定地址的家长端登录页，使用手机号 + 密码登录；勾选「记住密码」后，下次打开会自动登录。

## 应用信息

| 项目 | 值 |
| --- | --- |
| 应用名 | iWings 家长端 |
| 包名 (applicationId) | `com.iwings.parent` |
| 版本 | 1.0.0 (versionCode 1) |
| minSdk / targetSdk | 24 / 34 |
| 内置地址 | `http://school.iwingscom.com/iwings/?openId=...&name=xyzs` |
| 明文流量 | 允许（站点仅支持 HTTP，443 不可用） |
| 体积 | < 2 MB |

## 签名证书

APK 使用本地生成的 release 密钥签名。证书 SHA-256 指纹：

```
e00da801bb8e4ceb3a20a1b3fc4868fd923d02c1b59e2e26e240927b7c577d21
```

可用以下命令核对：

```bash
apksigner verify --print-certs iwings-parent-1.0.0.apk
```

**请务必离线备份 `keystore/` 目录（`iwings-release.p12` 与 `keystore.properties`）及密码。** 该目录已被 `.gitignore` 排除，不会提交到仓库；一旦丢失，后续版本将无法覆盖安装升级（只能卸载重装）。

## 从源码构建

环境：Windows 10/11 + Git Bash，可访问 `dl.google.com` 与 JDK 下载源，约 1 GB 磁盘空间。无需预装 Java / Android SDK / Gradle。

```bash
bash build.sh
```

首次运行会自动下载并安装到 `.toolchain/`（已 gitignore）：

- Temurin JDK 17（Adoptium）
- Android commandline-tools（版本 11076708）
- `platforms;android-34`、`build-tools;34.0.0`、`platform-tools`

构建流程为手动打包（无 Gradle）：`aapt2 link` → `javac` → `d8` → `zipalign` → `apksigner`。

首次构建还会自动生成：

- `keystore/iwings-release.p12`（PKCS12）
- `keystore/keystore.properties`（随机密码、别名）

产物：

```
dist/iwings-parent-1.0.0.apk
```

重装系统/更换电脑后，把备份的 `keystore/` 放回项目根目录即可继续构建出可覆盖升级的 APK。

### 手动校验

```bash
# 签名与证书
.toolchain/jdk-17/bin/java.exe -jar .toolchain/sdk/build-tools/34.0.0/lib/apksigner.jar \
  verify --verbose --print-certs dist/iwings-parent-1.0.0.apk

# 包信息
.toolchain/sdk/build-tools/34.0.0/aapt.exe dump badging dist/iwings-parent-1.0.0.apk
```

## 安装后真机验证清单

1. 打开 App，应直接显示家长端登录页（地址含 `openId` 与 `name`）。
2. 手机号 + 密码登录，勾选「记住密码」。
3. 从最近任务中划掉 App（杀进程）后重新打开，应自动登录并进入首页。
4. 按返回键：网页可后退时后退；在首页再按两次返回键退出（间隔 2 秒内）。
5. 作业上传：点击网页中的上传按钮，应能选择相册图片（支持多选），并成功提交。
6. 文件下载：点击网页中的下载链接，通知栏出现下载任务，文件保存到系统「下载」目录；Android 9 及以下首次下载会请求存储权限。
7. 外部链接（非 `school.iwingscom.com`）应跳转系统浏览器；`tel:` / `mailto:` / `weixin:` 等应尝试唤起对应应用。
8. 断网后打开或刷新，应显示「页面加载失败」及「重试」按钮；恢复网络后点击重试可正常加载。

## 安全与隐私

- 站点仅提供 HTTP 明文访问，登录凭据与 Cookie 在公网传输时**未加密**，请尽量在可信网络下使用，并注意账号安全。
- App 不采集、不上传任何额外数据，不含统计 SDK、推送 SDK、定位权限。
- 登录 Cookie 与 localStorage 保存在应用私有 WebView 数据目录，仅用于保持登录状态。

## 免责声明

本项目为非官方个人项目，仅用于方便家庭成员在手机上访问学校家长端网页。与学校、iWings 官方无任何关联，不提供任何担保。使用本应用产生的账号、隐私与数据风险由使用者自行承担。请遵守学校与平台的使用条款。

## 发布到 GitHub（手动步骤）

若尚未配置远程仓库：

```bash
git remote add origin https://github.com/<你的用户名>/iwings-parent-android.git
git branch -M main
git add .
git commit -m "feat: iWings parent WebView shell v1.0.0"
git push -u origin main
```

然后在 GitHub 仓库页面 **Releases → Draft a new release**：

- Tag：`v1.0.0`
- 标题：`v1.0.0`
- 附件：上传 `dist/iwings-parent-1.0.0.apk`
- 描述中可填入上面的证书 SHA-256 供用户核对
