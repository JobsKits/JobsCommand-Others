// node --test Tests/MermaidExporter.test.cjs
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const os = require('node:os');
const fs = require('node:fs');
const { spawnSync } = require('node:child_process');
const mac = path.resolve(__dirname, '../Others@MacOS/【MacOS】导出Mermaid图.command/export.cjs');
const win = path.resolve(__dirname, '../Others@WindowsOS/【WindowsOS】导出Mermaid图.ps1/export.cjs');
const { diagrams, dropped, outputFolder, collect, parse, save } = require(mac);
const valid = '~~~mermaid\nflowchart TD\n  A[开始] --> B[结束]\n~~~';

function fixture(t) {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'Jobs Mermaid - '));
    t.after(() => fs.rmSync(root, { recursive: true, force: true }));
    return root;
}

test('两套独立包的导出器相同', () => {
    assert.deepEqual(fs.readFileSync(mac), fs.readFileSync(win));
});

test('带 BOM、不同围栏长度、示例代码块和未闭合的图', () => {
    const ticks = '\x60'.repeat(3);
    const sample = ['\uFEFF## <span id="id">安装</span>', ticks + '\x60md', valid, ticks + '\x60',
        ticks + ' Mermaid', 'graph LR', 'A --> B', ticks, '### 卸载', valid, '~~~mermaid'].join('\n');
    const blocks = diagrams(sample.replaceAll('\n', '\r\n'));
    assert.equal(blocks.length, 3);
    assert.deepEqual(blocks[0], { heading: '安装', code: 'graph LR\nA --> B', line: 8 });
    assert.equal(blocks[1].heading, '卸载');
    assert.match(blocks[2].error, /结束标记/);
});

test('目录递归，过滤依赖与非 Markdown，直接指定文件不重复导出', t => {
    const root = fixture(t);
    const file = path.join(root, '中文 路径', '项目.MD');
    for (const name of ['中文 路径', 'node_modules', '.git', 'Pods', 'build', '.dart_tool', 'DerivedData']) {
        fs.mkdirSync(path.join(root, name));
        fs.writeFileSync(path.join(root, name, '项目.MD'), '## 标题 / :\n' + valid);
    }
    fs.writeFileSync(path.join(root, 'other.txt'), valid);
    const batch = collect([root, file]);
    assert.equal(batch.files, 1);
    assert.equal(batch.charts.length, 1);
    assert.equal(batch.charts[0].stem, '项目-标题 _ _-01');
    assert.deepEqual(batch.errors, []);
});

test('桌面入口必须给来源，指定文件跳过询问，回车默认系统桌面', t => {
    const root = fixture(t);
    const file = path.join(root, '含 空格.md');
    const desktop = path.join(root, '重定向桌面');
    fs.writeFileSync(file, valid);
    // 在目标目录提问处送 EOF。全程不加载浏览器或写入桌面。
    for (const script of [mac, win]) {
        for (const direct of [true, false]) {
            const result = spawnSync(process.execPath, [script, '--interactive', ...(direct ? [file] : [])], {
                cwd: root, input: direct ? '' : '"' + root + '"\n', encoding: 'utf8', timeout: 5000,
                env: { ...process.env, JOBS_MERMAID_DESKTOP: desktop }
            });
            assert.equal(result.status, 0, result.stderr);
            assert.equal(result.stdout.includes('输入或拖入 .md'), !direct);
            assert.ok(result.stdout.includes('输出文件夹（回车默认 ' + desktop));
            assert.ok(result.stdout.includes('共 1 张'));
            assert.ok(!fs.existsSync(desktop));
        }
    }
    assert.equal(outputFolder('', desktop), desktop);
    assert.equal(outputFolder('"' + desktop + '"', root), desktop);
    assert.equal(outputFolder(desktop, root), desktop);
    assert.throws(() => outputFolder('"目录一" "目录二"', root), /一个/);
});

