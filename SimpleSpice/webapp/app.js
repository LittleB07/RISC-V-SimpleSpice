import {drawCircuit} from './circuit.js';
const $ = id => document.getElementById(id);
const STORAGE_PORT = 'simplespice_port';

const defaultParams = {
    Vcc : 12,
    Rb1 : 47000,
    Rb2 : 10000,
    Rc : 2200,
    Re : 1000,
    Rl : 10000,
    Rs : 600,
    beta : 100,
    Vbe : .7,
    Vt : .026,
    Va : 100
};
const topologies = [
    {
        tag : 'CE',
        name : '共射放大器',
        short : '共射',
        ports : [ '基极', '集电极', '射极' ],
        presets : [
            [ '射极交流旁路', {} ], [ '射极负反馈', {bypass_ce : 0} ], [ '饱和演示', {Rc : 15000} ],
            [ '截止演示', {Rb1 : 330000} ]
        ]
    },
    {
        tag : 'CB',
        name : '共基放大器',
        short : '共基',
        ports : [ '射极', '集电极', '基极' ],
        presets : [
            [ '低阻信号源', {Rs : 50} ], [ '理想信号源', {Rs : 0, Va : 0} ],
            [ '截止演示', {Rb1 : 330000} ]
        ]
    },
    {
        tag : 'CC',
        name : '共集放大器',
        short : '共集',
        ports : [ '基极', '射极', '集电极' ],
        presets : [
            [ '射极跟随器', {Rc : 0} ], [ '集电极交流旁路', {Rc : 470, Rl : 2200} ],
            [ '饱和演示', {Rc : 15000} ]
        ]
    }
];
const fields = [
    [ 'Rb1', '上偏置 Rb1', 'kΩ', 1000, .001, 100000 ],
    [ 'Rb2', '下偏置 Rb2', 'kΩ', 1000, .001, 100000 ],
    [ 'Rc', '集电极 Rc', 'kΩ', 1000, 0, 100000 ],
    [ 'Re', '射极 Re', 'kΩ', 1000, .001, 100000 ],
    [ 'Rl', '负载 Rl', 'kΩ', 1000, .001, 100000 ],
    [ 'Rs', '信号源 Rs', 'Ω', 1, 0, 1e8 ],
    [ 'Vcc', '电源 Vcc', 'V', 1, .5, 100 ],
    [ 'beta', '电流增益 β', '', 1, 1, 1000 ],
    [ 'Vbe', '结电压 Vbe', 'V', 1, .3, 1.2 ],
    [ 'Vt', '热电压 Vt', 'mV', .001, 5, 100 ],
    [ 'Va', '厄利电压 Va', 'V', 1, 0, 10000 ]
];
const displayNames = {
    Vth : 'Vth', Rth : 'Rth', Ib : 'Iʙ', Ic : 'Iᴄ', Ie : 'Iᴇ',
    Vb : 'Vʙ', Ve : 'Vᴇ', Vc : 'Vᴄ', Vce : 'Vᴄᴇ',
    gm : 'gₘ', rpi : 'rπ', re : 'rₑ', ro : 'rₒ'
};
const si = {
    Vth : 'V', Rth : 'Ω', Ib : 'A', Ic : 'A', Ie : 'A',
    Vb : 'V', Ve : 'V', Vc : 'V', Vce : 'V',
    gm : 'S', rpi : 'Ω', re : 'Ω', ro : 'Ω',
    Av : 'V/V', Avs : 'V/V', Ri : 'Ω', Ro : 'Ω'
};

let topology = 0, result = null, busy = false, stale = false;
let lastTrace = null;
let viewMode = 'split'; // 'split' | 'tabs'
let activePane = 'c';
let instFilter = 'all'; // 'all' | 'changed' | 'fp'
let selectedInstIndex = null;
let highlightedParamIndices = new Set();
let changedCursor = 0;

async function refreshPorts() {
    const saved = localStorage.getItem(STORAGE_PORT);
    const previous = $('port').value || saved;
    $('refreshPorts').disabled = true;
    try {
        const response = await fetch('/api/ports');
        const data = await response.json();
        if (!response.ok) throw Error(data.error);
        $('port').replaceChildren(...data.ports.map(p => new Option(p.port + ' · ' + p.description, p.port)));
        if (!data.ports.length) $('port').add(new Option('未检测到串口', ''));
        if (previous && data.ports.some(p => p.port === previous)) $('port').value = previous;
    } catch (e) {
        $('port').replaceChildren(new Option('枚举失败', ''));
        $('failure').textContent = e.message;
        $('failure').hidden = false;
    } finally {
        $('refreshPorts').disabled = busy;
        render();
    }
}

