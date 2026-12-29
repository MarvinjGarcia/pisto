<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { Copy, KeyRound, Plus, Unplug } from '@lucide/vue'
// El mismo archivo que se mantiene en `tools/`: se sirve aparte y solo se pide al abrir esta hoja.
import scriptUrl from '../../../../../tools/gmail-avisos/avisos-pisto.gs?url'
import { ApiError } from '../../lib/api'
import { formatDateTime, formatDay } from '../../lib/format'
import { createNoticeKey, listNoticeKeys, revokeNoticeKey, type NoticeKey } from '../../lib/inbox'
import { useConfirm } from '../../stores/confirm'
import { useToastStore } from '../../stores/toasts'
import SideSheet from '../ui/SideSheet.vue'

// «Avisos del banco»: las llaves con que el script de Gmail manda los avisos, y cómo se conecta.
const props = defineProps<{ workspaceId: string }>()
const emit = defineEmits<{ close: []; keys: [count: number] }>()
const toasts = useToastStore()
const confirm = useConfirm()

const keys = ref<NoticeKey[] | null>(null)
const error = ref('')
/** La llave recién creada: solo se ve ahora. */
const fresh = ref('')
const busy = ref(false)
const script = ref('')

async function load() {
  error.value = ''
  try {
    keys.value = await listNoticeKeys(props.workspaceId)
    emit('keys', keys.value.length)
  } catch {
    error.value = 'No pudimos cargar tus llaves. Revisa tu conexión.'
  }
}
onMounted(async () => {
  void load()
  // Se tiene a mano antes de copiarlo: algunos navegadores solo dejan copiar justo al tocar.
  try {
    const response = await fetch(scriptUrl)
    if (response.ok) script.value = await response.text()
  } catch {
    /* Sin él no sale el botón de copiarlo. */
  }
})

async function create() {
  if (busy.value) return
  busy.value = true
  try {
    fresh.value = await createNoticeKey(props.workspaceId)
  } catch (cause) {
    toasts.error(
      cause instanceof ApiError && cause.status === 400
        ? 'Ya tienes 5 llaves. Desconecta una para crear otra.'
        : 'No pudimos crear la llave. Revisa tu conexión.',
    )
  } finally {
    busy.value = false
    void load()
  }
}
async function revoke(key: NoticeKey) {
  const ok = await confirm({
    title: '¿Desconectar esta llave?',
    message: `El script que usa la llave …${key.hint} dejará de mandar avisos. Lo que ya llegó se queda en «Por confirmar».`,
    confirmLabel: 'Desconectar',
    tone: 'danger',
  })
  if (!ok) return
  try {
    await revokeNoticeKey(props.workspaceId, key.id)
    if (fresh.value.endsWith(key.hint)) fresh.value = ''
  } catch {
    toasts.error('No pudimos desconectarla. Revisa tu conexión.')
  }
  void load()
}
async function copy(text: string, done: string) {
  try {
    await navigator.clipboard.writeText(text)
    toasts.info(done)
  } catch {
    toasts.error('Tu navegador no nos dejó copiar. Selecciona el texto y cópialo.')
  }
}
const about = (key: NoticeKey) =>
  key.last_used_at
    ? `Último aviso: ${formatDateTime(new Date(key.last_used_at))}`
    : `Creada el ${formatDay(new Date(key.created_at))} · aún sin avisos`
</script>

<template>
  <SideSheet
    open
    title="Avisos del banco"
    description="Conecta tu correo para que los avisos lleguen solos a Por confirmar."
    @update:open="emit('close')"
  >
    <p class="muted">
      Un pequeño script en tu cuenta de Google busca cada 10 minutos solo los avisos de BAC,
      Promerica, Ficohsa, Atlántida y Kash, y se los manda a Pisto con una llave. Pisto no entra a
      tu correo.
    </p>

    <div v-if="fresh" class="attention fresh-key" role="status">
      <strong>Tu llave nueva</strong>
      <span class="small">Cópiala ahora. Por seguridad no se vuelve a mostrar.</span>
      <code>{{ fresh }}</code>
      <button
        type="button"
        class="btn btn-primary"
        @click="copy(fresh, 'Llave copiada. Pégala en el script.')"
      >
        <Copy :size="18" aria-hidden="true" /> Copiar llave
      </button>
    </div>

    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load">Reintentar</button>
    </div>
    <span
      v-else-if="!keys"
      class="skeleton"
      style="height: 64px"
      role="status"
      aria-label="Cargando"
    />
    <template v-else>
      <section v-if="keys.length" aria-labelledby="keys-title">
        <h3 id="keys-title" class="group-label">Llaves conectadas</h3>
        <ul class="key-list">
          <li v-for="key in keys" :key="key.id">
            <KeyRound :size="20" aria-hidden="true" />
            <span class="movement-text">
              <strong>Llave …{{ key.hint }}</strong>
              <span class="muted small">{{ about(key) }}</span>
            </span>
            <button
              type="button"
              class="icon-button"
              :aria-label="`Desconectar la llave …${key.hint}`"
              title="Desconectar"
              @click="revoke(key)"
            >
              <Unplug :size="19" aria-hidden="true" />
            </button>
          </li>
        </ul>
      </section>
      <button
        type="button"
        class="btn"
        :class="keys.length ? 'btn-outline' : 'btn-primary'"
        :disabled="busy"
        :aria-busy="busy"
        @click="create"
      >
        <span v-if="busy" class="spinner" aria-hidden="true" />
        <Plus v-else :size="18" aria-hidden="true" />
        {{ keys.length ? 'Crear otra llave' : 'Crear llave' }}
      </button>
    </template>

    <section aria-labelledby="how-title">
      <h3 id="how-title" class="group-label">Cómo conectarlo</h3>
      <ol class="key-steps">
        <li>Crea una llave aquí y cópiala.</li>
        <li>
          En la computadora, entra a
          <a href="https://script.google.com" target="_blank" rel="noopener noreferrer"
            >script.google.com</a
          >
          con la cuenta donde te llegan los avisos y crea un proyecto nuevo.
        </li>
        <li>
          Pega el script y, en Configuración del proyecto, agrega la propiedad
          <strong>PISTO_KEY</strong> con tu llave.
          <button
            v-if="script"
            type="button"
            class="btn btn-outline btn-small"
            @click="copy(script, 'Script copiado. Pégalo en tu proyecto.')"
          >
            <Copy :size="16" aria-hidden="true" /> Copiar script
          </button>
        </li>
        <li>
          Ejecuta «instalar» y acepta los permisos. Los avisos de los últimos 7 días llegan a «Por
          confirmar».
        </li>
      </ol>
    </section>
    <p class="muted small">
      Para apagarlo, desconecta la llave. El script deja de funcionar al instante.
    </p>
  </SideSheet>
</template>
