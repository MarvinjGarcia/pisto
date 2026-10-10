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
    ['Efectivo', 'cash', 'HNL', 350000],
    ['Banco Atlántida', 'bank', 'HNL', 4200000],
    ['Tarjeta Visa', 'credit', 'HNL', 0],
    ['Ahorros USD', 'bank', 'USD', 120000],
  ].map(([name, kind, currency, opening], i) => ({
    id: uid(200 + i), workspace_id: WS, name, kind, currency, include_in_total: true,
    balance_minor: '0', archived_at: null, _opening: opening,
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
  return { categories, accounts: accounts.map(({ _opening, ...rest }) => rest), movements, recalc }
}

function statistics(data, q) {
  const from = q.get('from'), to = q.get('to'), accountId = q.get('accountId'), currency = q.get('currency')
  const inRange = (t) => {
    const day = new Date(t.occurred_at)
    const iso = `${day.getFullYear()}-${String(day.getMonth() + 1).padStart(2, '0')}-${String(day.getDate()).padStart(2, '0')}`
    return (!from || iso >= from) && (!to || iso <= to)
  }
  const totals = {}, monthly = {}, categories = {}
  for (const t of data.movements) {
    if (t.deleted_at || !['income', 'expense'].includes(t.kind) || !inRange(t)) continue
    for (const e of t.entries) {
      if (accountId && e.account_id !== accountId) continue
      if (currency && e.currency !== currency) continue
      const abs = BigInt(e.amount_minor) < 0n ? -BigInt(e.amount_minor) : BigInt(e.amount_minor)
      const c = (totals[e.currency] ??= { income: 0n, expense: 0n, count: 0 })
      c[t.kind] += abs; c.count++
      const d = new Date(t.occurred_at)
      const month = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`
      const m = (monthly[`${month}|${e.currency}`] ??= { month, currency: e.currency, income: 0n, expense: 0n })
      m[t.kind] += abs
      const key = `${e.currency}|${t.kind}|${t.category_id}`
      const k = (categories[key] ??= { currency: e.currency, kind: t.kind, id: t.category_id, name: t.category_name ?? 'Sin categoría', amount: 0n, count: 0 })
      k.amount += abs; k.count++
    }
  }
  return {
    timezone: 'America/Tegucigalpa', from, to,
    totals: Object.entries(totals).map(([cur, v]) => ({ currency: cur, income: v.income.toString(), expense: v.expense.toString(), net: (v.income - v.expense).toString(), count: v.count })),
    monthly: Object.values(monthly).sort((a, b) => a.month.localeCompare(b.month)).map((m) => ({ ...m, income: m.income.toString(), expense: m.expense.toString(), net: (m.income - m.expense).toString() })),
    categories: Object.values(categories).map((k) => ({ ...k, amount: k.amount.toString() })),
  }
}

export async function install(context, log) {
  const data = seed()
  const user = { id: uid(1), email: 'demo@example.invalid', aud: 'authenticated', role: 'authenticated', created_at: new Date().toISOString(), app_metadata: { provider: 'email', providers: ['email'] }, user_metadata: {} }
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
    if (p.endsWith('/me')) return reply({ user, profile: { id: user.id, display_name: 'Marvin', timezone: 'America/Tegucigalpa' }, workspaces: [{ id: WS, name: 'Personal', base_currency: 'HNL', role: 'owner' }] })
    if (p.endsWith('/accounts')) return reply(data.accounts)
    if (p.endsWith('/categories')) return reply(data.categories)
    if (p.endsWith('/statistics')) return reply(statistics(data, url.searchParams))
    if (p.includes('/transactions') && method === 'GET') {
      const q = url.searchParams
      const all = data.movements.filter((t) => (q.get('includeCancelled') === 'true' || !t.deleted_at) && (!q.get('kind') || t.kind === q.get('kind')) && (!q.get('accountId') || t.entries.some((e) => e.account_id === q.get('accountId'))) && (!q.get('categoryId') || t.category_id === q.get('categoryId')))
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

