# 金刚经网站

仿古典风格的《金刚般若波罗蜜经》全文阅读网站，纯静态、零依赖。

## 功能

- 完整 32 品，包含封面、目录、阅读三种页面
- 每品并排展示原文、注释、白话译文
- 支持下拉选择、上一品 / 下一品、键盘 ↑↓ 切换
- 响应式布局，适配手机、平板和电脑
- 内置编辑模式：通过密码验证后可修改当前品内容，保存到浏览器本地，并导出完整 JSON

## 目录结构

```text
jingangjing/
├── index.html      # 页面结构
├── css/
│   └── style.css   # 页面样式
├── js/
│   ├── data.js     # 32 品正文数据
│   └── app.js      # 页面交互与编辑逻辑
├── publish.ps1     # 一键上传并发布到 GitHub Pages
├── publish.cmd     # Windows 双击入口
├── publish_server.py   # 一键上传并发布到自建服务器
├── publish_server.cmd  # Windows 双击入口
└── README.md
```

## 使用方法

直接双击打开 `index.html` 即可，无需安装依赖或启动服务器。

如需通过本地服务器访问：

```bash
python -m http.server 8080
```

然后访问 <http://localhost:8080>。

## 编辑数据

点击阅读页的“编辑”，输入编辑密码后可修改当前品的标题、原文、注释和译文。

- “保存”会把修改写入当前浏览器的 `localStorage`，刷新后仍然生效，但只对当前浏览器可见
- “导出数据”会下载包含全部 32 品的 JSON 文件
- 如需让所有访问者看到修改，用导出的 JSON 更新 `js/data.js` 并重新部署即可

## 部署

把 `index.html`、`css/`、`js/` 上传到任意静态托管服务（GitHub Pages、Vercel、Netlify、Cloudflare Pages 等）即可。

### 一键上传并发布到 GitHub Pages

Windows 下双击 `publish.cmd`，或在 PowerShell 中运行：

```powershell
.\publish.ps1
```

首次运行会自动完成以下步骤：

1. 检查 Git；如果本机没有 GitHub CLI，会自动下载官方便携版
2. 打开浏览器让你登录 GitHub 并授权（只需一次）
3. 提交本地改动到 `main` 分支
4. 创建公开仓库 `jingangjing`（已有则直接更新）
5. 推送代码，开启 `main` 分支的 GitHub Pages，并等待网站可访问后输出网址

默认发布地址为 `https://<你的 GitHub 用户名>.github.io/jingangjing/`。之后每次修改内容，再运行一次脚本即可更新网站。

常用参数：

```powershell
.\publish.ps1 -DryRun                          # 只查看将要执行的操作，不做任何修改
.\publish.ps1 -RepoName jingangjing-site       # 使用其他仓库名
.\publish.ps1 -Visibility private              # 新建私有仓库（Pages 可能需要付费方案）
.\publish.ps1 -NoPages                         # 只推送代码，不开启 Pages
.\publish.ps1 -CommitMessage "更新第 5 品注释"  # 自定义本次提交信息
```

如果直接运行 `.ps1` 被 PowerShell 执行策略拦截，请改用 `publish.cmd`。

### 一键发布到自建服务器

双击 `publish_server.cmd`，或在终端运行：

```powershell
python -u .\publish_server.py
```

默认发布目标：

- 服务器：`8.130.53.233`（SSH 端口 22，root 账号）
- 网站目录：`/home/jgj`
- 访问地址：<http://8.130.53.233:6789/>

脚本会使用本机部署密钥 `~/.ssh/jgj_deploy_ed25519`（没有密钥时会提示输入 SSH 密码），然后：

1. 只上传 `index.html`、`css/`、`js/` 到 `/home/jgj`
2. 自动停掉占用 6789 的旧 Python 静态服务
3. 首次部署时把旧站点 `/home/jgj/jgj` 移到 `/home/jgj.legacy-<时间>` 保留
4. 在服务器 nginx 中增加 `6789` 端口站点（配置文件 `/usr/local/nginx/conf/jgj.conf`）
5. 校验 nginx 配置并平滑重载，随后从外网比对文件哈希确认发布成功

以后修改网站内容后，再双击运行一次即可，无需登录服务器操作。需要 Python 3 和 `paramiko`（本机已安装；换机器时可执行 `python -m pip install paramiko`）。

> 旧版站点用 `python3 -m http.server 6789` 提供访问，它是单线程的，一个只连接不发送数据的请求就会把整个站点卡死。现在 6789 端口由服务器上的 nginx 提供静态服务，并设置了请求头/响应超时；已用“20 个空闲连接 + 20 个并发请求”验证不会卡死。

可用参数：

```powershell
python -u .\publish_server.py --help
python -u .\publish_server.py --host 8.130.53.233 --web-port 6789 --remote-dir /home/jgj
python -u .\publish_server.py --key "C:\path\to\your_key"
```

## 数据来源

正文、注释、译文整理自中华典藏《金刚经》：<https://www.diancang.xyz/foxuebaodian/jingangjing/>
