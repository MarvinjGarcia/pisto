import { describe, it, expect, vi, beforeEach } from 'vitest'
import { computed } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import ImportsView from '../modules/finance/imports/ImportsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import type { BackupPreview, ImportResult } from '../lib/imports'
const mocks = vi.hoisted(() => ({
  previewBackup:
    vi.fn<
      (ws: string, base64: string, offset: string, signal?: AbortSignal) => Promise<BackupPreview>
    >(),
  confirmBackup:
    vi.fn<(ws: string, id: string, name: string, signal?: AbortSignal) => Promise<ImportResult>>(),
  fileBase64: vi.fn<(file: File) => Promise<string>>(),
}))
vi.mock('../lib/imports', () => mocks)
const preview: BackupPreview = {
  previewId: 'preview',
  expiresAt: '2026-10-10T12:00:00Z',
  accounts: [
    {
      id: 'cash',
      name: 'Synthetic cash',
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
  samples: [],
  existingWorkspaceId: null,
}
function render(role = 'owner') {
  return mount(ImportsView, {
    global: {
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
}
describe('backup import module', () => {
  beforeEach(() => {
    vi.resetAllMocks()
    mocks.fileBase64.mockResolvedValue('synthetic-base64')
    mocks.previewBackup.mockResolvedValue(preview)
    mocks.confirmBackup.mockResolvedValue({
      workspaceId: 'imported',
      accounts: 1,
      categories: 0,
      movements: 1,
    })
  })
  it('requires preview review and explicit confirmation before writing', async () => {
    const wrapper = render()
    const input = wrapper.get('input[type="file"]')
    Object.defineProperty(input.element, 'files', {
      value: [new File(['synthetic'], 'sample.mmbackup')],
    })
    await input.trigger('change')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(mocks.confirmBackup).not.toHaveBeenCalled()
    expect(wrapper.text()).toContain('90.00 HNL')
    wrapper.unmount()
  })
  it('keeps import retry on the same preview and does not overwrite existing spaces', async () => {
    const wrapper = render(),
      input = wrapper.get('input[type="file"]')
    Object.defineProperty(input.element, 'files', {
      value: [new File(['synthetic'], 'sample.mmbackup')],
    })
    await input.trigger('change')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    const confirmation = wrapper.findAll('form')[1]!
    await confirmation.get('input[type="checkbox"]').setValue(true)
    const confirm = vi.spyOn(window, 'confirm').mockReturnValue(false)
    await confirmation.trigger('submit')
    expect(mocks.confirmBackup).not.toHaveBeenCalled()
    confirm.mockReturnValue(true)
    await confirmation.trigger('submit')
    await flushPromises()
    expect(mocks.confirmBackup).toHaveBeenCalledWith(
      'ws',
      'preview',
      'Respaldo personal',
      expect.any(AbortSignal),
    )
    expect(wrapper.get('a').attributes('href')).toBe('/dashboard?workspace=imported')
    confirm.mockRestore()
    wrapper.unmount()
  })
  it('provides read-only guidance for viewer roles', () => {
    const wrapper = render('viewer')
    expect(wrapper.find('input[type="file"]').exists()).toBe(false)
    expect(wrapper.text()).toContain('No puedes importar')
    wrapper.unmount()
  })
})
