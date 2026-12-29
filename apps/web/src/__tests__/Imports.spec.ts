import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, ref } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import { ApiError } from '../lib/api'
import ImportView from '../modules/finance/backups/ImportView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import { workspaceManagerKey } from '../modules/finance/workspaces/manager'
import { useToastStore } from '../stores/toasts'
import type { BackupPreview } from '../lib/imports'

const mocks = vi.hoisted(() => ({
  request: vi.fn<(path: string, init: { method: string; body: string }) => Promise<unknown>>(),
}))
vi.mock('../lib/api', async (original) => ({
  ...(await original<typeof import('../lib/api')>()),
  apiRequest: mocks.request,
}))

const preview: BackupPreview = {
  previewId: 'preview',
  expiresAt: '2026-10-10T12:00:00Z',
  accounts: [
    {
      id: 'cash',
      name: 'Efectivo de ejemplo',
      currency: 'HNL',
      archived: false,
      includeInTotal: true,
      openingMinor: '10000',
      expectedMinor: '9000',
    },
  ],
  categories: [],
  warnings: ['Verifica los importes.'],
  movementCount: 1,
  samples: [
    {
      id: 'm1',
      kind: 'expense',
      accountId: 'cash',
      amountMinor: '-1250',
      occurredAt: '2024-03-05T18:00:00Z',
      note: 'Almuerzo',
    },
  ],
  existingWorkspaceId: null,
}

let wrapper: VueWrapper | undefined
let router: ReturnType<typeof createRouter>
const refresh = vi.fn<(preferred?: string) => Promise<void>>()
const spaces = [
  { id: 'ws', name: 'Personal', base_currency: 'HNL', role: 'owner' },
  { id: 'before', name: 'Mi copia', base_currency: 'HNL', role: 'owner' },
]
async function render(role = 'owner') {
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/dashboard/backups/import', name: 'backup-import', component: ImportView },
      { path: '/:all(.*)*', component: { template: '<div />' } },
    ],
  })
  await router.push('/dashboard/backups/import')
  wrapper = mount(
    { template: '<RouterView />' },
    {
      attachTo: document.body,
      global: {
        plugins: [router],
        provide: {
          [workspaceKey as symbol]: computed(() => ({ ...spaces[0]!, role })),
          [workspaceManagerKey as symbol]: {
            spaces: ref(spaces),
            active: ref('ws'),
            refresh,
            select: () => Promise.resolve(),
            busy: ref(false),
          },
        },
      },
    },
  )
  await flushPromises()
}
/** Un archivo distinto cada vez: lo ya revisado se recuerda entre pruebas. */
let stamp = 0
const backup = (name = 'sample.mmbackup', content: BlobPart = 'sample') =>
  new File([content], name, { lastModified: ++stamp })
/** Leer el archivo no es solo una promesa: hay que esperar a que termine. */
const settle = async () => {
  await vi.waitFor(() => {
    if (document.querySelector('[aria-busy="true"]')) throw new Error('Sigue trabajando')
  })
  await flushPromises()
}
async function pick(file: File) {
  const input = wrapper!.get<HTMLInputElement>('input[type="file"]').element
  Object.defineProperty(input, 'files', { value: [file], configurable: true })
  // En jsdom `value` no se puede vaciar con un archivo puesto a mano.
  Object.defineProperty(input, 'value', { value: '', writable: true, configurable: true })
  input.dispatchEvent(new Event('change', { bubbles: true }))
  await flushPromises()
  await new Promise((resolve) => setTimeout(resolve))
  await settle()
}
async function submit() {
  await wrapper!.get('form').trigger('submit')
  await settle()
}
const button = () => wrapper!.get('button[type="submit"]').text()
const calls = (action: string) =>
  mocks.request.mock.calls
    .filter(([path]) => path.endsWith(`/imports/${action}`))
    .map(([, init]) => JSON.parse(init.body))
let previews: (() => Promise<unknown>)[] = []
let confirms: (() => Promise<unknown>)[] = []
const answer = (value: unknown) => () => Promise.resolve(value)
const fail = (message: string, status: number) => () =>
  Promise.reject(new ApiError(message, status))

