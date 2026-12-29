import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, RouterLinkStub, type VueWrapper } from '@vue/test-utils'
import { computed } from 'vue'
import { createMemoryHistory, createRouter } from 'vue-router'
import { saveLastBackup } from '../lib/lastBackup'
import BackupsView from '../modules/finance/backups/BackupsView.vue'
import { workspaceKey } from '../modules/finance/workspace'

const mocks = vi.hoisted(() => ({ exportBackup: vi.fn<() => Promise<unknown>>() }))
vi.mock('../lib/imports', async (original) => ({
  ...(await original<typeof import('../lib/imports')>()),
  ...mocks,
}))
const empty = { format: 'pisto', version: 1, accounts: [], categories: [], movements: [] }

let wrapper: VueWrapper | undefined
let files: string[] = []
function render(role = 'owner') {
  wrapper = mount(BackupsView, {
    global: {
      plugins: [
        createRouter({
          history: createMemoryHistory(),
          routes: [{ path: '/:all(.*)*', component: RouterLinkStub }],
        }),
      ],
      provide: {
        [workspaceKey as symbol]: computed(() => ({
          id: 'space',
          name: 'Personal',
          base_currency: 'HNL',
          role,
        })),
      },
    },
  })
}
const press = async (label: string) => {
  await wrapper!
    .findAll('button')
    .find((b) => b.text().includes(label))!
    .trigger('click')
  await flushPromises()
}

beforeEach(() => {
  localStorage.clear()
  files = []
  vi.stubGlobal(
    'URL',
    Object.assign(class extends URL {}, {
      createObjectURL: () => 'blob:backup',
      revokeObjectURL: () => {},
    }),
  )
  vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function (
    this: HTMLAnchorElement,
  ) {
    files.push(this.download)
  })
})
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  vi.clearAllMocks()
})

describe('Respaldos', () => {
  it('saves a backup and says from then on that the last one was today', async () => {
    mocks.exportBackup.mockResolvedValue(empty)
    render()
    expect(wrapper!.get('h2').text()).toBe('Aún no has guardado ninguno')
    await press('Guardar respaldo')
    expect(mocks.exportBackup).toHaveBeenCalledWith('space', expect.any(AbortSignal))
    expect(files[0]).toMatch(/^pisto-\d{4}-\d\d-\d\d-\d{4}\.pisto\.json$/)
    expect(wrapper!.get('h2').text()).toBe('Tu último respaldo: hoy')
    expect(wrapper!.get('[role="status"]').text()).toContain('Está en tus descargas')
  })

  it('warns when the last one is old', () => {
    saveLastBackup('space', new Date(Date.now() - 45 * 86_400_000))
    render()
    expect(wrapper!.get('.backup-status').classes()).toContain('is-old')
    expect(wrapper!.get('h2').text()).toBe('Tu último respaldo: hace 45 días')
  })

  it('exports the spreadsheet, which does not count as a backup', async () => {
    mocks.exportBackup.mockResolvedValue(empty)
    render()
    await press('Exportar a Excel')
    expect(files[0]).toMatch(/^pisto-movimientos-.*\.csv$/)
    expect(wrapper!.get('h2').text()).toBe('Aún no has guardado ninguno')
  })

  it('explains a failure or a wrong answer without announcing a download', async () => {
    mocks.exportBackup.mockRejectedValueOnce(new Error('No pudimos exportar'))
    render()
    await press('Guardar respaldo')
    expect(wrapper!.get('[role="alert"]').text()).toBe('No pudimos exportar')
    mocks.exportBackup.mockResolvedValueOnce({ format: 'otro' })
    await press('Guardar respaldo')
    expect(wrapper!.get('[role="alert"]').text()).toContain('respaldo válido')
    expect(files).toEqual([])
    expect(wrapper!.get('h2').text()).toBe('Aún no has guardado ninguno')
  })

  it('lets viewers save but not bring one', () => {
    render('viewer')
    expect(wrapper!.text()).toContain('Guardar respaldo')
    expect(wrapper!.text()).not.toContain('Traer un respaldo')
    wrapper!.unmount()
    render()
    expect(wrapper!.get('a.action-row').attributes('href')).toBe('/dashboard/backups/import')
  })
})
