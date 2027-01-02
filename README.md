# 金刚经网站 · Diamond Sutra (Jingangjing)

仿古典风格的《金刚般若波罗蜜经》全文阅读网站，纯静态、零依赖。

A dependency-free static website for reading the Chinese Diamond Sutra (Jingangjing / Vajracchedika Prajnaparamita Sutra, 《金刚般若波罗蜜经》) in a classical style, with original text, annotations and vernacular translation for all 32 chapters.

关键词 / Keywords：金刚经、金刚般若波罗蜜经、佛经、佛教经典、金刚经原文、金刚经译文、Diamond Sutra、Vajracchedika Prajnaparamita Sutra、Buddhism、Chinese Buddhist scripture、static site。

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

自建服务器的部署脚本、地址、端口、密钥等配置仅保留在本地，不纳入版本库。修改网站内容后，在本地运行发布脚本即可更新站点。

## 数据来源

正文、注释、译文整理自中华典藏《金刚经》：<https://www.diancang.xyz/foxuebaodian/jingangjing/>
<br>感谢<diancang.xyz>-中华典藏
