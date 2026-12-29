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

## 数据来源

正文、注释、译文整理自中华典藏《金刚经》：<https://www.diancang.xyz/foxuebaodian/jingangjing/>
