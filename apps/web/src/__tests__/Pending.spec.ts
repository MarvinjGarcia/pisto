import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed } from 'vue'
import type { Account } from '../lib/accounts'
import { ApiError } from '../lib/api'
import type { Category } from '../lib/categories'
import type { NoticeKey, PendingMovement } from '../lib/inbox'
import type { MovementChanges, MovementPage } from '../lib/transactions'
import PendingView from '../modules/finance/inbox/PendingView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { useConfirmStore } from '../stores/confirm'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

const mocks = vi.hoisted(() => ({
  listAccounts: vi.fn<() => Promise<Account[]>>(),
  listCategories: vi.fn<() => Promise<Category[]>>(),
  listMovements: vi.fn<() => Promise<MovementPage>>(),
  listPending: vi.fn<() => Promise<PendingMovement[]>>(),
  confirmPending: vi.fn<(ws: string, id: string, data: MovementChanges) => Promise<unknown>>(),
  discardPending: vi.fn<(ws: string, id: string) => Promise<unknown>>(),
  restorePending: vi.fn<(ws: string, id: string) => Promise<unknown>>(),
  listNoticeKeys: vi.fn<() => Promise<NoticeKey[]>>(),
  createNoticeKey: vi.fn<() => Promise<string>>(),
  revokeNoticeKey: vi.fn<(ws: string, id: string) => Promise<unknown>>(),
}))
vi.mock('../lib/accounts', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/accounts')>()),
  listAccounts: mocks.listAccounts,
}))
vi.mock('../lib/categories', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/categories')>()),
  listCategories: mocks.listCategories,
}))
vi.mock('../lib/transactions', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../lib/transactions')>()),
  listMovements: mocks.listMovements,
}))
vi.mock('../lib/inbox', async (importOriginal) => {
  const { listAccounts, listCategories, listMovements, ...inbox } = mocks
  void [listAccounts, listCategories, listMovements]
  return { ...(await importOriginal<typeof import('../lib/inbox')>()), ...inbox }
})

const notice = (id: string, changes: Partial<PendingMovement> = {}): PendingMovement => ({
  id,
  provider: 'bac',
  kind: 'expense',
  amount_minor: '80000',
  currency: 'HNL',
  occurred_at: new Date(2026, 11, 13, 10, 32, 3).toISOString(),
  description: 'Gasolina Puma',
  instrument: '1234',
  suggested_account_id: null,
  duplicate: null,
  related_id: null,
  ...changes,
})
const account = (id: string, currency = 'HNL'): Account => ({
  id,
  workspace_id: 'ws',
  name: id,
  kind: 'cash',
  currency,
  include_in_total: true,
  balance_minor: '0',
  archived_at: null,
})
const category = (id: string, name: string, kind: 'income' | 'expense' = 'expense'): Category => ({
  id,
  workspace_id: 'ws',
  name,
  kind,
  color: null,
  icon: null,
})

let wrapper: VueWrapper | undefined
let server: PendingMovement[]
const all = <T extends HTMLElement>(selector: string) => [
  ...document.body.querySelectorAll<T>(selector),
]
const rows = () => all('.pending-row')
const row = (text: string) => rows().find((r) => r.textContent!.includes(text))!
const button = (label: string) =>
  all<HTMLButtonElement>('button').find(
    (b) => b.textContent?.trim() === label || b.ariaLabel === label,
  )!
