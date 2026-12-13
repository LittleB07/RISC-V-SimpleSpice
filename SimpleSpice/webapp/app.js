import {drawCircuit} from './circuit.js';
const $ = id => document.getElementById(id);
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
    [ 'Rb2', '下偏置 Rb2', 'kΩ', 1000, .001, 100000 ], [ 'Rc', '集电极 Rc', 'kΩ', 1000, 0, 100000 ],
    [ 'Re', '射极 Re', 'kΩ', 1000, .001, 100000 ], [ 'Rl', '负载 Rl', 'kΩ', 1000, .001, 100000 ],
    [ 'Rs', '信号源 Rs', 'Ω', 1, 0, 1e8 ], [ 'Vcc', '电源 Vcc', 'V', 1, .5, 100 ],
    [ 'beta', '电流增益 β', '', 1, 1, 1000 ], [ 'Vbe', '结电压 Vbe', 'V', 1, .3, 1.2 ],
    [ 'Vt', '热电压 Vt', 'mV', .001, 5, 100 ], [ 'Va', '厄利电压 Va', 'V', 1, 0, 10000 ]
];
const displayNames = {
    Vth : 'Vth',
    Rth : 'Rth',
    Ib : 'Iʙ',
    Ic : 'Iᴄ',
    Ie : 'Iᴇ',
    Vb : 'Vʙ',
    Ve : 'Vᴇ',
    Vc : 'Vᴄ',
    Vce : 'Vᴄᴇ',
    gm : 'gₘ',
    rpi : 'rπ',
    re : 'rₑ',
    ro : 'rₒ'
};
const si = {
    Vth : 'V',
    Rth : 'Ω',
    Ib : 'A',
    Ic : 'A',
    Ie : 'A',
    Vb : 'V',
    Ve : 'V',
    Vc : 'V',
    Vce : 'V',
    gm : 'S',
    rpi : 'Ω',
    re : 'Ω',
    ro : 'Ω',
    Av : 'V/V',
    Avs : 'V/V',
    Ri : 'Ω',
    Ro : 'Ω'
};
let topology = 0, result = null, busy = false;
let lastTrace = null;
const hardware = () => $('backend').value === 'basys3';
async function refreshPorts() {
    const previous = $('port').value;
    $('refreshPorts').disabled = true;
    try {
        const response = await fetch('/api/ports');
        const data = await response.json();
        if (!response.ok) throw Error(data.error);
        $('port').replaceChildren(...data.ports.map(p => new Option(p.port + ' · ' + p.description, p.port)));
        if (!data.ports.length) $('port').add(new Option('未检测到串口', ''));
        if (data.ports.some(p => p.port === previous)) $('port').value = previous;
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
    $('boardEvidence').hidden = !hardware();
    if ($('uartFramesWrap')) $('uartFramesWrap').hidden = !hardware();
    $('linkInfo').textContent = t ? t.port + ' · ' + t.baud + ' bps' : '—';
    $('nonceValue').textContent = t ? '0x' + t.nonce : '—';
    $('signatureValue').textContent = t?.signature ? '0x' + t.signature : '—';
    $('verified').textContent = t?.signature_ok === true ? '✓ 通过' :
        t?.signature_ok === false ? '✗ 签名异常' : t ? '未完成' : '待运行';
    $('verified').className = t?.signature_ok ? 'verified' : t ? 'unverified' : '';
    $('frames').textContent = t ? [
        'TX  ' + (t.tx || '未发送'), 'RX  ' + (t.rx || '未收到'),
        '请求 CRC  ' + t.tx_crc, '响应 CRC  ' + (t.rx_crc ?? '—'),
        '计算所得 CRC  ' + (t.expected_crc ?? '—'),
        '响应 CRC 核验  ' + (t.crc_ok === true ? '通过' : t.crc_ok === false ? '失败' : '未完成'),
        '预期签名  ' + (t.expected ?? '—')
    ].join('\n') : '等待板卡响应';
}
$('backend').onchange = () => {
    $('serialControls').hidden = !hardware();
    invalidate();
    if (hardware()) refreshPorts();
};
$('refreshPorts').onclick = () => { invalidate(); refreshPorts(); };
$('port').onchange = invalidate;
function fmt(v, n = 5) { return typeof v === 'number' ? String(+v.toPrecision(n)) : v ?? '—'; }
function unit(v, u) {
    if (v == null)
        return '—';
    if (v === '∞')
        return '∞ ' + u;
    if (u === 'Ω' && Math.abs(v) >= 1000)
        return fmt(v / 1000) + ' kΩ';
    if (u === 'A' && Math.abs(v) < .001)
        return fmt(v * 1e6) + ' µA';
    if (u === 'A' || u === 'S')
        return fmt(v * 1000) + ' m' + u;
    return fmt(v) + ' ' + u;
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
    el.innerHTML = label + '<span class="entry"><input type="number" step="any" required id="' + k +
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
    invalidate();
}
function params() {
    const p = {topology, bypass_ce : topology === 0 && $('bypass').checked ? 1 : 0};
    for (const [k, , , factor] of fields)
        p[k] = $(k).valueAsNumber * factor;
    if (!$('early').checked)
        p.Va = 0;
    return p;
}
function invalidate() {
    result = null;
    lastTrace = null;
    $('failure').hidden = true;
    $('Va').disabled = !$('early').checked;
    render();
}
function render() {
    const d = result, v = d ? Object.fromEntries(d.rows.map(r => [r.name, r.cpu])) : {};
    const active = d?.status === 'ACTIVE';
    drawCircuit($('circuit'), params(), d ? v : null);
    $('status').textContent = d?.status ?? (busy ? '执行中' : '待运行');
    $('status').className = 'badge ' + (d ? (active ? 'active' : 'warn') : '');
    $('gain').textContent = fmt(v.Av);
    const db = active ? (v.Av === 0 ? '−∞' : fmt(20 * Math.log10(Math.abs(v.Av)), 4)) : '—';
    $('gainExtra').textContent = '幅值 ' + db + ' dB · 源增益 ' + fmt(v.Avs);
    $('ri').textContent = unit(v.Ri, 'Ω');
    $('rout').textContent = unit(v.Ro, 'Ω');
    $('notice').textContent =
        d ? ({
            ACTIVE : '放大区 · 中频小信号模型有效。',
            CUTOFF : '截止区 · 偏置电压不足，晶体管电流为零。',
            SATURATION : '饱和区 · 按 VCE = 0.2 V 求解直流工作点，线性增益无效。'
        }[d.status])
          : (busy ? '正在执行 RISC-V 机器码…' : '运行仿真后显示节点电位和电流。');
    for (const [target, keys] of [[ 'dc', [ 'Ib', 'Ic', 'Ie', 'Vce' ] ],
                                  [ 'ac', [ 'gm', 'rpi', 're', 'ro' ] ]]) {
        $(target).innerHTML = keys.map(k => '<div><dt>' + displayNames[k] + '</dt><dd>' +
                                            unit(v[k], si[k]) + '</dd></div>')
                                  .join('');
    }
    $('cycles').textContent = d ? d.cycles + ' cycles' : '—';
    $('elapsed').textContent = d ? fmt(d.microseconds) + ' µs' : '—';
    $('words').textContent = d ? d.words + ' / 1024' : '—';
    const trace = d?.uart ?? lastTrace;
    $('timeLabel').textContent = hardware() ? '串口通信总耗时' : '仿真调用耗时';
    $('wall').textContent = trace ? fmt(trace.milliseconds, 5) + ' ms' : d ? fmt(d.seconds, 3) + ' s' : '—';
    $('run').textContent = busy ? (hardware() ? '等待板卡响应…' : '正在运行 XSim…') :
        (hardware() ? '▷ 在 Basys3 上运行' : '▷ 在 RISC-V CPU 上运行仿真');
    $('run').disabled = busy || (hardware() && !$('port').value);
    showTrace();
    $('accuracy').textContent =
        d ? (d.passed ? '全部指标通过' : '存在差异，请查看对比表') : '等待仿真';
    $('comparison').replaceChildren();
    if (d) {
        const addRow = (cells, pass) => {
            const tr = document.createElement('tr');
            if (!pass)
                tr.className = 'mismatch';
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
                    r.name + ' / ' + si[r.name], fmt(r.cpu, 9), fmt(r.ref, 12),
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
        d ? '输入区\n' +
                dump(256,
                     [
                         'topology', 'bypass_ce', 'Vcc', 'Rb1', 'Rb2', 'Rc', 'Re', 'Rl', 'Rs',
                         'beta', 'Vbe', 'Vt', 'Va', 'nonce'
                     ],
                     d.raw_input) +
                '\n\n输出区\n' +
                dump(512, [ 'status', ...d.rows.map(r => r.name), 'magic', 'signature' ], d.raw_output)
          : '等待 CPU 执行';
}
$('preset').onchange = () => {
    if ($('preset').value !== 'custom')
        setPreset(+$('preset').value);
};
$('controls').addEventListener('input', e => {
    if (e.target.id === 'preset')
        return;
    $('preset').value = 'custom';
    if (e.target.id === 'early' && $('early').checked && !$('Va').valueAsNumber)
        $('Va').value = 100;
    invalidate();
});
$('form').onsubmit = async e => {
    e.preventDefault();
    if (busy)
        return;
    busy = true;
    result = null;
    lastTrace = null;
    $('backend').disabled = $('port').disabled = $('refreshPorts').disabled = true;
    $('failure').hidden = true;
    $('run').disabled = $('controls').disabled = true;
    $('run').textContent = '正在运行 XSim…';
    render();
    try {
        const response = await fetch('/api/run', {
            method : 'POST',
            headers : {'Content-Type' : 'application/json'},
            body : JSON.stringify({mode: $('backend').value, port: $('port').value, params: params()})
        });
        const data = await response.json();
        if (!response.ok) {
            lastTrace = data.uart;
            throw Error(data.error ?? response.statusText);
        }
        result = data;
    } catch (err) {
        $('failure').textContent = (hardware() ? '板卡执行失败\n' : '仿真失败\n') + err.message;
        $('failure').hidden = false;
    } finally {
        busy = false;
        $('backend').disabled = $('port').disabled = $('refreshPorts').disabled = false;
        $('run').disabled = $('controls').disabled = false;
        $('run').textContent = '▷ 在 RISC-V CPU 上运行仿真';
        render();
        if (!$('failure').hidden) {
            $('status').textContent = '执行失败';
            $('notice').textContent = '请查看下方错误日志。';
        }
    }
};
selectTopology(0);
