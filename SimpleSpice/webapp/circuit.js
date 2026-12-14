// Draw the actual DC network, including coupling capacitors and topology-specific bypasses.
export function drawCircuit(svg, p, point) {
    const ink = '#1e293b', blue = '#2563eb', accent = '#c2410c';
    let shapes = '';
    function path(d, color = ink, width = 2.2) {
        shapes += '<path d="' + d + '" fill="none" stroke="' + color + '" stroke-width="' + width +
                  '" stroke-linecap="round" stroke-linejoin="round"/>';
    }
    function label(x, y, s, color = ink, size = 13, anchor = 'start') {
        shapes += '<text x="' + x + '" y="' + y + '" fill="' + color +
                  '" font-family="Consolas, Microsoft YaHei, monospace" font-size="' + size +
                  '" text-anchor="' + anchor + '">' + s + '</text>';
    }
    function dot(x, y) {
        shapes += '<circle cx="' + x + '" cy="' + y + '" r="3.4" fill="' + ink + '"/>';
    }
    function ground(x, y) { path('M' + (x - 9) + ' ' + y + 'h18m-15 4h12m-9 4h6'); }
    function value(v) {
        if (typeof v !== 'number' || !Number.isFinite(v)) return '—';
        if (v === 0) return '0';
        const abs = Math.abs(v);
        if (abs >= 1e5 || abs < 1e-3) return v.toExponential(2);
        return String(+v.toPrecision(4));
    }
    function ohms(v) {
        if (typeof v !== 'number' || !Number.isFinite(v) || v < 0) return '—';
        if (v === 0) return '0 Ω';
        if (v >= 1e6) return value(v / 1e6) + ' MΩ';
        if (v >= 1e3) return value(v / 1e3) + ' kΩ';
        return value(v) + ' Ω';
    }
    function amps(v) {
        if (typeof v !== 'number' || !Number.isFinite(v)) return '—';
        const abs = Math.abs(v);
        if (abs === 0) return '0 A';
        if (abs < 1e-6) return value(v * 1e9) + ' nA';
        if (abs < 1e-3) return value(v * 1e6) + ' µA';
        if (abs < 1) return value(v * 1e3) + ' mA';
        return value(v) + ' A';
    }
    function resistor(x, y, k, side = 1) {
        path('M' + x + ' ' + (y - 25) + ' l-6 4 12 7 -12 7 12 7 -12 7 12 7 -6 4 v7');
        const tx = x + side * 14, anchor = side === 1 ? 'start' : 'end';
        label(tx, y - 2, k, ink, 15, anchor);
        label(tx, y + 15, ohms(p[k]), '#475569', 12, anchor);
    }
    function capacitor(x, y, vertical = false) {
        if (vertical)
            path('M' + (x - 10) + ' ' + (y - 3) + 'h20m-20 6h20');
        else
            path('M' + (x - 3) + ' ' + (y - 10) + 'v20m6 -20v20');
    }
    function generator(x, y) {
        shapes += '<circle cx="' + x + '" cy="' + y + '" r="13" fill="#eff6ff" stroke="' + blue +
                  '" stroke-width="2"/>';
        path('M' + (x - 9) + ' ' + y + 'q4 -11 9 0t9 0', blue, 1.7);
        path('M' + x + ' ' + (y + 13) + 'v12');
        ground(x, y + 25);
    }
    function horizontalRs(x, y) {
        path('M' + x + ' ' + y + ' l4 -5 5 10 5 -10 5 10 5 -10 5 10 4 -5', blue);
        label(x + 17, y - 15, 'Rs', blue, 13, 'middle');
        label(x + 17, y + 23, ohms(p.Rs), blue, 12, 'middle');
    }
    const cb = p.topology === 1, cc = p.topology === 2;
    path('M160 70V43H290V70');
    dot(228, 43);
    path('M228 43V27m-8 0h16');
    label(228, 18, 'Vcc  ' + value(p.Vcc) + ' V', ink, 14, 'middle');
    path('M160 70v12');
    resistor(160, 107, 'Rb1', -1);
    path('M160 132v161');
    resistor(160, 318, 'Rb2', -1);
    path('M160 343v48');
    ground(160, 391);
    path('M160 222h78');
    dot(160, 222);
    path('M238 197v51', ink, 3.8);
    path('M239 211l51 -43v-10M239 234l51 44v32');
    shapes += '<path d="M280 262l7 13 -14 -5z" fill="' + ink + '"/>';
    label(252, 227, 'NPN', '#475569', 12);
    if (p.Rc === 0 && cc)
        path('M290 70v88');
    else {
        path('M290 70v12');
        resistor(290, 107, 'Rc');
        path('M290 132v26');
    }
    path('M290 310v11');
    resistor(290, 346, 'Re', -1);
    path('M290 371v20');
    ground(290, 391);
    if (!cb) {
        path('M30 258v-36h25', blue);
        horizontalRs(55, 222);
        path('M88 222h25', blue);
        capacitor(116, 222);
        path('M119 222h41', blue);
        generator(30, 271);
        label(15, 315, 'vs', blue);
        label(133, 210, 'vi', blue);
    } else {
        path('M160 222H97v25');
        capacitor(97, 250, true);
        path('M97 253v19');
        ground(97, 272);
        label(80, 251, 'Cb', '#475569', 12, 'end');
        path('M290 304h92', blue);
        capacitor(385, 304);
        path('M388 304h32', blue);
        horizontalRs(420, 304);
        path('M453 304h62v32', blue);
        generator(515, 349);
        label(492, 351, 'vs', blue, 13, 'end');
        label(365, 293, 'vi', blue);
        dot(290, 304);
    }
    const oy = cc ? 300 : 158, loadX = 453;
    dot(290, oy);
    path('M290 ' + oy + 'H375');
    capacitor(378, oy);
    path('M381 ' + oy + 'H491', blue);
    label(498, oy + 4, 'vo', blue, 15);
    dot(loadX, oy);
    path('M453 ' + oy + 'v14');
    resistor(loadX, oy + 39, 'Rl');
    path('M453 ' + (oy + 64) + 'v17');
    ground(loadX, oy + 81);
    if (p.topology === 0 && p.bypass_ce) {
        path('M290 302h70v37');
        dot(290, 302);
        capacitor(360, 342, true);
        path('M360 345v46');
        ground(360, 391);
        label(376, 347, 'Ce', '#475569');
    }
    if (cc && p.Rc > 0) {
        dot(290, 158);
        path('M290 158h111v25');
        capacitor(401, 186, true);
        path('M401 189v18');
        ground(401, 207);
        label(421, 191, 'Cc', '#475569');
    }
    if (point) {
        const volts = k => value(point[k]) + ' V';
        label(170, 200, 'B ' + volts('Vb'), accent, 12);
        label(166, 247, 'Ib ' + amps(point.Ib), accent, 12);
        label(303, 146, 'C ' + volts('Vc'), accent, 12);
        label(302, 180, 'Ic ' + amps(point.Ic), accent, 12);
        label(302, 282, 'E ' + volts('Ve'), accent, 12);
    }
    svg.innerHTML = shapes;
}