test('空输入、无效来源和失效的预选文件都在原会话重问，直到整批路径可用', t => {
    const root = fixture(t);
    fs.writeFileSync(path.join(root, '正常 文档.md'), valid);
    fs.writeFileSync(path.join(root, '无图.md'), '# 普通文档');
    fs.writeFileSync(path.join(root, '格式.txt'), valid);
    const lines = ['', '  \t', '"缺引号', '不存在.md', '格式.txt', '无图.md',
        '"正常 文档.md" 不存在.md', '"正常 文档.md"'];
    for (const script of [mac, win]) {
        for (const selected of [[], ['已移动.md']]) {
            const result = spawnSync(process.execPath, [script, '--interactive', ...selected], {
                cwd: root, input: lines.join('\r\n') + '\r\n', encoding: 'utf8', timeout: 5000,
                env: { ...process.env, JOBS_MERMAID_FZF: path.join(root, '禁用选择器') }
            });
            assert.equal(result.status, 0, result.stderr);
            assert.equal(result.stdout.match(/输入或拖入 \.md/g)?.length, lines.length, result.stdout);
            assert.match(result.stdout, /共 1 张/);
            assert.equal(result.stdout.match(/输出文件夹（回车默认 /g)?.length, 1);
        }
    }
});

test('来源提问遇到 EOF 安全结束，批量模式遇到无效路径直接报错', t => {
    const root = fixture(t);
    for (const script of [mac, win]) {
        const options = { cwd: root, input: '', encoding: 'utf8', timeout: 5000 };
        const interactive = spawnSync(process.execPath, [script, '--interactive'], options);
        assert.equal(interactive.status, 0, interactive.stderr);
        assert.match(interactive.stdout, /输入或拖入 \.md/);
        assert.doesNotMatch(interactive.stdout, /输出文件夹/);
        const batch = spawnSync(process.execPath, [script, '--yes', '不存在.md'], options);
        assert.equal(batch.status, 1, batch.stderr);
        assert.doesNotMatch(batch.stdout, /输入或拖入/);
    }
});

test('输出目录无效时只重问保存位置，EOF 前不创建目录', t => {
    const root = fixture(t);
    const file = '文档.md';
    fs.writeFileSync(path.join(root, file), valid);
    const invalid = [file, path.join(file, '子目录'), '"未闭合', '"目录一" "目录二"'];
    for (const script of [mac, win]) {
        const result = spawnSync(process.execPath, [script, '--interactive', file], {
            cwd: root, input: invalid.join('\n') + '\n', encoding: 'utf8', timeout: 5000,
            env: { ...process.env, JOBS_MERMAID_FZF: path.join(root, '禁用选择器') }
        });
        assert.equal(result.status, 0, result.stderr);
        assert.equal(result.stdout.match(/输出文件夹（回车默认 /g)?.length, invalid.length + 1);
        assert.equal(result.stdout.match(/已扫描/g)?.length, 1);
        assert.doesNotMatch(result.stdout, /输入或拖入 \.md/);
        assert.deepEqual(fs.readdirSync(root), [file]);
    }
});

test('两端安全拆分拖放路径，保留中文、空格、反斜杠和特殊字符', () => {
    assert.deepEqual(dropped('/a\\ b/图.md \'/x/$()/1.md\'', false), ['/a b/图.md', '/x/$()/1.md']);
    assert.deepEqual(dropped('"C:\\我的 文档\\A.md" "\\\\NAS\\目录\\B.md"', true),
        ['C:\\我的 文档\\A.md', '\\\\NAS\\目录\\B.md']);
    assert.throws(() => dropped('"未闭合'), /引号/);
    assert.throws(() => parse(['--yes']), /指定/);
    assert.throws(() => parse(['--scale', '9']), /参数/);
});

test('保留已有同名输出和源文档', t => {
    const root = fixture(t);
    const previous = save(root, '图-01', 'svg', 'old');
    const current = save(root, '图-01', 'svg', 'new');
    assert.notEqual(previous, current);
    assert.equal(fs.readFileSync(previous, 'utf8'), 'old');
    assert.equal(fs.readFileSync(current, 'utf8'), 'new');
});

const renderOptions = { skip: process.env.JOBS_MERMAID_RENDER_TEST !== '1' };
const invalid = '~~~mermaid\nbad syntax\n~~~';

function render(script, root, ...args) {
    return spawnSync(process.execPath, [script, '--yes', ...args], {
        cwd: root, encoding: 'utf8', timeout: 120000,
        env: { ...process.env, JOBS_MERMAID_DESKTOP: path.join(root, '桌面') }
    });
}