const press = async (element: HTMLElement) => {
  element.click()
  await flushPromises()
}
const editor = () => document.body.querySelector<HTMLElement>('.pending-editor')
const submit = () => editor()!.querySelector<HTMLButtonElement>('[type="submit"]')!
const pick = async (name: string, value: string) => {
  const input = all<HTMLInputElement>(`input[name="${name}"]`).find((i) => i.value === value)!
  input.click()
  input.dispatchEvent(new Event('change'))
  await flushPromises()
}
const lastToast = () => [...useToastStore().toasts].pop()
async function open(items: PendingMovement[], { wide = false, role = 'owner' } = {}) {
  server = items
  vi.stubGlobal('matchMedia', () => ({ matches: wide, addEventListener: () => {} }))
  wrapper = mount(PendingView, {
    attachTo: document.body,
    global: {
      stubs: { RouterLink: { template: '<a><slot /></a>' } },
      provide: {
        [workspaceKey as symbol]: computed(() => ({
          id: 'ws',
          name: 'Personal',
          base_currency: 'HNL',
          role,
        })),
      },
    },
  })
  await flushPromises()
}
const settle = async (id: string) => {
  server = server.filter((item) => item.id !== id)
  return {}
}

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'], now: new Date(2026, 11, 13, 18, 30) })
  setActivePinia(createPinia())
  vi.clearAllMocks()
  localStorage.clear()
  mocks.listAccounts.mockResolvedValue([account('bank'), account('cash'), account('usd', 'USD')])
  mocks.listCategories.mockResolvedValue([
    category('fuel', 'Gasolina'),
    category('food', 'Comida'),
    category('pay', 'Salario', 'income'),
  ])
  mocks.listMovements.mockResolvedValue({ items: [], total: 0, limit: 100, offset: 0, summary: [] })
  mocks.listPending.mockImplementation(async () => server)
  mocks.confirmPending.mockImplementation((_, id) => settle(id))
  mocks.discardPending.mockImplementation((_, id) => settle(id))
  mocks.restorePending.mockResolvedValue({})
  mocks.listNoticeKeys.mockResolvedValue([
    { id: 'k1', hint: 'Ab12', created_at: '2026-12-13T10:00:00Z', last_used_at: null },
  ])
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe('Por confirmar', () => {
  it('confirms the ready notices at once, leaving the doubtful ones', async () => {
    const at = new Date(2026, 11, 13, 9).toISOString()
    await open([
      notice('a', { suggested_account_id: 'bank' }),
      notice('b', {
        description: 'Super La Colonia',
        suggested_account_id: 'bank',
        duplicate: { id: 'm1', note: 'Súper', occurred_at: at },
      }),
    ])
    expect(row('Gasolina Puma').textContent).toContain('BAC ••1234 · Gasolina · sugerida')
    expect(row('La Colonia').textContent).toContain('¿Ya lo anotaste? Se parece a «Súper» del dom')
    const changed = useUiStore().dataVersion
    await press(button('Confirmar 1 listo'))
    expect(mocks.confirmPending.mock.calls).toEqual([
      [
        'ws',
        'a',
        {
          kind: 'expense',
          accountId: 'bank',
          categoryId: 'fuel',
          amountMinor: '80000',
          occurredAt: notice('a').occurred_at,
          note: 'Gasolina Puma',
        },
      ],
    ])
    expect(rows()).toHaveLength(1)
    expect(lastToast()?.message).toBe('1 movimiento guardado')
    expect(useUiStore().dataVersion).toBe(changed + 1)
    expect(button('Confirmar 1 listo')).toBeUndefined()
  })

  it('choosing the account once fills the same card everywhere', async () => {
    await open([
      notice('a', { description: 'ACME 77' }),
      notice('b', { description: 'Gasolina Shell', amount_minor: '30000' }),
      notice('c', { provider: 'ficohsa', instrument: '9999' }),
    ])
    expect(rows().filter((r) => r.textContent!.includes('Elige la cuenta'))).toHaveLength(3)
    await press(row('ACME 77'))
    expect(document.body.querySelector('.sheet-title')!.textContent).toBe('Aviso de BAC ••1234')
    // Solo las cuentas de la moneda del aviso.
    expect(all('.mini-name').map((n) => n.textContent)).toEqual(['bank', 'cash'])
    expect(submit().textContent!.trim()).toBe('Elige la cuenta')
    expect(submit().disabled).toBe(true)
    await pick('pending-account', 'cash')
    expect(submit().textContent!.trim()).toBe('Elige la categoría')
    await press(all('.tile').find((t) => t.textContent!.includes('Comida'))!)
    await press(submit())
    expect(mocks.confirmPending.mock.calls[0]![2]).toMatchObject({
      accountId: 'cash',
      categoryId: 'food',
    })
    expect(lastToast()?.message).toBe('Gasto de L 800.00 en cash')
    expect(rows().filter((r) => r.textContent!.includes('Elige la cuenta'))).toHaveLength(1)
    expect(button('Confirmar 1 listo')).toBeDefined()
    await vi.waitFor(() => expect(editor()).toBeNull())
  })

  it('keeps what was corrected, and saves it', async () => {
    await open([notice('a', { suggested_account_id: 'bank' })])
    await press(row('Gasolina Puma'))
    const amount = document.body.querySelector<HTMLInputElement>('#pending-amount')!
    expect(amount.value).toBe('800')
    amount.value = '1250.5'
    amount.dispatchEvent(new Event('input'))
    await flushPromises()
    expect(row('Gasolina Puma').textContent).toContain('−L 1,250.50')
    await press(button('Cerrar'))
    await press(row('Gasolina Puma'))
    await pick('pending-kind', 'income')
    expect(submit().textContent!.trim()).toBe('Elige la categoría')
    await press(all('.tile').find((t) => t.textContent!.includes('Salario'))!)
    await press(submit())
    expect(mocks.confirmPending.mock.calls[0]![2]).toMatchObject({
      kind: 'income',
      categoryId: 'pay',
      amountMinor: '125050',
    })
  })

  it('discarding can be undone', async () => {
    await open([notice('a', { suggested_account_id: 'bank' }), notice('b')])
    await press(row('Gasolina Puma'))
    await press(button('Descartar'))
    expect(mocks.discardPending).toHaveBeenCalledWith('ws', 'a')
    expect(rows()).toHaveLength(1)
    expect(lastToast()).toMatchObject({
      message: 'Descartaste «Gasolina Puma».',
      actionLabel: 'Deshacer',
    })
    lastToast()!.onAction!()
    await flushPromises()
    expect(mocks.restorePending).toHaveBeenCalledWith('ws', 'a')
    expect(rows()).toHaveLength(2)
  })

  it('beside the list, goes from one to the next', async () => {
    const ok = { suggested_account_id: 'bank' }
    await open(
      [
        notice('a', { ...ok, description: 'Gasolina uno' }),
        notice('b', { ...ok, description: 'Gasolina dos' }),
      ],
      { wide: true },
    )
    const shown = () =>
      document.body.querySelector<HTMLInputElement>('.pending-panel #pending-note')?.value
    expect(document.body.querySelector('.sheet')).toBeNull()
    expect(shown()).toBe('Gasolina uno')
    expect(
      row('Gasolina uno').ariaCurrent ?? row('Gasolina uno').getAttribute('aria-current'),
    ).toBe('true')
    await press(submit())
    expect(mocks.confirmPending).toHaveBeenCalledTimes(1)
    await vi.waitFor(() => expect(shown()).toBe('Gasolina dos'))
    await press(submit())
    expect(document.body.textContent).toContain('Nada por confirmar')
  })

  it('keeps the notice when the answer is doubtful, and says so', async () => {
    mocks.confirmPending.mockRejectedValueOnce(new ApiError('Sin conexión', 0))
    await open([notice('a', { suggested_account_id: 'bank' })], { wide: true })
    await press(submit())
    expect(editor()!.textContent).toContain('no se duplica')
    expect(rows()).toHaveLength(1)
    await press(submit())
    expect(mocks.confirmPending.mock.calls[1]).toEqual(mocks.confirmPending.mock.calls[0])
  })

  it('stops at the first failure of a batch, and says how far it got', async () => {
    const ok = { suggested_account_id: 'bank' }
    await open([notice('a', ok), notice('b', ok), notice('c', ok)])
    mocks.confirmPending
      .mockImplementationOnce((_, id) => settle(id))
      .mockRejectedValueOnce(new ApiError('No tienes permiso.', 403))
    await press(button('Confirmar 3 listos'))
    expect(mocks.confirmPending).toHaveBeenCalledTimes(2)
    expect(lastToast()?.message).toContain('Se guardaron 1 de 3.')
    expect(rows()).toHaveLength(2)
  })

  it('reports a failure to load, with a retry', async () => {
    mocks.listPending.mockRejectedValueOnce(new Error('x'))
    await open([notice('a')])
    expect(document.body.textContent).toContain('No pudimos cargar los avisos.')
    await press(button('Reintentar'))
    expect(rows()).toHaveLength(1)
  })

  it('does not let a viewer confirm', async () => {
    await open([notice('a')], { role: 'viewer' })
    expect(mocks.listPending).not.toHaveBeenCalled()
    expect(document.body.textContent).toContain('Aquí no puedes confirmar avisos')
    expect(button('Avisos del banco')).toBeUndefined()
  })
})