beforeEach(() => {
  setActivePinia(createPinia())
  vi.resetAllMocks()
  refresh.mockResolvedValue()
  previews = []
  confirms = []
  mocks.request.mockImplementation((path) =>
    path.endsWith('/preview')
      ? (previews.shift() ?? answer({ ...preview }))()
      : (confirms.shift() ?? answer({ workspaceId: 'imported' }))(),
  )
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Traer un respaldo', () => {
  it('reads the file as soon as it is chosen, and writes nothing yet', async () => {
    await render()
    expect(wrapper!.text()).toContain('Suelta aquí tu archivo')
    await pick(backup())
    expect(calls('preview')).toEqual([{ backupBase64: btoa('sample'), dateOffset: '-06:00' }])
    expect(calls('confirm')).toEqual([])
    for (const text of ['1 cuenta', 'Efectivo de ejemplo', 'L 90.00', 'Almuerzo'])
      expect(wrapper!.text()).toContain(text)
    // Los avisos de otra app van a la vista.
    expect(wrapper!.get('.is-warning').attributes('open')).toBeDefined()
    expect(wrapper!.get<HTMLInputElement>('#import-name').element.value).toBe('Money Manager')
  })

  it('takes a dropped file', async () => {
    await render()
    const drop = new Event('drop', { bubbles: true, cancelable: true })
    Object.defineProperty(drop, 'dataTransfer', { value: { files: [backup('soltado.mmbackup')] } })
    wrapper!.get('.dropzone').element.dispatchEvent(drop)
    await vi.waitFor(() => expect(wrapper!.text()).toContain('soltado.mmbackup'))
    await settle()
  })

  it('rejects a wrong extension or an oversized file right away', async () => {
    await render()
    await pick(backup('foto.png'))
    expect(wrapper!.get('[role="alert"]').text()).toContain('hasta 8 MB')
    await pick(backup('grande.mmbackup', new Uint8Array(8 * 1024 * 1024 + 1)))
    expect(wrapper!.get('[role="alert"]').text()).toContain('hasta 8 MB')
    expect(mocks.request).not.toHaveBeenCalled()
  })

  it('keeps the dates of a Pisto file and suggests its name, marked as the backup', async () => {
    await render()
    await pick(backup('a.pisto.json', JSON.stringify({ workspace: { name: 'Personal' } })))
    expect(calls('preview')[0].dateOffset).toBe('+00:00')
    expect(wrapper!.find('[name="import-zone"]').exists()).toBe(false)
    expect(wrapper!.get<HTMLInputElement>('#import-name').element.value).toBe('Personal (respaldo)')
  })

  it('reads it again when the time zone changes, but not twice the same', async () => {
    await render()
    await pick(backup())
    const zone = (value: string) => wrapper!.get(`[name="import-zone"][value="${value}"]`)
    await zone('+00:00').setValue()
    await new Promise((resolve) => setTimeout(resolve))
    await settle()
    await zone('-06:00').setValue()
    await settle()
    expect(calls('preview').map((body) => body.dateOffset)).toEqual(['-06:00', '+00:00'])
  })

  it('creates the space with one click and opens it', async () => {
    await render()
    await pick(backup())
    await wrapper!.get('#import-name').setValue(' ')
    await submit()
    expect(wrapper!.get('[role="alert"]').text()).toContain('Escribe un nombre')
    await wrapper!.get('#import-name').setValue('Mi historial')
    await submit()
    expect(calls('confirm')).toEqual([
      { previewId: 'preview', name: 'Mi historial', confirm: true },
    ])
    expect(refresh).toHaveBeenCalledWith('imported')
    expect(router.currentRoute.value.fullPath).toBe('/dashboard?workspace=imported')
    expect(useToastStore().toasts.map((t) => t.message)).toContain('«Mi historial» ya está listo.')
  })

  it('offers to open the space when that backup was already brought', async () => {
    previews = [answer({ ...preview, existingWorkspaceId: 'before' })]
    await render()
    await pick(backup())
    expect(wrapper!.text()).toContain('Este respaldo ya lo trajiste')
    expect(button()).toBe('Abrir «Mi copia»')
    await submit()
    expect(calls('confirm')).toEqual([])
    expect(refresh).toHaveBeenCalledWith('before')
  })

  it('renews an expired review by itself', async () => {
    previews = [answer({ ...preview }), answer({ ...preview, previewId: 'second' })]
    confirms = [fail('Vista previa caducada. Vuelve a analizar.', 400)]
    await render()
    await pick(backup())
    await submit()
    expect(calls('confirm').map((body) => body.previewId)).toEqual(['preview', 'second'])
    expect(refresh).toHaveBeenCalledWith('imported')
  })

  it('locks the name when the answer never came, and finds the space on the next try', async () => {
    previews = [answer({ ...preview })]
    confirms = [fail('Sin respuesta', 0)]
    await render()
    await pick(backup())
    await submit()
    expect(wrapper!.get('[role="alert"]').text()).toContain('no se duplica nada')
    expect(wrapper!.get('#import-name').attributes('disabled')).toBeDefined()
    expect(button()).toBe('Intentar otra vez')
    await submit()
    expect(calls('confirm').map((body) => body.previewId)).toEqual(['preview', 'preview'])
    expect(refresh).toHaveBeenCalledWith('imported')
  })

  it('explains a file it cannot read, and lets you try again', async () => {
    previews = [fail('El archivo no es un respaldo válido.', 400)]
    await render()
    await pick(backup())
    expect(wrapper!.get('[role="alert"]').text()).toContain('no es un respaldo válido')
    expect(button()).toBe('Analizar otra vez')
    await submit()
    expect(button()).toBe('Crear espacio')
  })

  it('says when another one can be reviewed after two in a row', async () => {
    previews = [fail('Ya tienes dos vistas previas activas.', 400)]
    await render()
    await pick(backup())
    expect(wrapper!.get('[role="alert"]').text()).toMatch(/Podrás revisar otro (a las|en unos)/)
  })

  it('does not leave while the space is being created', async () => {
    let finish: (value: unknown) => void = () => {}
    confirms = [() => new Promise((resolve) => (finish = resolve))]
    await render()
    await pick(backup())
    await wrapper!.get('form').trigger('submit')
    await flushPromises()
    await router.push('/dashboard')
    expect(router.currentRoute.value.name).toBe('backup-import')
    finish({ workspaceId: 'imported' })
    await settle()
    expect(router.currentRoute.value.path).toBe('/dashboard')
  })

  it('tells viewers to go to a space of their own', async () => {
    await render('viewer')
    expect(wrapper!.find('form').exists()).toBe(false)
    expect(wrapper!.text()).toContain('cambia a un espacio tuyo')
  })
})
