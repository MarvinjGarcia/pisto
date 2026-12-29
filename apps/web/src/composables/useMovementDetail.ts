import { onUnmounted, ref } from 'vue'
import { cancelMovement, restoreMovement, type Movement } from '../lib/transactions'
import { useConfirm } from '../stores/confirm'
import { useToastStore } from '../stores/toasts'
import { useUiStore } from '../stores/ui'

/**
 * El movimiento abierto y lo que se puede hacer con él: corregir, repetir, anular (con «Deshacer») y
 * restaurar. Lo comparten Inicio y Movimientos, para que un movimiento se abra igual en los dos.
 */
export function useMovementDetail(workspaceId: () => string | undefined) {
  const ui = useUiStore()
  const toasts = useToastStore()
  const confirm = useConfirm()
  const abort = new AbortController()
  const detail = ref<Movement | null>(null)
  const busy = ref(false)

  function correct(movement: Movement) {
    detail.value = null
    ui.openMovementSheet(movement)
  }
  function repeat(movement: Movement) {
    detail.value = null
    ui.repeatMovement(movement)
  }
  async function cancel(movement: Movement) {
    const ws = workspaceId()
    if (busy.value || !ws) return
    const ok = await confirm({
      title: 'Anular movimiento',
      message:
        'Se revertirá su efecto en los saldos. El registro permanecerá en el historial y podrás restaurarlo.',
      confirmLabel: 'Anular',
      tone: 'danger',
    })
    if (!ok) return
    busy.value = true
    try {
      await cancelMovement(ws, movement.id, abort.signal)
      detail.value = null
      toasts.info('Movimiento anulado.', {
        actionLabel: 'Deshacer',
        onAction: () => void restore(movement),
      })
    } catch (cause) {
      toasts.error(cause instanceof Error ? cause.message : 'No pudimos anular el movimiento.')
    } finally {
      busy.value = false
      ui.notifyChanged()
    }
  }
  async function restore(movement: Movement) {
    const ws = workspaceId()
    if (busy.value || !ws) return
    busy.value = true
    try {
      await restoreMovement(ws, movement.id, abort.signal)
      detail.value = null
      toasts.info('Movimiento restaurado.')
    } catch (cause) {
      toasts.error(
        cause instanceof Error
          ? cause.message
          : 'No pudimos restaurar el movimiento. Revisa la lista antes de reintentar.',
      )
    } finally {
      busy.value = false
      ui.notifyChanged()
    }
  }

  onUnmounted(() => abort.abort())
  return { detail, busy, correct, repeat, cancel, restore }
}