describe('Avisos del banco', () => {
  const writeText = vi.fn<(text: string) => Promise<void>>()
  beforeEach(() => {
    writeText.mockResolvedValue()
    vi.stubGlobal('navigator', { ...navigator, clipboard: { writeText } })
  })

  it('without a key invites to connect, and shows the new key only once', async () => {
    vi.stubGlobal('fetch', async () => new Response('function instalar() {}'))
    mocks.listNoticeKeys.mockResolvedValue([])
    mocks.createNoticeKey.mockResolvedValue('pisto_nk_xxxxAb12')
    await open([])
    await press(button('Conectar avisos'))
    await vi.waitFor(() => expect(button('Crear llave')).toBeDefined())
    mocks.listNoticeKeys.mockResolvedValue([
      { id: 'k1', hint: 'Ab12', created_at: '2026-12-13T10:00:00Z', last_used_at: null },
    ])
    await press(button('Crear llave'))
    expect(document.body.querySelector('.fresh-key code')!.textContent).toBe('pisto_nk_xxxxAb12')
    expect(document.body.querySelector('.key-list')!.textContent).toContain('aún sin avisos')
    await press(button('Copiar llave'))
    expect(writeText).toHaveBeenLastCalledWith('pisto_nk_xxxxAb12')
    await press(button('Copiar script'))
    expect(writeText).toHaveBeenLastCalledWith('function instalar() {}')

    await press(button('Desconectar la llave …Ab12'))
    expect(useConfirmStore().state?.title).toBe('¿Desconectar esta llave?')
    mocks.listNoticeKeys.mockResolvedValue([])
    useConfirmStore().answer(true)
    await flushPromises()
    expect(mocks.revokeNoticeKey).toHaveBeenCalledWith('ws', 'k1')
    expect(document.body.querySelector('.fresh-key')).toBeNull()
  })

  it('explains the limit of keys', async () => {
    vi.stubGlobal('fetch', async () => new Response('', { status: 404 }))
    mocks.createNoticeKey.mockRejectedValue(new ApiError('Revisa los datos', 400))
    await open([])
    await press(button('Avisos del banco'))
    await vi.waitFor(() => expect(button('Crear otra llave')).toBeDefined())
    expect(button('Copiar script')).toBeUndefined()
    await press(button('Crear otra llave'))
    expect(lastToast()?.message).toBe('Ya tienes 5 llaves. Desconecta una para crear otra.')
  })
})
