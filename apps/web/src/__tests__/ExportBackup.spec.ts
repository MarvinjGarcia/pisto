import { afterEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount } from '@vue/test-utils'
import { computed } from 'vue'
import ExportBackupView from '../modules/finance/backups/ExportBackupView.vue'
import { workspaceKey } from '../modules/finance/workspace'

const mocks = vi.hoisted(() => ({ exportBackup: vi.fn<() => Promise<Record<string, unknown>>>() }))
vi.mock('../lib/imports', () => mocks)

afterEach(() => {
  vi.restoreAllMocks()
  vi.unstubAllGlobals()
  vi.clearAllMocks()
})

describe('Exportar respaldo web', () => {
  function render() {
    return mount(ExportBackupView, {
      global: {
        provide: {
          [workspaceKey as symbol]: computed(() => ({
            id: 'space',
            name: 'Personal',
            base_currency: 'HNL',
            role: 'viewer',
          })),
        },
      },
    })
  }

  it('descarga el espacio activo incluso con permiso de lectura', async () => {
    mocks.exportBackup.mockResolvedValue({ format: 'pisto', version: 1 })
    const create = vi.fn<() => string>(() => 'blob:backup')
    vi.stubGlobal('URL', { createObjectURL: create, revokeObjectURL: vi.fn<() => void>() })
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {})
    const wrapper = render()
    await wrapper.get('button').trigger('click')
    await flushPromises()
    expect(mocks.exportBackup).toHaveBeenCalledWith('space', expect.any(AbortSignal))
    expect(create).toHaveBeenCalledWith(expect.any(Blob))
    expect(click).toHaveBeenCalledOnce()
    expect(wrapper.get('[role="status"]').text()).toContain('Descarga iniciada')
    wrapper.unmount()
  })

  it('muestra el error y permite reintentar sin anunciar una descarga', async () => {
    mocks.exportBackup.mockRejectedValue(new Error('No pudimos exportar'))
    const wrapper = render()
    await wrapper.get('button').trigger('click')
    await flushPromises()
    expect(wrapper.get('[role="alert"]').text()).toBe('No pudimos exportar')
    expect(wrapper.find('[role="status"]').exists()).toBe(false)
    expect(wrapper.get('button').attributes('disabled')).toBeUndefined()
    wrapper.unmount()
  })
})
