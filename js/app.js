// 金刚经阅读页交互逻辑
(function () {
    'use strict';

    const STORAGE_KEY = 'jingangjing_data';
    const PASSWORD_SALT = 'jgj_salt_2024';
    const PASSWORD_HASH = '1e45ac67';

    const totalPins = jingangjingData.length;
    let currentPin = 1;
    let isEditMode = false;

    document.addEventListener('DOMContentLoaded', init);

    function init() {
        loadSavedData();
        initPinSelector();
        initCatalog();
        loadPin(1);
        bindEvents();
    }

    // 页面切换：cover / catalog / reader
    function showPage(page) {
        // 编辑状态下离开阅读页时退出编辑，避免编辑框与当前品错位
        if (isEditMode && page !== 'reader') {
            toggleEditMode();
        }
        document.querySelectorAll('.page-section').forEach(function (section) {
            section.style.display = 'none';
        });
        const target = document.getElementById(page + 'Page');
        target.style.display = (page === 'reader' || page === 'catalog') ? 'flex' : 'block';
        if (page === 'reader') {
            const main = document.querySelector('.main-content');
            if (main) main.scrollTop = 0;
        }
    }

    function initCatalog() {
        const catalogList = document.getElementById('catalogList');
        jingangjingData.forEach(function (item, index) {
            const catalogItem = document.createElement('div');
            catalogItem.className = 'catalog-item';

            const parts = splitTitle(item.title, index + 1);
            const number = document.createElement('span');
            number.className = 'catalog-item-number';
            number.textContent = parts.index;
            const name = document.createElement('span');
            name.className = 'catalog-item-title';
            name.textContent = parts.name;
            catalogItem.appendChild(number);
            catalogItem.appendChild(name);

            catalogItem.addEventListener('click', function () {
                showPage('reader');
                loadPin(index + 1);
            });
            catalogList.appendChild(catalogItem);
        });
    }

    function initPinSelector() {
        const select = document.getElementById('pinSelect');
        for (let i = 1; i <= totalPins; i++) {
            const option = document.createElement('option');
            option.value = i;
            option.textContent = '第' + i + '品';
            select.appendChild(option);
        }
    }

    // 把“第一品 法会因由分”拆成品次和品名，方便分别排版
    function splitTitle(title, pinNum) {
        const match = String(title || '').match(/^(第[一二三四五六七八九十百千万零〇0-9]+品)\s*(.*)$/);
        if (match) {
            return { index: match[1], name: match[2] || match[1] };
        }
        return { index: '第' + pinNum + '品', name: String(title || '') };
    }

    function renderPinTitle(title, pinNum) {
        const container = document.getElementById('pinTitle');
        const parts = splitTitle(title, pinNum);
        container.textContent = '';

        const index = document.createElement('span');
        index.className = 'pin-index';
        index.textContent = parts.index;
        const name = document.createElement('span');
        name.className = 'pin-name';
        name.textContent = parts.name;

        container.appendChild(index);
        container.appendChild(name);
    }

    function loadPin(pinNum) {
        if (pinNum < 1 || pinNum > totalPins) return;
        currentPin = pinNum;
        const item = jingangjingData[pinNum - 1];

        renderPinTitle(item.title, pinNum);
        document.getElementById('originalText').innerHTML = formatContent(item.original);
        document.getElementById('zhushiContent').innerHTML = formatZhushi(item.zhushi);
        document.getElementById('yiwenContent').innerHTML = formatContent(item.yiwen);
        document.getElementById('pinSelect').value = String(pinNum);
        document.getElementById('pageInfo').textContent =
            '第 ' + pinNum + ' 品 / 共 ' + totalPins + ' 品';

        document.getElementById('prevBtn').disabled = isEditMode || pinNum === 1;
        document.getElementById('nextBtn').disabled = isEditMode || pinNum === totalPins;
        document.querySelectorAll('.column-body').forEach(function (body) {
            body.scrollTop = 0;
        });
    }

    // 原文与译文：按空行分段，没有换行时整段显示
    function formatContent(text) {
        if (!text || !text.trim()) return '<p class="content-paragraph">暂无内容</p>';
        return text.split(/\n+/)
            .filter(function (paragraph) { return paragraph.trim(); })
            .map(function (paragraph) {
                return '<p class="content-paragraph">' + cleanParagraphStart(paragraph.trim()) + '</p>';
            })
            .join('');
    }

    // 清理段落开头的标点和空白
    function cleanParagraphStart(text) {
        if (!text) return '';
        return text.replace(/^[""''「『【（《〈""'',,，、;；:：.。！？?！\s]+/, '');
    }

    // 注释：按带圈序号拆分
    function formatZhushi(text) {
        if (!text || !text.trim()) return '<p class="note-item">暂无注释</p>';
        return text.split(/(?=[①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑳㉑㉒㉓㉔㉕㉖㉗㉘㉙㉚])/)
            .filter(function (note) { return note.trim(); })
            .map(function (note) {
                const cleaned = cleanParagraphStart(note.trim());
                return '<p class="note-item">' + formatNoteNumber(cleaned) + '</p>';
            })
            .join('');
    }

    function formatNoteNumber(text) {
        const match = text.match(/^([①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑳㉑㉒㉓㉔㉕㉖㉗㉘㉙㉚])(.*)$/);
        if (match) {
            return '<span class="note-number">' + match[1] + '</span>' + match[2];
        }
        return text;
    }

    function bindEvents() {
        document.getElementById('startBtn').addEventListener('click', function () {
            showPage('catalog');
        });
        document.getElementById('backCoverBtn').addEventListener('click', function () {
            showPage('cover');
        });
        document.getElementById('catalogBtn').addEventListener('click', function () {
            showPage('catalog');
        });
        document.getElementById('catalogNavBtn').addEventListener('click', function () {
            showPage('catalog');
        });
        document.getElementById('coverBtn').addEventListener('click', function () {
            showPage('cover');
        });

        document.getElementById('pinSelect').addEventListener('change', function () {
            loadPin(Number(this.value));
        });
        document.getElementById('prevBtn').addEventListener('click', function () {
            loadPin(currentPin - 1);
        });
        document.getElementById('nextBtn').addEventListener('click', function () {
            loadPin(currentPin + 1);
        });

        document.addEventListener('keydown', function (event) {
            if (isEditMode) return;
            if (event.target && /^(INPUT|TEXTAREA|SELECT)$/.test(event.target.tagName)) return;
            if (event.key === 'ArrowUp' && currentPin > 1) {
                event.preventDefault();
                loadPin(currentPin - 1);
            } else if (event.key === 'ArrowDown' && currentPin < totalPins) {
                event.preventDefault();
                loadPin(currentPin + 1);
            }
        });

        document.getElementById('editBtn').addEventListener('click', requestEditToggle);
        document.getElementById('saveBtn').addEventListener('click', saveEdit);
        document.getElementById('cancelBtn').addEventListener('click', toggleEditMode);
        document.getElementById('exportBtn').addEventListener('click', exportData);
    }

    function requestEditToggle() {
        if (!isEditMode) {
            const password = window.prompt('请输入编辑密码：');
            if (password === null) return;
            if (!verifyPassword(password)) {
                window.alert('密码错误！');
                return;
            }
        }
        toggleEditMode();
    }

    function simpleHash(str) {
        let hash = 0;
        for (let i = 0; i < str.length; i++) {
            hash = ((hash << 5) - hash) + str.charCodeAt(i);
            hash = hash & hash;
        }
        return Math.abs(hash).toString(16);
    }

    function verifyPassword(input) {
        return simpleHash(input + PASSWORD_SALT) === PASSWORD_HASH;
    }

    function toggleEditMode() {
        isEditMode = !isEditMode;
        const editBtn = document.getElementById('editBtn');
        editBtn.textContent = isEditMode ? '查看' : '编辑';
        editBtn.classList.toggle('active', isEditMode);

        if (isEditMode) {
            enterEditMode();
        } else {
            exitEditMode();
        }
    }

    function enterEditMode() {
        document.querySelector('.content-three-columns').style.display = 'none';
        document.querySelector('.main-content').classList.add('is-editing');
        document.getElementById('editSection').classList.add('active');
        document.getElementById('pinSelect').disabled = true;

        const item = jingangjingData[currentPin - 1];
        document.getElementById('editTitle').value = item.title || '';
        document.getElementById('editOriginal').value = item.original || '';
        document.getElementById('editZhushi').value = item.zhushi || '';
        document.getElementById('editYiwen').value = item.yiwen || '';

        loadPin(currentPin);
    }

    function exitEditMode() {
        document.getElementById('editSection').classList.remove('active');
        document.querySelector('.main-content').classList.remove('is-editing');
        document.querySelector('.content-three-columns').style.display = '';
        document.getElementById('pinSelect').disabled = false;
        loadPin(currentPin);
    }

    function saveEdit() {
        const item = jingangjingData[currentPin - 1];
        const title = document.getElementById('editTitle').value.trim();

        if (title) item.title = title;
        item.original = document.getElementById('editOriginal').value;
        item.zhushi = document.getElementById('editZhushi').value;
        item.yiwen = document.getElementById('editYiwen').value;

        let saved = true;
        try {
            localStorage.setItem(STORAGE_KEY, JSON.stringify(jingangjingData));
        } catch (error) {
            saved = false;
            console.error('保存数据失败:', error);
        }

        window.alert(saved ? '第 ' + currentPin + ' 品已保存！' : '保存失败：浏览器本地存储不可用');
        toggleEditMode();
    }

    // 加载浏览器中保存的修改，覆盖内置数据
    function loadSavedData() {
        let saved;
        try {
            saved = localStorage.getItem(STORAGE_KEY);
        } catch (error) {
            console.error('读取本地数据失败:', error);
            return;
        }
        if (!saved) return;

        try {
            const savedData = JSON.parse(saved);
            if (!Array.isArray(savedData)) return;

            savedData.forEach(function (item, index) {
                const target = jingangjingData[index];
                if (!target || !item) return;
                ['title', 'original', 'zhushi', 'yiwen'].forEach(function (key) {
                    if (typeof item[key] === 'string') target[key] = item[key];
                });
            });
        } catch (error) {
            console.error('加载保存数据失败:', error);
        }
    }

    function exportData() {
        const blob = new Blob([JSON.stringify(jingangjingData, null, 2)], {
            type: 'application/json'
        });
        const url = URL.createObjectURL(blob);
        const link = document.createElement('a');
        link.href = url;
        link.download = 'jingangjing_data.json';
        document.body.appendChild(link);
        link.click();
        link.remove();
        setTimeout(function () { URL.revokeObjectURL(url); }, 0);
        window.alert('数据已导出！');
    }
})();