test('单文件直接保存，部分失败只剩一个时保留旧文件，全部失败不留空分组', renderOptions, t => {
    const root = fixture(t);
    const output = path.join(root, '桌面');
    const source = path.join(root, '流程.md');
    fs.writeFileSync(source, valid);
    const single = render(mac, root, source);
    assert.equal(single.status, 0, single.stderr);
    assert.deepEqual(fs.readdirSync(output), ['流程-01.svg']);
    const original = fs.readFileSync(path.join(output, '流程-01.svg'));

    fs.writeFileSync(source, valid + '\n' + invalid);
    const partial = render(win, root, source);
    assert.equal(partial.status, 1, partial.stderr);
    assert.match(partial.stderr, /流程.md:5/);
    assert.deepEqual(fs.readdirSync(output).sort(), ['流程-01-2.svg', '流程-01.svg']);
    assert.deepEqual(fs.readFileSync(path.join(output, '流程-01.svg')), original);

    fs.writeFileSync(source, invalid + '\n' + invalid);
    const failed = render(mac, root, source);
    assert.equal(failed.status, 1, failed.stderr);
    assert.match(failed.stderr, /已导出 0 个文件/);
    assert.deepEqual(fs.readdirSync(output).sort(), ['流程-01-2.svg', '流程-01.svg']);
});

test('多图单格式和单图多格式按次分组，同名文件和文件夹均保留', renderOptions, t => {
    const root = fixture(t);
    const output = path.join(root, '指定 目录');
    const source = path.join(root, '流程.md');
    fs.writeFileSync(source, valid + '\n' + valid);
    const multiple = render(win, root, '--output', output, source);
    assert.equal(multiple.status, 0, multiple.stderr);
    assert.deepEqual(fs.readdirSync(output), ['Mermaid 导出']);
    const folder = path.join(output, 'Mermaid 导出');
    assert.deepEqual(fs.readdirSync(folder).sort(), ['流程-01.svg', '流程-02.svg']);

    const existing = path.join(output, 'Mermaid 导出-2');
    fs.writeFileSync(existing, '原文件');
    fs.writeFileSync(source, valid);
    const all = render(mac, root, '--output', output, '--format', 'all', source);
    assert.equal(all.status, 0, all.stderr);
    assert.deepEqual(fs.readdirSync(output).sort(), ['Mermaid 导出', 'Mermaid 导出-2', 'Mermaid 导出-3']);
    assert.deepEqual(fs.readdirSync(folder).sort(), ['流程-01.svg', '流程-02.svg']);
    assert.equal(fs.readFileSync(existing, 'utf8'), '原文件');
    assert.deepEqual(fs.readdirSync(path.join(output, 'Mermaid 导出-3')).sort(),
        ['流程-01.pdf', '流程-01.png', '流程-01.svg']);
});

test('真实渲染长图、透明 PNG 和单页 PDF，单张坏图不阻断后续', renderOptions, t => {
    const root = fixture(t);
    const source = path.join(root, '长图.md');
    const output = path.join(root, '桌面');
    const lines = Array.from({length: 121}, (_, i) => 'n' + i + '[步骤 ' + i + '] --> n' + (i + 1));
    const text = invalid + '\n~~~mermaid\nflowchart TD\n%% ' +
        '长'.repeat(51000) + '\n' + lines.join('\n') + '\n~~~';
    fs.writeFileSync(source, text);
    const result = render(mac, root, '--format', 'all', '--theme', 'transparent', source);
    assert.equal(result.status, 1, result.stderr);
    assert.match(result.stderr, /长图.md:1/);
    assert.deepEqual(fs.readdirSync(output), ['Mermaid 导出']);
    const read = ext => fs.readFileSync(path.join(output, 'Mermaid 导出', '长图-02.' + ext));
    const labels = read('svg').toString().replace(/<[^>]+>/g, '');
    assert.ok(labels.includes('步骤 120'), '末尾的节点应完整导出');
    const png = read('png');
    assert.equal(png[25], 6);
    assert.ok(png.readUInt32BE(20) > 16000);
    assert.equal(read('pdf').toString('latin1').match(/\/Type\s*\/Page\b/g)?.length, 1);
    assert.equal(fs.readFileSync(source, 'utf8'), text);
});
