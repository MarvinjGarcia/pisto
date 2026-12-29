// Isolated API/Supabase mock for the UX audit. Nothing leaves the machine:
// every request that is not the dev server is aborted unless it is mocked here.
export const ORIGIN = process.env.UX_WEB_URL ?? 'http://localhost:5173';
const WS = '00000000-0000-4000-8000-000000000010'
const uid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`

function mulberry32(a) {
  return () => {
    a |= 0
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function seed() {
  const rand = mulberry32(42)
  const between = (min, max) => Math.round((min + rand() * (max - min)) / 100) * 100
  const now = new Date()
  let n = 1000
  const categories = [
    ['Salario', 'income', 'briefcase-business', '#2f9e6b'],
    ['Freelance', 'income', 'banknote', '#0ea5a4'],
    ['Alimentación', 'expense', 'utensils', '#f97316'],
    ['Transporte', 'expense', 'car', '#3b82f6'],
    ['Hogar', 'expense', 'house', '#a16207'],
    ['Salud', 'expense', 'heart', '#e11d48'],
    ['Compras', 'expense', 'shopping-cart', '#8b5cf6'],
    ['Regalos', 'expense', 'gift', '#ec4899'],
  ].map(([name, kind, icon, color], i) => ({
    id: uid(100 + i), workspace_id: WS, name, kind, icon, color, archived_at: null,
  }))
  const cat = (name) => categories.find((c) => c.name === name)
  const accounts = [
    ['Efectivo', 'cash', 'HNL', 350000, { card_design: 'waves' }],
    ['Banco Atlántida', 'bank', 'HNL', 4200000, { card_design: 'topo', color: '#c62828' }],
    ['Tarjeta Visa', 'credit', 'HNL', 0, { card_design: 'rings' }],
    ['Ahorros USD', 'bank', 'USD', 120000, { card_design: 'gradient', color: '#1baf7a' }],
    ['Cooperativa Elga', 'cooperative', 'HNL', 1500000, { card_design: 'dots' }],
    ['Fondo de emergencia', 'other', 'HNL', 2500000, { card_design: 'grid', include_in_total: false }],
    ['Billetera vieja', 'cash', 'HNL', 12000, { archived_at: new Date(now.getFullYear(), now.getMonth() - 2, 3).toISOString() }],
  ].map(([name, kind, currency, opening, more], i) => ({
    id: uid(200 + i), workspace_id: WS, name, kind, currency, include_in_total: true, color: null, icon: null,
    card_design: null, balance_minor: '0', archived_at: null, ...more, _opening: opening,
  }))
  const acc = (name) => accounts.find((a) => a.name === name)
  const movements = []
  const add = (kind, date, category, note, entries) => {
    if (date > now) return
    movements.push({
      id: uid(n++), kind, category_id: category?.id ?? null, category_name: category?.name ?? null,
      occurred_at: date.toISOString(), note, deleted_at: null,
      entries: entries.map(([a, amt]) => ({
        account_id: a.id, account_name: a.name, currency: a.currency, amount_minor: String(amt),
      })),
    })
  }
  const first = new Date(now.getFullYear(), now.getMonth() - 5, 1, 8)
  for (const a of accounts)
    if (a._opening)
      add('opening_balance', first, null, 'Saldo inicial', [[a, a._opening]])
  const notes = {
    Alimentación: ['Supermercado', 'Almuerzo', 'Pulpería', 'Cena con amigos', 'Café'],
    Transporte: ['Combustible', 'Taxi', 'Bus', 'Estacionamiento'],
    Compras: ['Ropa', 'Electrónica', 'Hogar'],
    Salud: ['Farmacia', 'Consulta médica'],
    Regalos: ['Cumpleaños', 'Aniversario'],
  }
  for (let m = 5; m >= 0; m--) {
    const d = (day, hour = 12) => new Date(now.getFullYear(), now.getMonth() - m, day, hour)
    add('income', d(1, 9), cat('Salario'), 'Pago mensual', [[acc('Banco Atlántida'), 2800000]])
    if (m % 2 === 0)
      add('income', d(14, 15), cat('Freelance'), 'Proyecto web', [[acc('Banco Atlántida'), between(300000, 650000)]])
    add('expense', d(5, 10), cat('Hogar'), 'Alquiler', [[acc('Banco Atlántida'), -800000]])
    add('expense', d(12, 11), cat('Hogar'), 'Energía e internet', [[acc('Banco Atlántida'), -between(90000, 160000)]])
    for (let i = 0; i < 7; i++)
      add('expense', d(2 + Math.floor(rand() * 26), 13), cat('Alimentación'),
        notes['Alimentación'][Math.floor(rand() * 5)],
        [[rand() > 0.5 ? acc('Efectivo') : acc('Tarjeta Visa'), -between(18000, 95000)]])
    for (let i = 0; i < 5; i++)
      add('expense', d(2 + Math.floor(rand() * 26), 8), cat('Transporte'),
        notes.Transporte[Math.floor(rand() * 4)], [[acc('Efectivo'), -between(4000, 38000)]])
    add('expense', d(9, 17), cat('Salud'), notes.Salud[m % 2], [[acc('Tarjeta Visa'), -between(30000, 120000)]])
    if (m % 2 === 1) add('expense', d(21, 18), cat('Compras'), notes.Compras[m % 3], [[acc('Tarjeta Visa'), -between(150000, 420000)]])
    if (m === 2) add('expense', d(16, 19), cat('Regalos'), 'Cumpleaños', [[acc('Efectivo'), -45000]])
    add('transfer', d(20, 10), null, 'Pago de tarjeta', [[acc('Banco Atlántida'), -600000], [acc('Tarjeta Visa'), 600000]])
  }
  const recalc = () => {
    for (const a of accounts)
      a.balance_minor = movements.filter((t) => !t.deleted_at).flatMap((t) => t.entries)
        .filter((e) => e.account_id === a.id).reduce((s, e) => s + BigInt(e.amount_minor), 0n).toString()
  }
  recalc()
  for (const a of accounts) delete a._opening
  return { categories, accounts, movements, recalc, ...inbox(accounts, movements, now) }
}

/** Avisos del banco de muestra: listos, sin cuenta, sin categoría, repetidos, un ingreso y una transferencia. */
function inbox(accounts, movements, now) {
  const at = (days, hour, minute) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - days, hour, minute, 12).toISOString()
  const bank = accounts.find((a) => a.name === 'Banco Atlántida').id, visa = accounts.find((a) => a.name === 'Tarjeta Visa').id
  const last = [...movements].filter((m) => m.kind === 'expense').sort((a, b) => b.occurred_at.localeCompare(a.occurred_at))[0]
  const pending = [
    [0, 9, 12, 'bac', 'expense', 80000, 'HNL', 'Gasolina Puma', '7131', visa],
    [0, 8, 3, 'kash', 'expense', 18550, 'HNL', 'Café del parque', null, null],
    [1, 19, 40, 'bac', 'expense', 64215, 'HNL', 'Supermercado La Colonia', '7131', visa],
    [1, 13, 22, 'ficohsa', 'expense', 21900, 'HNL', 'ACME COMERCIAL 0042 TEGUCIGALPA', '4410', null],
    [1, 12, 5, 'ficohsa', 'expense', 35000, 'HNL', 'Farmacia Siman', '4410', null],
    [2, 10, 0, 'atlantida', 'income', 1250000, 'HNL', 'Transferencia recibida', '9982', bank],
    [2, 9, 30, 'atlantida', 'transfer', 300000, 'HNL', 'Transferencia entre cuentas', '9982', bank],
    [3, 16, 45, 'promerica', 'expense', 1599, 'USD', 'NETFLIX.COM', '2207', null],
  ].map(([days, hour, minute, provider, kind, amount, currency, description, instrument, account], i) => ({
    id: uid(900 + i), provider, kind, amount_minor: String(amount), currency, occurred_at: at(days, hour, minute), description,
    instrument, counterpart: null, reference: null, status: 'pending', received_at: at(days, hour, minute),
    suggested_account_id: account, duplicate: null, related_id: null,
  }))
  pending[2].duplicate = { id: last.id, note: last.note, occurred_at: last.occurred_at }
  const keys = [{ id: uid(950), hint: 'Ab12', created_at: at(20, 9, 0), last_used_at: at(0, 9, 14) }]
  return { pending, keys }
}

const pad2 = (n) => String(n).padStart(2, '0')
const isoDay = (d) => `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`
const parseDay = (value) => { const [y, m, d] = value.split('-').map(Number); return new Date(y, m - 1, d) }
const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n)
/** Inicio del tramo (día, semana que empieza en lunes o mes) que contiene `d`. */
function bucketStart(d, granularity) {
  if (granularity === 'month') return new Date(d.getFullYear(), d.getMonth(), 1)
  if (granularity === 'week') return addDays(d, -((d.getDay() + 6) % 7))
  return new Date(d.getFullYear(), d.getMonth(), d.getDate())
}
function bucketStarts(from, to, granularity) {
  const list = []
  for (let b = bucketStart(from, granularity); b <= to; b = granularity === 'month' ? new Date(b.getFullYear(), b.getMonth() + 1, 1) : addDays(b, granularity === 'week' ? 7 : 1)) list.push(b)
  return list
}

function report(data, from, to, accountId, currency, granularity) {
  const totals = {}, categories = {}, series = {}
  const buckets = bucketStarts(parseDay(from), parseDay(to), granularity)
  for (const t of data.movements) {
    if (t.deleted_at || !['income', 'expense'].includes(t.kind)) continue
    const day = isoDay(new Date(t.occurred_at))
    if (day < from || day > to) continue
    for (const e of t.entries) {
      if (accountId && e.account_id !== accountId) continue
      if (currency && e.currency !== currency) continue
      const abs = BigInt(e.amount_minor) < 0n ? -BigInt(e.amount_minor) : BigInt(e.amount_minor)
      const c = (totals[e.currency] ??= { income: 0n, expense: 0n, count: 0 })
      c[t.kind] += abs; c.count++
      const key0 = isoDay(bucketStart(new Date(t.occurred_at), granularity))
      const m = (series[`${key0}|${e.currency}`] ??= { period: key0, currency: e.currency, income: 0n, expense: 0n })
      m[t.kind] += abs
      const key = `${e.currency}|${t.kind}|${t.category_id}`
      const k = (categories[key] ??= { currency: e.currency, kind: t.kind, id: t.category_id, name: t.category_name ?? 'Sin categoría', amount: 0n, count: 0 })
      k.amount += abs; k.count++
    }
  }
  const rows = []
  for (const cur of Object.keys(totals))
    for (const b of buckets) {
      const m = series[`${isoDay(b)}|${cur}`] ?? { period: isoDay(b), currency: cur, income: 0n, expense: 0n }
      rows.push({ period: m.period, currency: cur, income: m.income.toString(), expense: m.expense.toString(), net: (m.income - m.expense).toString() })
    }
  return {
    totals: Object.entries(totals).map(([cur, v]) => ({ currency: cur, income: v.income.toString(), expense: v.expense.toString(), net: (v.income - v.expense).toString(), count: v.count })),
    series: rows,
    categories: Object.values(categories).map((k) => ({ ...k, amount: k.amount.toString() })),
  }
}

function statistics(data, q) {
  const from = q.get('from'), to = q.get('to'), accountId = q.get('accountId'), currency = q.get('currency')
  const granularity = q.get('granularity') ?? 'month'
  const current = report(data, from, to, accountId, currency, granularity)
  const out = { timezone: 'America/Tegucigalpa', from, to, granularity, ...current, previous: null }
  if (q.get('compare') === 'previous') {
    const days = Math.round((parseDay(to) - parseDay(from)) / 86400000) + 1
    const pTo = isoDay(addDays(parseDay(from), -1)), pFrom = isoDay(addDays(parseDay(from), -days))
    const previous = report(data, pFrom, pTo, accountId, currency, granularity)
    out.previous = { from: pFrom, to: pTo, totals: previous.totals, categories: previous.categories }
  }
  return out
}

/** En qué se fue una categoría, según la nota de sus movimientos. */
function categoryNotes(data, q) {
  const notes = new Map(), zero = () => ({ amount: 0n, count: 0 }), unnamed = zero(), rest = zero(), total = zero()
  for (const t of data.movements) {
    const day = isoDay(new Date(t.occurred_at)), note = t.note.trim()
    if (t.deleted_at || t.kind !== q.get('kind') || t.category_id !== q.get('categoryId') || day < q.get('from') || day > q.get('to')) continue
    for (const e of t.entries) {
      if (e.currency !== q.get('currency') || (q.get('accountId') && e.account_id !== q.get('accountId'))) continue
      const abs = BigInt(e.amount_minor) < 0n ? -BigInt(e.amount_minor) : BigInt(e.amount_minor)
      const sum = note ? (notes.get(note) ?? notes.set(note, zero()).get(note)) : unnamed
      for (const s of [sum, total]) { s.amount += abs; s.count++ }
    }
  }
  const plain = ({ amount, count }) => ({ amount: amount.toString(), count })
  const all = [...notes].sort(([, a], [, b]) => (a.amount < b.amount ? 1 : -1)), limit = Number(q.get('limit') ?? 8)
  for (const [, s] of all.slice(limit)) { rest.amount += s.amount; rest.count += s.count }
  return { items: all.slice(0, limit).map(([note, s]) => ({ note, ...plain(s) })), unnamed: plain(unnamed), rest: plain(rest), total: plain(total) }
}

function balanceSeries(data, q) {
  const from = q.get('from'), to = q.get('to'), accountId = q.get('accountId'), currency = q.get('currency')
  const granularity = q.get('granularity') ?? 'day'
  const buckets = bucketStarts(parseDay(from), parseDay(to), granularity)
  const currencies = [...new Set(data.accounts.map((a) => a.currency))].filter((c) => !currency || c === currency)
  return {
    series: currencies.map((cur) => {
      const entries = data.movements.filter((t) => !t.deleted_at).flatMap((t) => t.entries.map((e) => ({ day: isoDay(new Date(t.occurred_at)), e })))
        .filter(({ e }) => e.currency === cur && (!accountId || e.account_id === accountId))
      const upTo = (day) => entries.filter((x) => x.day <= day).reduce((sum, x) => sum + BigInt(x.e.amount_minor), 0n)
      return {
        currency: cur,
        start: upTo(isoDay(addDays(parseDay(from), -1))).toString(),
        points: buckets.map((b) => {
          const next = granularity === 'month' ? new Date(b.getFullYear(), b.getMonth() + 1, 0) : addDays(b, granularity === 'week' ? 6 : 0)
          const end = isoDay(next > parseDay(to) ? parseDay(to) : next)
          return { period: isoDay(b), end, balance: upTo(end).toString() }
        }),
      }
    }),
  }
}

/** Lo que el servidor guardaría al registrar o corregir un movimiento. */
function record(data, body) {
  const find = (id) => data.accounts.find((a) => a.id === id)
  const entry = (a, amount) => ({ account_id: a.id, account_name: a.name, currency: a.currency, amount_minor: String(amount) })
  const category = data.categories.find((c) => c.id === body.categoryId), amount = BigInt(body.amountMinor)
  return {
    kind: body.kind, category_id: category?.id ?? null, category_name: category?.name ?? null, occurred_at: body.occurredAt, note: body.note,
    entries: body.kind === 'transfer' ? [entry(find(body.accountId), -amount), entry(find(body.destinationAccountId), amount)] : [entry(find(body.accountId), body.kind === 'income' ? amount : -amount)],
  }
}

/** Lo que descarga «Guardar respaldo» y lo que devuelve la revisión de un archivo. */
function backup(data) {
  return {
    format: 'pisto', version: 1, workspace: { name: 'Personal', baseCurrency: 'HNL' },
    accounts: data.accounts.map((a) => ({ id: a.id, name: a.name, currency: a.currency })),
    categories: data.categories.map((c) => ({ id: c.id, name: c.name, kind: c.kind })),
    movements: data.movements.map((m) => ({ id: m.id, kind: m.kind, categoryId: m.category_id, occurredAt: m.occurred_at, deletedAt: m.deleted_at, note: m.note, entries: m.entries.map((e) => ({ accountId: e.account_id, amountMinor: e.amount_minor, currency: e.currency })) })),
  }
}
function preview(data) {
  return {
    previewId: uid(800), expiresAt: new Date(Date.now() + 15 * 60_000).toISOString(), existingWorkspaceId: data.importedAlready ?? null,
    warnings: ['2 movimientos no tienen categoría: quedarán como «Sin categoría».'], movementCount: data.movements.length,
    accounts: data.accounts.map((a) => ({ id: a.id, name: a.name, currency: a.currency, includeInTotal: a.include_in_total, archived: !!a.archived_at, expectedMinor: a.balance_minor, openingMinor: '0' })),
    categories: data.categories.map((c) => ({ id: c.id, name: c.name, kind: c.kind, archived: !!c.archived_at })),
    samples: data.movements.slice(0, 5).map((m) => ({ id: m.id, kind: m.kind, accountId: m.entries[0].account_id, amountMinor: m.entries[0].amount_minor, occurredAt: m.occurred_at, note: m.note })),
  }
}

export async function install(context, log) {
  const data = seed()
  const user = { id: uid(1), email: 'demo@example.invalid', aud: 'authenticated', role: 'authenticated', created_at: new Date().toISOString(), app_metadata: { provider: 'email', providers: ['email'] }, user_metadata: {} }
  data.profile = { id: user.id, display_name: 'Marvin', timezone: 'America/Tegucigalpa' }
  data.spaces = [{ id: WS, name: 'Personal', base_currency: 'HNL', role: 'owner' }]
  const b64 = (v) => Buffer.from(JSON.stringify(v)).toString('base64url')
  const exp = Math.floor(Date.now() / 1000) + 3600
  const token = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64({ sub: user.id, exp, role: 'authenticated', aud: 'authenticated' })}.test`
  const cors = { 'access-control-allow-origin': ORIGIN, 'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET,POST,PATCH,OPTIONS' }

  // Catch-all first (lowest priority): anything not the dev server is blocked.
  await context.route('**/*', (route) => {
    const url = route.request().url()
    if (url.startsWith(ORIGIN) || url.startsWith('data:') || url.startsWith('blob:')) return route.continue()
    log.blocked.push(url)
    return route.abort()
  })
  await context.route('https://*.supabase.co/**', (route) => {
    const url = new URL(route.request().url())
    if (route.request().method() === 'OPTIONS') return route.fulfill({ status: 204, headers: cors })
    if (url.pathname.includes('/auth/v1/token')) return route.fulfill({ json: { access_token: token, refresh_token: 'x', token_type: 'bearer', expires_in: 3600, expires_at: exp, user }, headers: cors })
    if (url.pathname.includes('/auth/v1/user')) return route.fulfill({ json: user, headers: cors })
    if (url.pathname.includes('/auth/v1/logout')) return route.fulfill({ json: {}, headers: cors })
    return route.fulfill({ status: 404, json: { error: 'mock' }, headers: cors })
  })
  await context.route('**/api/v1/**', (route) => {
    const req = route.request(), url = new URL(req.url()), method = req.method()
    const reply = (json, status = 200) => route.fulfill({ json, status, headers: cors })
    if (method === 'OPTIONS') return route.fulfill({ status: 204, headers: cors })
    const p = url.pathname
    if (p.endsWith('/me')) return reply({ user, profile: data.profile, workspaces: data.spaces })
    const body = () => JSON.parse(req.postData() ?? '{}')
    // Perfil y espacios. Todos los espacios enseñan los mismos datos.
    if (p.endsWith('/me/settings')) return reply(Object.assign(data.profile, { display_name: body().displayName, timezone: body().timezone }))
    if (p.endsWith('/workspaces') && method === 'POST') {
      const { operationId, name, baseCurrency } = body()
      const space = { id: operationId, name, base_currency: baseCurrency, role: 'owner' }
      data.spaces.push(space)
      return reply(space, 201)
    }
    const space = /\/workspaces\/([^/]+)\/settings$/.exec(p)
    if (space) return reply(Object.assign(data.spaces.find((x) => x.id === space[1]), { name: body().name, base_currency: body().baseCurrency }))
    // Respaldos: exportar los datos de ejemplo, y revisar y traer un archivo cualquiera.
    if (p.endsWith('/imports/export')) return reply(backup(data))
    if (p.endsWith('/imports/preview')) return reply(preview(data), 201)
    if (p.endsWith('/imports/confirm')) {
      const created = { id: uid(900 + data.spaces.length), name: body().name, base_currency: 'HNL', role: 'owner' }
      data.spaces.push(created)
      return reply({ workspaceId: created.id, accounts: data.accounts.length, categories: data.categories.length, movements: data.movements.length }, 201)
    }
    // Cuentas y categorías: crear, editar y archivar.
    const kept = /\/(accounts|categories)\/([^/]+)(\/archive)?$/.exec(p)
    if (kept && method === 'PATCH') {
      const row = data[kept[1]].find((x) => x.id === kept[2])
      if (!row) return reply({ message: 'not found' }, 404)
      const { archived, includeInTotal, cardDesign, balanceMinor, expectedBalanceMinor, adjustmentOperationId, ...changes } = body()
      if (balanceMinor !== undefined && expectedBalanceMinor !== row.balance_minor) return reply({ message: 'El saldo cambió.' }, 409)
      if (kept[3]) row.archived_at = archived ? new Date().toISOString() : null
      else Object.assign(row, changes, includeInTotal === undefined ? {} : { include_in_total: includeInTotal }, cardDesign === undefined ? {} : { card_design: cardDesign })
      const diff = balanceMinor === undefined ? 0n : BigInt(balanceMinor) - BigInt(row.balance_minor)
      if (diff) data.movements.push({ id: adjustmentOperationId, deleted_at: null, kind: diff > 0n ? 'income' : 'expense', category_id: null, category_name: null, occurred_at: new Date().toISOString(), note: 'Ajuste de saldo', entries: [{ account_id: row.id, account_name: row.name, currency: row.currency, amount_minor: diff.toString() }] })
      if (kept[1] === 'accounts') data.recalc()
      return reply(row)
    }
    if (p.endsWith('/accounts') && method === 'POST') {
      const { operationId, includeInTotal, cardDesign, openingBalanceMinor, ...rest } = body()
      const created = { id: operationId, workspace_id: WS, archived_at: null, include_in_total: includeInTotal, card_design: cardDesign ?? null, balance_minor: '0', ...rest }
      data.accounts.push(created)
      if (BigInt(openingBalanceMinor ?? 0)) data.movements.push({ id: `${operationId}-o`, deleted_at: null, kind: 'opening_balance', category_id: null, category_name: null, occurred_at: new Date().toISOString(), note: '', entries: [{ account_id: created.id, account_name: created.name, currency: created.currency, amount_minor: openingBalanceMinor }] })
      data.recalc()
      return reply(created, 201)
    }
    if (p.endsWith('/accounts')) return reply(data.accounts)
    if (p.endsWith('/categories') && method === 'POST') {
      const { operationId, ...body } = JSON.parse(req.postData() ?? '{}')
      const created = { id: operationId, archived_at: null, ...body }
      data.categories.push(created)
      return reply(created, 201)
    }
    if (p.endsWith('/categories')) return reply(data.categories)
    if (p.endsWith('/pending-movements')) return reply({ items: data.pending.filter((n) => n.status === 'pending') })
    const noticed = /\/pending-movements\/([^/]+)\/(confirm|discard|restore)$/.exec(p)
    if (noticed && method === 'POST') {
      const n = data.pending.find((x) => x.id === noticed[1])
      if (!n) return reply({ message: 'not found' }, 404)
      n.status = { confirm: 'confirmed', discard: 'discarded', restore: 'pending' }[noticed[2]]
      if (noticed[2] !== 'confirm') return reply({ id: n.id, status: n.status }, 201)
      const created = { id: n.id, deleted_at: null, ...record(data, JSON.parse(req.postData() ?? '{}')) }
      data.movements.push(created)
      data.recalc()
      return reply(created, 201)
    }
    if (p.endsWith('/notice-keys') && method === 'POST') {
      const key = `pisto_nk_${'x7Qm2'.repeat(8)}k${data.keys.length}Zp`
      data.keys.push({ id: uid(960 + data.keys.length), hint: key.slice(-4), created_at: new Date().toISOString(), last_used_at: null })
      return reply({ id: data.keys.at(-1).id, key, hint: key.slice(-4) }, 201)
    }
    if (p.endsWith('/notice-keys')) return reply({ items: data.keys })
    const revoked = /\/notice-keys\/([^/]+)\/revoke$/.exec(p)
    if (revoked) { data.keys = data.keys.filter((k) => k.id !== revoked[1]); return reply({ id: revoked[1], revoked: true }, 201) }
    if (p.endsWith('/statistics/category-notes')) return reply(categoryNotes(data, url.searchParams))
    if (p.endsWith('/statistics')) return reply(statistics(data, url.searchParams))
    if (p.endsWith('/balance-series')) return reply(balanceSeries(data, url.searchParams))
    const idMatch = /\/transactions\/([^/]+)\/(cancel|restore|revisions)$/.exec(p)
    if (idMatch && method === 'POST') {
      const t = data.movements.find((m) => m.id === idMatch[1])
      if (!t) return reply({ message: 'not found' }, 404)
      t.deleted_at = idMatch[2] === 'cancel' ? new Date().toISOString() : null
      data.recalc()
      return reply(t, 201)
    }
    if (idMatch && method === 'GET') return reply([])
    if (/\/transactions$/.test(p) && method === 'POST') {
      const body = JSON.parse(req.postData() ?? '{}')
      const created = { id: body.operationId, deleted_at: null, ...record(data, body) }
      data.movements.push(created)
      data.recalc()
      return reply(created, 201)
    }
    const edited = /\/transactions\/([^/]+)$/.exec(p)
    if (edited && method === 'PATCH') {
      const t = data.movements.find((m) => m.id === edited[1])
      if (!t) return reply({ message: 'not found' }, 404)
      Object.assign(t, record(data, JSON.parse(req.postData() ?? '{}')))
      data.recalc()
      return reply(t)
    }
    if (p.endsWith('/transactions/note-suggestions')) {
      const q = url.searchParams, uses = new Map()
      for (const t of data.movements)
        if (!t.deleted_at && t.kind === q.get('kind') && t.note && (t.category_id ?? '') === (q.get('categoryId') ?? '')) uses.set(t.note, (uses.get(t.note) ?? 0) + 1)
      return reply({ items: [...uses].sort((a, b) => b[1] - a[1]).slice(0, 6).map(([note, n]) => ({ note, uses: n, last_used_at: new Date().toISOString() })) })
    }
    if (p.includes('/transactions') && method === 'GET') {
      const q = url.searchParams
      const fold = (x) => String(x ?? '').toLowerCase().normalize('NFD').replace(/\p{M}/gu, '')
      const needle = fold(q.get('q') ?? '')
      const matches = (t) => !needle || [t.note, t.category_name, ...t.entries.map((e) => e.account_name)].some((x) => fold(x).includes(needle))
      const all = data.movements.filter((t) => matches(t) && (q.get('includeCancelled') === 'true' || !t.deleted_at) && (!q.get('kind') || t.kind === q.get('kind')) && (!q.get('accountId') || t.entries.some((e) => e.account_id === q.get('accountId'))) && (!q.get('categoryId') || t.category_id === q.get('categoryId')) && (!q.get('from') || t.occurred_at >= new Date(q.get('from')).toISOString()) && (!q.get('to') || t.occurred_at < new Date(q.get('to')).toISOString()))
        .sort((a, b) => new Date(b.occurred_at) - new Date(a.occurred_at))
      const totals = {}
      for (const t of all) if (!t.deleted_at && ['income', 'expense'].includes(t.kind)) for (const e of t.entries) { totals[e.currency] ??= { income: 0n, expense: 0n }; totals[e.currency][t.kind] += BigInt(e.amount_minor) < 0n ? -BigInt(e.amount_minor) : BigInt(e.amount_minor) }
      const summary = Object.entries(totals).map(([currency, v]) => ({ currency, income_minor: v.income.toString(), expense_minor: v.expense.toString() }))
      const offset = Number(q.get('offset') ?? 0), limit = Number(q.get('limit') ?? 25)
      return reply({ items: all.slice(offset, offset + limit), total: all.length, summary, offset, limit })
    }
    log.unmocked.push(`${method} ${p}`)
    return reply({ error: 'Unsupported audit mock route' }, 404)
  })
  return data
}

