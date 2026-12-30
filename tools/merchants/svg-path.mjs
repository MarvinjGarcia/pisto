// Lee el trazo de un SVG (cualquier comando, absoluto o relativo) y lo deja en comandos
// absolutos M, L, C y Z: lo único que tiene que saber dibujar la app móvil.

/** Los números de un trazo, uno a uno: en los arcos las dos banderas van pegadas («00.147»). */
function reader(d) {
  let i = 0;
  const skip = () => {
    while (i < d.length && /[\s,]/.test(d[i])) i++;
  };
  return {
    command() {
      skip();
      return /[a-zA-Z]/.test(d[i] ?? '') ? d[i++] : null;
    },
    more() {
      skip();
      return i < d.length && !/[a-zA-Z]/.test(d[i]);
    },
    done() {
      skip();
      return i >= d.length;
    },
    number() {
      skip();
      const match = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?/i.exec(d.slice(i));
      if (!match) throw new Error(`Se esperaba un número en «${d.slice(i, i + 20)}».`);
      i += match[0].length;
      return Number(match[0]);
    },
    flag() {
      skip();
      if (d[i] !== '0' && d[i] !== '1') throw new Error(`Se esperaba 0 o 1 en «${d.slice(i, i + 20)}».`);
      return d[i++] === '1';
    },
  };
}

/** Un arco de elipse como curvas cúbicas (apéndice B.2.4 de la especificación de SVG). */
function arc(x1, y1, rx, ry, degrees, large, sweep, x2, y2) {
  if (x1 === x2 && y1 === y2) return [];
  if (!rx || !ry) return [[x1, y1, x2, y2, x2, y2]];
  [rx, ry] = [Math.abs(rx), Math.abs(ry)];
  const phi = (degrees * Math.PI) / 180;
  const [cos, sin] = [Math.cos(phi), Math.sin(phi)];
  const [hx, hy] = [(x1 - x2) / 2, (y1 - y2) / 2];
  const [px, py] = [cos * hx + sin * hy, -sin * hx + cos * hy];
  const grow = (px / rx) ** 2 + (py / ry) ** 2;
  if (grow > 1) [rx, ry] = [rx * Math.sqrt(grow), ry * Math.sqrt(grow)];
  const below = (rx * py) ** 2 + (ry * px) ** 2;
  const k = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, ((rx * ry) ** 2 - below) / below));
  const [qx, qy] = [(k * rx * py) / ry, (-k * ry * px) / rx];
  const [cx, cy] = [cos * qx - sin * qy + (x1 + x2) / 2, sin * qx + cos * qy + (y1 + y2) / 2];
  const start = Math.atan2((py - qy) / ry, (px - qx) / rx);
  let turn = Math.atan2((-py - qy) / ry, (-px - qx) / rx) - start;
  if (sweep && turn < 0) turn += 2 * Math.PI;
  if (!sweep && turn > 0) turn -= 2 * Math.PI;
  const pieces = Math.max(1, Math.ceil(Math.abs(turn) / (Math.PI / 2) - 1e-9));
  const step = turn / pieces;
  const t = (4 / 3) * Math.tan(step / 4);
  const at = (x, y) => [cx + cos * rx * x - sin * ry * y, cy + sin * rx * x + cos * ry * y];
  return Array.from({ length: pieces }, (_, n) => {
    const [a, b] = [start + n * step, start + (n + 1) * step];
    return [
      ...at(Math.cos(a) - t * Math.sin(a), Math.sin(a) + t * Math.cos(a)),
      ...at(Math.cos(b) + t * Math.sin(b), Math.sin(b) - t * Math.cos(b)),
      ...(n === pieces - 1 ? [x2, y2] : at(Math.cos(b), Math.sin(b))),
    ];
  });
}

/** `[comando, ...puntos]` con M, L, C y Z absolutos. */
export function absolutePath(d) {
  const read = reader(d);
  const out = [];
  let [x, y, startX, startY] = [0, 0, 0, 0];
  /** El último punto de control, para las curvas que lo reflejan (S y T). */
  let control = null;
  while (!read.done()) {
    const letter = read.command();
    if (!letter) throw new Error('El trazo no empieza por un comando.');
    let type = letter.toUpperCase();
    const relative = letter !== type;
    if (type === 'Z') {
      out.push(['Z']);
      [x, y, control] = [startX, startY, null];
      continue;
    }
    do {
      const [ox, oy] = relative ? [x, y] : [0, 0];
      const point = () => [read.number() + ox, read.number() + oy];
      const mirror = (kind) => (control?.kind === kind ? [2 * x - control.x, 2 * y - control.y] : [x, y]);
      let next = null;
      if (type === 'M') {
        [x, y] = [startX, startY] = point();
        out.push(['M', x, y]);
        type = 'L'; // los pares que siguen a un M son líneas
      } else if (type === 'L' || type === 'H' || type === 'V') {
        if (type === 'L') [x, y] = point();
        else if (type === 'H') x = read.number() + ox;
        else y = read.number() + oy;
        out.push(['L', x, y]);
      } else if (type === 'C' || type === 'S') {
        const a = type === 'C' ? point() : mirror('cubic');
        const b = point();
        [x, y] = point();
        out.push(['C', ...a, ...b, x, y]);
        next = { kind: 'cubic', x: b[0], y: b[1] };
      } else if (type === 'Q' || type === 'T') {
        const q = type === 'Q' ? point() : mirror('quadratic');
        const end = point();
        const third = (from, to) => from + (2 / 3) * (to - from);
        out.push(['C', third(x, q[0]), third(y, q[1]), third(end[0], q[0]), third(end[1], q[1]), ...end]);
        [x, y] = end;
        next = { kind: 'quadratic', x: q[0], y: q[1] };
      } else if (type === 'A') {
        const radii = [read.number(), read.number(), read.number(), read.flag(), read.flag()];
        const end = point();
        for (const curve of arc(x, y, ...radii, ...end)) out.push(['C', ...curve]);
        [x, y] = end;
      } else throw new Error(`Comando de trazo no admitido: ${letter}`);
      control = next;
    } while (read.more());
  }
  return out;
}

/** Recuadro exacto: los puntos de control de una curva pueden quedar fuera de ella. */
export function pathBounds(commands) {
  const seen = [[], []];
  let from = [0, 0];
  for (const [type, ...n] of commands) {
    if (type === 'Z') continue;
    const end = n.slice(-2);
    for (const axis of [0, 1]) {
      seen[axis].push(end[axis]);
      if (type !== 'C') continue;
      const [p0, p1, p2, p3] = [from[axis], n[axis], n[2 + axis], n[4 + axis]];
      const [a, b, c] = [-p0 + 3 * p1 - 3 * p2 + p3, 2 * (p0 - 2 * p1 + p2), p1 - p0];
      const root = Math.sqrt(b * b - 4 * a * c);
      for (const t of Math.abs(a) < 1e-9 ? [-c / b] : [(-b + root) / (2 * a), (-b - root) / (2 * a)]) {
        if (t > 0 && t < 1) seen[axis].push((1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3);
      }
    }
    from = end;
  }
  const [left, right, top, bottom] = [Math.min(...seen[0]), Math.max(...seen[0]), Math.min(...seen[1]), Math.max(...seen[1])];
  return { left, top, width: right - left, height: bottom - top };
}