function showTrace() {
    const t = result?.uart ?? lastTrace;
    $('linkInfo').textContent = t ? `${t.port} · ${t.baud} bps (${t.tx_bytes ?? '—'} B)` : '—';
    $('nonceValue').textContent = t ? '0x' + t.nonce : '—';
    $('signatureValue').textContent = t?.signature ? '0x' + t.signature : '—';
    $('verified').textContent = t?.signature_ok === true ? '✓ 通过' :
        t?.signature_ok === false ? '✗ 签名异常' : t ? '未完成' : '待运行';
    $('verified').className = t?.signature_ok ? 'verified' : t ? 'unverified' : '';
    $('frames').textContent = t ? [
        '命令  ' + (t.cmd ?? '0x02 (LOAD_IMEM_AND_RUN)'),
        '下发指令字数  ' + (t.word_count ?? '—') + ' words (' + (t.tx_bytes ?? '—') + ' bytes)',
        'TX  ' + (t.tx || '未发送'),
        'RX  ' + (t.rx || '未收到'),
        '请求 CRC  ' + t.tx_crc,
        '响应 CRC  ' + (t.rx_crc ?? '—'),
        '计算所得 CRC  ' + (t.expected_crc ?? '—'),
        '响应 CRC 核验  ' + (t.crc_ok === true ? '通过' : t.crc_ok === false ? '失败' : '未完成'),
        '预期签名  ' + (t.expected ?? '—')
    ].join('\n') : '等待板卡响应';
}

function setLink(el, href, download = false) {
    if (!href) {
        el.removeAttribute('href');
        el.classList.add('disabled');
        return;
    }
    el.href = download ? href + '?download=1' : href;
    el.classList.remove('disabled');
}

function selectInstruction(index) {
    selectedInstIndex = index;
    for (const container of [$('asmView'), $('hexView')]) {
        container.querySelectorAll('.code-line.selected').forEach(el => el.classList.remove('selected'));
        const target = container.querySelector(`.code-line[data-idx="${index}"]`);
        if (target) {
            target.classList.add('selected');
            target.scrollIntoView({block: 'nearest'});
        }
    }
}

function locateParamInAssembly(hexWordStr) {
    const art = result?.artifacts;
    if (!art) return;
    const val = parseInt(hexWordStr, 16) >>> 0;
    const upperRounded = (((val + 0x800) >>> 12) & 0xfffff).toString(16);
    const upperRaw = ((val >>> 12) & 0xfffff).toString(16);
    const matches = new Set();
    for (const inst of art.instructions) {
        if (inst.mnemonic === 'lui') {
            const ops = inst.operands.toLowerCase();
            if (ops.includes('0x' + upperRounded) || ops.includes('0x' + upperRaw)) {
                matches.add(inst.index);
                if (inst.index + 1 < art.instructions.length &&
                    art.instructions[inst.index + 1].mnemonic === 'addi') {
                    matches.add(inst.index + 1);
                }
            }
        }
    }
    highlightedParamIndices = matches;
    if (matches.size > 0 && instFilter !== 'all') {
        instFilter = 'all';
    }
    renderProgramChain();
    const first = [...matches][0];
    if (first !== undefined) {
        selectInstruction(first);
    }
}

function computeCrossCheck(d) {
    if (!d) return null;
    const total = d.rows.length;
    const passCount = d.rows.filter(r => r.passed).length;
    const errors = d.rows.map(r => r.error).filter(e => typeof e === 'number' && Number.isFinite(e));
    const maxErr = errors.length ? Math.max(...errors) : null;
    const regionOk = d.status === d.reference_status;
    return {total, passCount, maxErr, regionOk, passed: d.passed};
}

function openCompareTable() {
    const details = $('hwDetails');
    if (details) details.open = true;
    const target = $('compareSection') || details;
    if (target) target.scrollIntoView({behavior: 'smooth', block: 'start'});
}

