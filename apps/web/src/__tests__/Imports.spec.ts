import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { computed, defineComponent, h } from 'vue'
import ImportsView from '../modules/finance/imports/ImportsView.vue'
import { workspaceKey } from '../modules/finance/workspace'
import ConfirmDialog from '../components/ui/ConfirmDialog.vue'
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
function render(role = 'owner') {
  wrapper = mount(defineComponent({ setup: () => () => [h(ImportsView), h(ConfirmDialog)] }), {
    attachTo: document.body,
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
  return wrapper
}
const body = () => document.body
const text = () => body().textContent ?? ''
async function pick(file: File) {
  const input = body().querySelector<HTMLInputElement>('input[type="file"]')!
  Object.defineProperty(input, 'files', { value: [file], configurable: true })
  input.dispatchEvent(new Event('change', { bubbles: true }))
  await flushPromises()
}
const backup = (name = 'sample.mmbackup', size = 9) => new File([new Uint8Array(size)], name)
const click = async (label: string | RegExp, scope: ParentNode = body()) => {
  const node = [...scope.querySelectorAll<HTMLElement>('button, a')].find((n) =>
    typeof label === 'string' ? n.textContent?.trim() === label : label.test(n.textContent ?? ''),
  )
  if (!node) throw new Error(`No hay un botón «${String(label)}»`)
  node.click()
  await flushPromises()
}
const submitFirst = async () => {
  body()
    .querySelector('form')!
    .dispatchEvent(new Event('submit', { cancelable: true }))
  await flushPromises()
}

beforeEach(() => {
  setActivePinia(createPinia())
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
afterEach(() => {
  wrapper?.unmount()
  wrapper = undefined
  document.body.innerHTML = ''
})

describe('Importar respaldo', () => {
  it('starts with a drop zone and no technical wording', async () => {
    render()
    await flushPromises()
    expect(text()).toContain('Arrastra aquí tu archivo')
    expect(text()).not.toMatch(/backend|Git|Storage/)
    expect(body().querySelector<HTMLButtonElement>('button[type="submit"]')!.disabled).toBe(true)
  })

  it('shows the chosen file with its size, and lets it be removed', async () => {
    render()
    await pick(backup('mi-respaldo.mmbackup', 3 * 1024 * 1024))
    expect(body().querySelector('.file-card')!.textContent).toContain('mi-respaldo.mmbackup')
    expect(body().querySelector('.file-card')!.textContent).toContain('3.0 MB')
    expect(body().querySelector<HTMLButtonElement>('button[type="submit"]')!.disabled).toBe(false)
    body().querySelector<HTMLElement>('[aria-label="Quitar el archivo"]')!.click()
    await flushPromises()
    expect(body().querySelector('.file-card')).toBeNull()
    expect(text()).toContain('Arrastra aquí tu archivo')
  })

  it('takes a dropped file', async () => {
    render()
    await flushPromises()
    const zone = body().querySelector('.dropzone')!
    const drop = new Event('drop', { bubbles: true, cancelable: true })
    Object.defineProperty(drop, 'dataTransfer', { value: { files: [backup('soltado.mmbackup')] } })
    zone.dispatchEvent(drop)
    await flushPromises()
    expect(body().querySelector('.file-card')!.textContent).toContain('soltado.mmbackup')
  })

  it('rejects a wrong extension or an oversized file right away', async () => {
    render()
    await pick(backup('foto.png'))
    expect(body().querySelector('[role="alert"]')!.textContent).toContain(
      '.mmbackup o .pisto.json de hasta 8 MB',
    )
    expect(body().querySelector('.file-card')).toBeNull()
    await pick(backup('grande.mmbackup', 8 * 1024 * 1024 + 1))
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('hasta 8 MB')
    expect(mocks.previewBackup).not.toHaveBeenCalled()
  })

  it('accepts Pisto backups without reinterpreting their dates', async () => {
    render()
    await pick(backup('synthetic.pisto.json'))
    expect(text()).toContain('conserva las fechas exactas')
    await submitFirst()
    expect(mocks.previewBackup).toHaveBeenCalledWith(
      'ws',
      'synthetic-base64',
      '+00:00',
      expect.anything(),
    )
    expect(mocks.confirmBackup).not.toHaveBeenCalled()
  })

  it('reviews the file first and writes nothing until it is confirmed', async () => {
    render()
    await pick(backup())
    await submitFirst()
    expect(mocks.previewBackup).toHaveBeenCalledWith(
      'ws',
      'synthetic-base64',
      '-06:00',
      expect.anything(),
    )
    expect(mocks.confirmBackup).not.toHaveBeenCalled()
    expect(text()).toContain('Todavía no se ha importado nada')
    expect(text()).toContain('Efectivo de ejemplo')
    expect(text()).toContain('L 90.00')
    expect(text()).toContain('Ajuste inicial L 100.00')
    expect(text()).toContain('Verifica los importes.')
    expect(text()).toContain('Almuerzo')
    expect(body().querySelector('.trio')!.textContent).toContain('Movimientos1')
  })

  it('needs the review to be accepted and asks once more before importing', async () => {
    render()
    await pick(backup())
    await submitFirst()
    const forms = body().querySelectorAll('form')
    const confirmation = forms[forms.length - 1]!
    const importButton = confirmation.querySelector<HTMLButtonElement>('button[type="submit"]')!
    expect(importButton.disabled).toBe(true)
    confirmation.querySelector<HTMLInputElement>('input[type="checkbox"]')!.click()
    await flushPromises()
    expect(importButton.disabled).toBe(false)
    confirmation.dispatchEvent(new Event('submit', { cancelable: true }))
    await flushPromises()
    expect(text()).toContain('¿Importar el respaldo?')
    expect(mocks.confirmBackup).not.toHaveBeenCalled()
    await click('Volver')
    expect(mocks.confirmBackup).not.toHaveBeenCalled()
    confirmation.dispatchEvent(new Event('submit', { cancelable: true }))
    await flushPromises()
    await click('Importar', body().querySelector('[role="alertdialog"]') as HTMLElement)
    expect(mocks.confirmBackup).toHaveBeenCalledWith(
      'ws',
      'preview',
      'Respaldo personal',
      expect.anything(),
    )
    expect(text()).toContain('Importación completada')
    expect(body().querySelector('a.btn')!.getAttribute('href')).toBe(
      '/dashboard?workspace=imported',
    )
  })

  it('says so when the backup was already imported', async () => {
    mocks.previewBackup.mockResolvedValue({ ...preview, existingWorkspaceId: 'before' })
    render()
    await pick(backup())
    await submitFirst()
    expect(text()).toContain('Este respaldo ya se importó')
    expect(text()).toContain('Abrir la importación existente')
  })

  it('goes back to choose another file', async () => {
    render()
    await pick(backup())
    await submitFirst()
    await click('Elegir otro archivo')
    expect(text()).toContain('Arrastra aquí tu archivo')
    expect(body().querySelector('.file-card')).toBeNull()
  })

  it('explains a failed review and a failed import', async () => {
    mocks.previewBackup.mockRejectedValueOnce(new Error('El archivo no es un respaldo válido.'))
    render()
    await pick(backup())
    await submitFirst()
    expect(body().querySelector('[role="alert"]')!.textContent).toContain(
      'no es un respaldo válido',
    )
    mocks.confirmBackup.mockRejectedValueOnce(new Error('Falló la importación.'))
    await submitFirst()
    const forms = body().querySelectorAll('form')
    const confirmation = forms[forms.length - 1]!
    confirmation.querySelector<HTMLInputElement>('input[type="checkbox"]')!.click()
    await flushPromises()
    confirmation.dispatchEvent(new Event('submit', { cancelable: true }))
    await flushPromises()
    await click('Importar', body().querySelector('[role="alertdialog"]') as HTMLElement)
    expect(body().querySelector('[role="alert"]')!.textContent).toContain('Falló la importación.')
    expect(text()).not.toContain('Importación completada')
  })

  it('provides read-only guidance for viewer roles', async () => {
    render('viewer')
    await flushPromises()
    expect(body().querySelector('input[type="file"]')).toBeNull()
    expect(text()).toContain('no puedes importar')
  })
})