function renderProgramChain() {
    const d = result;
    const art = d?.artifacts;
    const pipe = d?.pipeline;

    const grid = $('codeGrid');
    grid.classList.toggle('single-mode', viewMode === 'tabs');
    $('viewSplit').setAttribute('aria-pressed', viewMode === 'split');
    $('viewTabs').setAttribute('aria-pressed', viewMode === 'tabs');
    $('singleTabs').hidden = viewMode !== 'tabs';
    grid.querySelectorAll('.code-pane').forEach(p => {
        p.hidden = viewMode === 'tabs' && p.dataset.pane !== activePane;
    });
    $('singleTabs').querySelectorAll('button').forEach(b => {
        b.setAttribute('aria-pressed', b.dataset.pane === activePane);
    });
    document.querySelectorAll('.filter-group button').forEach(b => {
        b.setAttribute('aria-pressed', b.dataset.filter === instFilter);
    });

    const steps = $('pipelineSteps').querySelectorAll('li');
    steps.forEach(li => li.classList.toggle('done', !!d));
    $('stepExecLabel').textContent = '4. UART 刷入 IMEM 执行';
    $('stepGen').textContent = pipe ? fmt(pipe.generate_ms, 3) + ' ms' : '—';
    $('stepCompile').textContent = pipe ? fmt(pipe.compile_ms, 3) + ' ms' : '—';
    $('stepAudit').textContent = art
        ? `${art.audit.word_count} 条 · FP ${art.audit.fp_total} · .rodata=${art.rodata_bytes}B`
        : '—';
    const xc = computeCrossCheck(d);
    $('stepExec').textContent = d ? `${d.cycles} cyc (${fmt(pipe.execute_ms, 3)} ms)` : '—';
    if (xc) {
        const errTag = xc.maxErr != null ? ` · max ${xc.maxErr.toExponential(1)}` : '';
        $('stepVerify').textContent = xc.passed
            ? `✓ ${xc.passCount}/${xc.total}${errTag}`
            : `△ ${xc.passCount}/${xc.total}${errTag}`;
    } else {
        $('stepVerify').textContent = '—';
    }

    $('imageSha').textContent = art ? 'SHA256 ' + art.sha256.slice(0, 12) : 'SHA256 —';
    const changedCount = art ? art.changed_indices.length : 0;
    $('jumpChanged').disabled = changedCount === 0;
    if (art) {
        const fp = art.audit.fp_counts;
        $('auditSummary').textContent =
            `审计通过：${art.audit.unique_opcodes}/${art.audit.total_whitelist} 类指令 (FADD=${fp['fadd.s']} FSUB=${fp['fsub.s']} FMUL=${fp['fmul.s']} FDIV=${fp['fdiv.s']})`;
        $('diffSummary').hidden = false;
        $('diffSummary').textContent = changedCount > 0
            ? `较上次变化：${changedCount} 条机器码 / ${art.changed_param_lines.length} 行参数`
            : '首次编译或与上次相同';
    } else {
        $('auditSummary').textContent = '白名单审计：待运行';
        $('diffSummary').hidden = true;
    }

    const cKind = $('cVariant').value;
    const asmKind = $('asmVariant').value;
    setLink($('openCLink'), art?.links[cKind]);
    setLink($('dlCLink'), art?.links[cKind], true);
    setLink($('openAsmLink'), art?.links[asmKind]);
    setLink($('dlAsmLink'), art?.links[asmKind], true);
    setLink($('openHexLink'), art?.links.hex);
    setLink($('dlBinLink'), art?.links.bin, true);

    if (!art) {
        $('cView').innerHTML = '<div class="code-empty">运行后显示动态参数头文件与静态 C 源码</div>';
        $('asmView').innerHTML = '<div class="code-empty">运行后显示 GCC 生成的汇编与 lui/addi 立即数指令</div>';
        $('hexView').innerHTML = '<div class="code-empty">运行后显示下发至 FPGA IMEM 的 32 位机器码</div>';
        $('hexMeta').textContent = '0 words';
        return;
    }

    // Pane 1: C source / params_gen.h (clickable #define PARAM_xxx lines link to lui/addi)
    const changedParamSet = new Set(art.changed_param_lines);
    const cText = cKind === 'params' ? art.c_params : art.c_source;
    const cFrag = document.createDocumentFragment();
    cText.split('\n').forEach((line, i) => {
        const row = document.createElement('div');
        const paramMatch = cKind === 'params' ? line.match(/#define\s+PARAM_\w+\s+0x([0-9a-fA-F]{8})u/) : null;
        row.className = 'code-line'
            + (cKind === 'params' && changedParamSet.has(i) ? ' changed' : '')
            + (paramMatch ? ' clickable' : '');
        if (paramMatch) {
            row.title = '点击定位汇编与机器码中加载该立即数的 lui / addi 指令';
            row.onclick = () => locateParamInAssembly(paramMatch[1]);
        }
        const ln = document.createElement('span');
        ln.className = 'ln';
        ln.textContent = String(i + 1).padStart(3, ' ');
        const txt = document.createElement('span');
        if (line.trimStart().startsWith('/*') || line.trimStart().startsWith('//')) {
            txt.className = 'c-comment';
        } else if (line.trimStart().startsWith('#')) {
            txt.className = 'c-macro';
        }
        txt.textContent = line;
        row.append(ln, txt);
        cFrag.append(row);
    });
    $('cView').replaceChildren(cFrag);

    // Filter predicate for Assembly & Hex panes
    const changedIdxSet = new Set(art.changed_indices);
    const passFilter = (idx, inst) => {
        if (instFilter === 'changed') return changedIdxSet.has(idx);
        if (instFilter === 'fp') return !!inst?.is_fp;
        return true;
    };

    // Pane 2: Assembly
    const asmFrag = document.createDocumentFragment();
    if (asmKind === 'dis') {
        let shownAsm = 0;
        for (const inst of art.instructions) {
            if (!passFilter(inst.index, inst)) continue;
            shownAsm++;
            const row = document.createElement('div');
            row.className = 'code-line clickable'
                + (changedIdxSet.has(inst.index) ? ' changed' : '')
                + (highlightedParamIndices.has(inst.index) ? ' param-hit' : '')
                + (inst.is_fp ? ' fp-op' : '')
                + (inst.is_imm_load ? ' imm-op' : '')
                + (selectedInstIndex === inst.index ? ' selected' : '');
            row.dataset.idx = inst.index;
            row.onclick = () => selectInstruction(inst.index);

            const ln = document.createElement('span');
            ln.className = 'ln';
            ln.textContent = inst.pc;
            const mn = document.createElement('span');
            mn.className = 'mnem';
            mn.textContent = inst.mnemonic;
            const ops = document.createElement('span');
            ops.className = 'ops';
            ops.textContent = inst.operands;
            row.append(ln, mn, ops);
            asmFrag.append(row);
        }
        if (!shownAsm) {
            const empty = document.createElement('div');
            empty.className = 'code-empty';
            empty.textContent = instFilter === 'changed' ? '本次与上次相比无变化指令' : '当前筛选条件下无匹配指令';
            asmFrag.append(empty);
        }
    } else {
        art.asm.split('\n').forEach((line, i) => {
            const row = document.createElement('div');
            row.className = 'code-line';
            const ln = document.createElement('span');
            ln.className = 'ln';
            ln.textContent = String(i + 1).padStart(4, ' ');
            const txt = document.createElement('span');
            txt.textContent = line;
            row.append(ln, txt);
            asmFrag.append(row);
        });
    }
    $('asmView').replaceChildren(asmFrag);

    // Pane 3: 32-bit Machine Code (Hex)
    const instMap = new Map(art.instructions.map(x => [x.index, x]));
    const hexFrag = document.createDocumentFragment();
    let shownHex = 0;
    art.hex_lines.forEach((word, idx) => {
        const inst = instMap.get(idx);
        if (!passFilter(idx, inst)) return;
        shownHex++;
        const row = document.createElement('div');
        row.className = 'code-line clickable'
            + (changedIdxSet.has(idx) ? ' changed' : '')
            + (highlightedParamIndices.has(idx) ? ' param-hit' : '')
            + (inst?.is_fp ? ' fp-op' : '')
            + (selectedInstIndex === idx ? ' selected' : '');
        row.dataset.idx = idx;
        row.onclick = () => selectInstruction(idx);

        const ln = document.createElement('span');
        ln.className = 'ln';
        ln.textContent = '0x' + (idx * 4).toString(16).padStart(4, '0');
        const hw = document.createElement('span');
        hw.className = 'hexw';
        hw.textContent = word;
        const mn = document.createElement('span');
        mn.className = 'mnem';
        mn.textContent = inst ? inst.mnemonic : '';
        row.append(ln, hw, mn);
        hexFrag.append(row);
    });
    if (!shownHex) {
        const empty = document.createElement('div');
        empty.className = 'code-empty';
        empty.textContent = instFilter === 'changed' ? '本次与上次相比无变化机器码' : '当前筛选条件下无匹配机器码';
        hexFrag.append(empty);
    }
    $('hexMeta').textContent = instFilter === 'all'
        ? `${art.audit.word_count} words (${art.audit.byte_count} B)`
        : `${shownHex} / ${art.audit.word_count} words`;
    $('hexView').replaceChildren(hexFrag);
}

$('viewSplit').onclick = () => { viewMode = 'split'; renderProgramChain(); };
$('openCompareBtn').onclick = openCompareTable;
$('stepVerifyCard').onclick = () => { if (result) openCompareTable(); };
$('viewTabs').onclick = () => { viewMode = 'tabs'; renderProgramChain(); };
$('singleTabs').querySelectorAll('button').forEach(btn => {
    btn.onclick = () => { activePane = btn.dataset.pane; renderProgramChain(); };
});
document.querySelectorAll('.filter-group button').forEach(btn => {
    btn.onclick = () => { instFilter = btn.dataset.filter; renderProgramChain(); };
});
$('jumpChanged').onclick = () => {
    const list = result?.artifacts?.changed_indices;
    if (!list?.length) return;
    if (instFilter === 'fp') instFilter = 'all';
    const target = list[changedCursor % list.length];
    changedCursor = (changedCursor + 1) % list.length;
    renderProgramChain();
    selectInstruction(target);
};
$('cVariant').onchange = renderProgramChain;
$('asmVariant').onchange = renderProgramChain;

document.querySelectorAll('.quick-links .nav-pill').forEach(a => {
    a.onclick = () => {
        if (viewMode === 'tabs') {
            activePane = a.dataset.jump;
            renderProgramChain();
        }
    };
});

document.querySelectorAll('.copy-btn').forEach(btn => {
    btn.onclick = async () => {
        const art = result?.artifacts;
        if (!art) return;
        let text = '';
        if (btn.dataset.copy === 'c') {
            text = $('cVariant').value === 'params' ? art.c_params : art.c_source;
        } else if (btn.dataset.copy === 'asm') {
            text = $('asmVariant').value === 'dis' ? art.dis : art.asm;
        } else if (btn.dataset.copy === 'hex') {
            text = art.hex_lines.join('\n') + '\n';
        }
        try {
            await navigator.clipboard.writeText(text);
            const old = btn.textContent;
            btn.textContent = '已复制';
            setTimeout(() => { btn.textContent = old; }, 1200);
        } catch {
            btn.textContent = '失败';
        }
    };
});

$('refreshPorts').onclick = () => refreshPorts();
$('port').onchange = () => {
    if ($('port').value) localStorage.setItem(STORAGE_PORT, $('port').value);
    render();
};

function fmt(v, n = 4) {
    if (v == null) return '—';
    if (typeof v !== 'number') return String(v);
    if (!Number.isFinite(v)) return Number.isNaN(v) ? 'NaN' : (v > 0 ? '∞' : '-∞');
    if (v === 0) return '0';
    const abs = Math.abs(v);
    if (abs >= 1e5 || abs < 1e-3) return v.toExponential(Math.max(2, n - 2));
    return String(+v.toPrecision(n));
}

function unit(v, u) {
    if (v == null) return '—';
    if (typeof v !== 'number') return v === '∞' ? '∞ ' + u : String(v);
    if (!Number.isFinite(v)) return fmt(v) + (u ? ' ' + u : '');
    const abs = Math.abs(v);
    if (abs === 0) return '0 ' + u;
    if (u === 'Ω') {
        if (abs >= 1e9) return fmt(v / 1e9) + ' GΩ';
        if (abs >= 1e6) return fmt(v / 1e6) + ' MΩ';
        if (abs >= 1e3) return fmt(v / 1e3) + ' kΩ';
        if (abs < 1) return fmt(v * 1e3) + ' mΩ';
        return fmt(v) + ' Ω';
    }
    if (u === 'A') {
        if (abs < 1e-9) return fmt(v * 1e12) + ' pA';
        if (abs < 1e-6) return fmt(v * 1e9) + ' nA';
        if (abs < 1e-3) return fmt(v * 1e6) + ' µA';
        if (abs < 1) return fmt(v * 1e3) + ' mA';
        return fmt(v) + ' A';
    }
    if (u === 'S') {
        if (abs < 1e-3) return fmt(v * 1e6) + ' µS';
        if (abs < 1) return fmt(v * 1e3) + ' mS';
        return fmt(v) + ' S';
    }
    return fmt(v) + (u ? ' ' + u : '');
}

for (const [i, t] of topologies.entries()) {
    const b = document.createElement('button');
    b.type = 'button';
    b.textContent = t.short + ' ' + t.tag;
    b.onclick = () => selectTopology(i);
    document.querySelector('.tabs').append(b);
}
for (const [i, [ k, label, u, , min, max ]] of fields.entries()) {
    const el = document.createElement('label');
    el.innerHTML = label + '<span class="entry" id="entry_' + k + '"><input type="number" step="any" required id="' + k +
                   '" min="' + min + '" max="' + max + '"><span>' + u + '</span></span>';
    $(i < 6 ? 'resistors' : 'bias').append(el);
}

function selectTopology(i) {
    topology = i;
    const t = topologies[i];
    [...document.querySelector('.tabs').children].forEach(
        (b, j) => b.setAttribute('aria-pressed', j === i));
    $('preset').replaceChildren(...t.presets.map(([ name ], j) => new Option(name, j)),
                                new Option('自定义参数', 'custom'));
    $('bypassLabel').hidden = i !== 0;
    $('topoTag').textContent = t.tag;
    $('circuitName').textContent = t.name;
    $('Rc').min = i === 2 ? '0' : '.001';
    setPreset(0);
}

function setPreset(j) {
    const p = {
        ...defaultParams,
        bypass_ce : topology === 0 ? 1 : 0,
        ...topologies[topology].presets[j][1]
    };
    for (const [k, , , factor] of fields)
        $(k).value = p[k] / factor;
    $('early').checked = p.Va > 0;
    $('bypass').checked = !!p.bypass_ce;
    $('preset').value = j;
    markStale();
}

function params() {
    const p = {topology, bypass_ce : topology === 0 && $('bypass').checked ? 1 : 0};
    for (const [k, , , factor] of fields) {
        const rawVal = $(k).valueAsNumber;
        p[k] = Number.isFinite(rawVal) ? rawVal * factor : NaN;
    }
    if (!$('early').checked)
        p.Va = 0;
    return p;
}

function validateInputs() {
    const p = params();
    const errors = [];
    const warns = [];
    for (const [k, label, u, factor, minUi, maxUi] of fields) {
        const entry = $('entry_' + k);
        entry.classList.remove('invalid', 'soft-warn');
        if (k === 'Va' && !$('early').checked) continue;
        const uiVal = $(k).valueAsNumber;
        const siVal = p[k];
        const minSi = (k === 'Rc' && topology !== 2) ? 1 : minUi * factor;
        const maxSi = maxUi * factor;
        if (!Number.isFinite(uiVal) || !Number.isFinite(siVal)) {
            entry.classList.add('invalid');
            errors.push(`${label} 不能为空或非法数字`);
            continue;
        }
        if (siVal < minSi || siVal > maxSi) {
            entry.classList.add('invalid');
            const minDisp = (k === 'Rc' && topology !== 2) ? '0.001' : minUi;
            errors.push(`${label} 需在 ${minDisp} ～ ${maxUi} ${u} 之间`);
            continue;
        }
        if ((k === 'Va' || k === 'Rc' || k === 'Rs') && siVal > 0 && siVal < 0.001) {
            entry.classList.add('invalid');
            errors.push(`${label} 可设为 0，正值须 ≥ 0.001`);
            continue;
        }
        if ((k === 'Rb2' || k === 'Rb1') && siVal < 100) {
            entry.classList.add('soft-warn');
            warns.push(`${label} < 100 Ω，可能引起分压极端或单精度有效位损失`);
        }
        if (k === 'Re' && siVal < 10) {
            entry.classList.add('soft-warn');
            warns.push(`Re < 10 Ω，静态电流可能过大`);
        }
    }
    // Pre-check CC topology Rc=0 saturation div-by-zero & Vth≈Vbe boundary
    if (!errors.length && Number.isFinite(p.Rb1) && Number.isFinite(p.Rb2) && p.Rb1 > 0 && p.Rb2 > 0) {
        const rb = 1 / (1 / p.Rb1 + 1 / p.Rb2);
        const vth = p.Vcc * rb / p.Rb1;
        if (Math.abs(vth - p.Vbe) < 0.02) {
            warns.push(`Vth (${vth.toFixed(3)} V) 接近 Vbe (${p.Vbe} V)，处于截止/放大临界点`);
        }
        if (p.topology === 2 && p.Rc === 0 && vth > p.Vbe) {
            const ib = (vth - p.Vbe) / (rb + (p.beta + 1) * p.Re);
            const ve = (p.beta + 1) * ib * p.Re;
            if (p.Vcc - ve <= 0.2) {
                $('entry_Rc').classList.add('invalid');
                errors.push('共集电路 Rc = 0 Ω 且进入饱和区会触发除零，请增大 Rc 或调整偏置');
            }
        }
    }
    const guard = $('inputGuard');
    if (errors.length) {
        guard.hidden = false;
        guard.className = 'input-guard error';
        guard.textContent = '参数保护拦截：' + errors[0] + (errors.length > 1 ? `（共 ${errors.length} 项）` : '');
    } else if (warns.length) {
        guard.hidden = false;
        guard.className = 'input-guard';
        guard.textContent = '⚠ 参数提醒：' + warns.join('；');
    } else {
        guard.hidden = true;
    }
    return {valid: errors.length === 0, errors, warns, p};
}

function markStale() {
    if (result) stale = true;
    $('failure').hidden = true;
    $('Va').disabled = !$('early').checked;
    render();
}

function renderWarnings() {
    const list = $('warningsList');
    const items = result?.warnings ?? [];
    if (!items.length) {
        list.hidden = true;
        list.replaceChildren();
        return;
    }
    list.hidden = false;
    const frag = document.createDocumentFragment();
    for (const w of items) {
        const div = document.createElement('div');
        div.className = 'warn-item ' + (w.level || 'warn');
        const prefix = w.level === 'error' ? '⛔ ' : w.level === 'info' ? 'ℹ ' : '⚠ ';
        div.textContent = prefix + w.message;
        frag.append(div);
    }
    list.replaceChildren(frag);
}

function render() {
    const check = validateInputs();
    const d = result, v = d ? Object.fromEntries(d.rows.map(r => [r.name, r.cpu])) : {};
    const active = d?.status === 'ACTIVE';
    drawCircuit($('circuit'), check.p, (d && !stale) ? v : null);

    $('readingsPanel').classList.toggle('is-stale', !!(d && stale));
    $('staleBanner').hidden = !(d && stale);
    $('status').textContent = busy ? '编译运行中' : (d ? (stale ? d.status + ' · 旧' : d.status) : '待运行');
    $('status').className = 'badge ' + (d ? (stale ? 'stale' : (active ? 'active' : 'warn')) : '');

    $('gain').textContent = fmt(v.Av);
    $('gain').title = v.Av != null ? String(v.Av) : '';
    const db = active && typeof v.Av === 'number' && Number.isFinite(v.Av)
        ? (v.Av === 0 ? '−∞' : fmt(20 * Math.log10(Math.abs(v.Av)), 4))
        : '—';
    $('gainExtra').textContent = '幅值 ' + db + ' dB · 源增益 ' + fmt(v.Avs);
    $('ri').textContent = unit(v.Ri, 'Ω');
    $('ri').title = v.Ri != null ? `${v.Ri} Ω` : '';
    $('rout').textContent = unit(v.Ro, 'Ω');
    $('rout').title = v.Ro != null ? `${v.Ro} Ω` : '';

    $('notice').textContent =
        busy ? '正在生成参数头文件 → GCC 编译 → 刷入 IMEM 执行…'
             : d ? ({
                 ACTIVE : '放大区 · 中频小信号模型有效。',
                 CUTOFF : '截止区 · 偏置电压不足，晶体管电流为零。',
                 SATURATION : '饱和区 · 按 VCE = 0.2 V 求解直流工作点，线性增益无效。'
             }[d.status])
                 : '点击运行：生成参数头文件 → 编译汇编与机器码 → 经串口刷入 Basys3 执行。';

    for (const [target, keys] of [[ 'dc', [ 'Ib', 'Ic', 'Ie', 'Vce' ] ],
                                  [ 'ac', [ 'gm', 'rpi', 're', 'ro' ] ]]) {
        $(target).innerHTML = keys.map(k => {
            const full = v[k] != null ? `${v[k]} ${si[k]}` : '';
            return `<div><dt>${displayNames[k]}</dt><dd title="${full}">${unit(v[k], si[k])}</dd></div>`;
        }).join('');
    }
    $('cycles').textContent = d ? d.cycles + ' cycles' : '—';
    $('elapsed').textContent = d ? fmt(d.microseconds) + ' µs' : '—';
    $('words').textContent = d ? d.words + ' / 1024' : '—';
    $('timeLabel').textContent = '编译+串口总耗时';
    $('wall').textContent = d ? fmt(d.seconds, 3) + ' s' : '—';
    $('run').textContent = busy ? '编译并下发至 Basys3…' : '▷ 编译并刷入 Basys3 运行';
    $('run').disabled = busy || !check.valid || !$('port').value;

    showTrace();
    renderWarnings();
    renderProgramChain();

    const xc = computeCrossCheck(d);
    if (xc) {
        const errStr = xc.maxErr != null ? `，最大误差 ${xc.maxErr.toExponential(1)} < 1e-4` : '';
        $('xcheckBanner').hidden = false;
        $('xcheckBanner').className = 'xcheck-banner' + (xc.passed ? '' : ' warn');
        $('xcheckText').textContent = xc.passed
            ? `✓ 数据源自 Basys3 RISC-V (binary32) · 已通过 Python float64 独立交叉验算（${xc.passCount}/${xc.total} 项${errStr}）`
            : `△ Basys3 与 Python float64 参考存在差异（${xc.passCount}/${xc.total} 项通过${xc.regionOk ? '' : '，工作区不同'}）`;
    } else {
        $('xcheckBanner').hidden = true;
    }

    $('accuracy').textContent = xc
        ? (xc.passed
            ? `交叉验算通过（${xc.passCount}/${xc.total}${xc.maxErr != null ? ` · max ${xc.maxErr.toExponential(1)} < 1e-4` : ''}）`
            : `交叉验算存在差异（${xc.passCount}/${xc.total} 项通过）`)
        : '等待运行';
    $('comparison').replaceChildren();
    if (d) {
        const addRow = (cells, pass) => {
            const tr = document.createElement('tr');
            if (!pass) tr.className = 'mismatch';
            for (const val of cells) {
                const td = document.createElement('td');
                td.textContent = val;
                tr.append(td);
            }
            $('comparison').append(tr);
        };
        addRow([ '工作区', d.status, d.reference_status, '—' ], d.status === d.reference_status);
        for (const r of d.rows)
            addRow(
                [
                    r.name + ' / ' + si[r.name], fmt(r.cpu, 7), fmt(r.ref, 9),
                    r.error == null ? '—' : r.error.toExponential(2)
                ],
                r.passed);
    }
    const dump = (start, keys, words) =>
        words
            .map((w, i) => '0x' + (start + 4 * i).toString(16).padStart(3, '0') + '   ' +
                           keys[i].padEnd(10) + ' ' + w)
            .join('\n');
    $('raw').textContent =
        d ? '参数编码（已编入 IMEM 立即数，DMEM 仅写 nonce）\n' +
                dump(256,
                     [
                         'topology', 'bypass_ce', 'Vcc', 'Rb1', 'Rb2', 'Rc', 'Re', 'Rl', 'Rs',
                         'beta', 'Vbe', 'Vt', 'Va', 'nonce'
                     ],
                     d.raw_input) +
                '\n\n输出区（DMEM 0x200..0x24C）\n' +
                dump(512, [ 'status', ...d.rows.map(r => r.name), 'magic', 'signature' ], d.raw_output)
          : '等待 CPU 执行';
}

$('preset').onchange = () => {
    if ($('preset').value !== 'custom') setPreset(+$('preset').value);
};
$('controls').addEventListener('input', e => {
    if (e.target.id === 'preset') return;
    $('preset').value = 'custom';
    if (e.target.id === 'early' && $('early').checked && !$('Va').valueAsNumber)
        $('Va').value = 100;
    markStale();
});
$('form').onsubmit = async e => {
    e.preventDefault();
    if (busy) return;
    const check = validateInputs();
    if (!check.valid) return;
    busy = true;
    lastTrace = null;
    selectedInstIndex = null;
    highlightedParamIndices = new Set();
    changedCursor = 0;
    $('port').disabled = $('refreshPorts').disabled = true;
    $('failure').hidden = true;
    $('run').disabled = $('controls').disabled = true;
    render();
    try {
        const response = await fetch('/api/run', {
            method : 'POST',
            headers : {'Content-Type' : 'application/json'},
            body : JSON.stringify({mode: 'basys3', port: $('port').value, params: check.p})
        });
        const data = await response.json();
        if (!response.ok) {
            lastTrace = data.uart;
            throw Error(data.error ?? response.statusText);
        }
        result = data;
        stale = false;
    } catch (err) {
        $('failure').textContent = '板卡执行失败\n' + err.message;
        $('failure').hidden = false;
    } finally {
        busy = false;
        $('port').disabled = $('refreshPorts').disabled = false;
        $('run').disabled = $('controls').disabled = false;
        render();
        if (!$('failure').hidden) {
            $('status').textContent = '执行失败';
            $('notice').textContent = '请查看下方错误日志。';
        }
    }
};

selectTopology(0);
refreshPorts();
