<script setup lang="ts">
import { computed, inject, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { KeyRound, LogOut, MonitorSmartphone, UserRound } from '@lucide/vue'
import MarvsSignature from '../../../components/MarvsSignature.vue'
import ActionRow from '../../../components/ui/ActionRow.vue'
import { useHideBalances } from '../../../composables/useHideBalances'
import { useAuthStore } from '../../../stores/auth'
import { useConfirm } from '../../../stores/confirm'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import { signOutKey, useProfile, type Profile } from '../workspace'
import AppearanceCard from './AppearanceCard.vue'
import PasswordSheet from './PasswordSheet.vue'
import ProfileSheet from './ProfileSheet.vue'

// Perfil, Seguridad y Apariencia: en la app son tres pantallas; aquí caben juntas. El nombre y la moneda
// del espacio se cambian en Espacios. Lo que se elige se aplica al momento, sin un botón de guardar.
const loaded = useProfile()
const signOut = inject(signOutKey, undefined)
const auth = useAuthStore()
const confirm = useConfirm()
const toasts = useToastStore()
const ui = useUiStore()
const { hidden, toggle, amountsHidden, toggleAmounts } = useHideBalances()

/** Lo recién guardado se ve al momento, sin esperar a que se vuelva a leer. */
const saved = ref<Pick<Profile, 'name' | 'timezone'>>()
const profile = computed<Profile>(() => ({ ...loaded.value, ...saved.value }))
const initial = computed(() =>
  (profile.value.name || profile.value.email || '?').charAt(0).toUpperCase(),
)
/** «America/Tegucigalpa» → «Tegucigalpa». */
const city = computed(() => profile.value.timezone.split('/').pop()!.replace(/_/g, ' '))
const sheet = ref<'profile' | 'password'>()
const show = (name: 'profile' | 'password', open: boolean) =>
  (sheet.value = open ? name : undefined)

function onSaved(data: Pick<Profile, 'name' | 'timezone'>) {
  // La zona horaria cambia cómo se agrupan los datos por día.
  if (data.timezone !== profile.value.timezone) ui.notifyChanged()
  saved.value = data
  ui.notifyProfileChanged()
  toasts.info('Perfil guardado.')
}

const closing = ref(false)
async function closeOthers() {
  if (
    closing.value ||
    !(await confirm({
      title: '¿Cerrar la sesión en los demás?',
      message:
        'Se cierra en todos los otros teléfonos y navegadores donde entraste con tu cuenta. Aquí sigues dentro. Allí puede tardar un rato en notarse.',
      confirmLabel: 'Cerrar en los demás',
      cancelLabel: 'Cancelar',
    }))
  )
    return
  closing.value = true
  try {
    await auth.signOutOthers()
    toasts.info('Tu cuenta ya solo está abierta en este navegador.')
  } catch {
    toasts.error('No pudimos cerrar las otras sesiones. Revisa tu conexión e inténtalo de nuevo.')
  } finally {
    closing.value = false
  }
}

// «Tema y temporada», en el menú de la cuenta, trae hasta Apariencia.
const route = useRoute()
const jump = () => {
  if (route.hash) document.getElementById(route.hash.slice(1))?.scrollIntoView?.()
}
onMounted(jump)
watch(() => route.hash, jump)
</script>

<template>
  <section class="page">
    <header class="page-head">
      <h1>Configuración</h1>
    </header>

    <div class="pair-layout">
      <div class="pair-column">
        <section class="list-group" aria-labelledby="profile-title">
          <h2 id="profile-title">Mi perfil</h2>
          <div class="row-card">
            <div class="profile-head">
              <span class="profile-mark" aria-hidden="true">{{ initial }}</span>
              <p>
                <strong>{{ profile.name || 'Sin nombre' }}</strong>
                <span class="muted">{{ profile.email }}</span>
              </p>
            </div>
            <ActionRow
              :icon="UserRound"
              title="Nombre y zona horaria"
              :value="city"
              @click="show('profile', true)"
            />
            <ActionRow
              v-if="signOut"
              class="is-danger"
              :icon="LogOut"
              title="Cerrar sesión"
              plain
              @click="signOut"
            />
          </div>
        </section>

        <section class="list-group" aria-labelledby="security-title">
          <h2 id="security-title">Seguridad</h2>
          <div class="row-card">
            <ActionRow
              v-if="profile.email"
              :icon="KeyRound"
              title="Cambiar contraseña"
              @click="show('password', true)"
            />
            <ActionRow
              :icon="MonitorSmartphone"
              :title="closing ? 'Cerrando…' : 'Cerrar sesión en los demás'"
              hint="En otros teléfonos y navegadores."
              plain
              :busy="closing"
              @click="closeOthers"
            />
            <label class="switch-field">
              <span class="action-text">
                <strong>Ocultar saldos y totales</strong>
                <small>Es el ojo de la Billetera.</small>
              </span>
              <input type="checkbox" role="switch" :checked="hidden" @change="toggle" />
            </label>
            <label class="switch-field">
              <span class="action-text">
                <strong>Ocultar el importe de cada movimiento</strong>
                <small>Para cuando alguien puede ver tu pantalla.</small>
              </span>
              <input
                type="checkbox"
                role="switch"
                :checked="amountsHidden"
                @change="toggleAmounts"
              />
            </label>
          </div>
        </section>
      </div>
      <AppearanceCard id="apariencia" />
    </div>
    <footer class="settings-credit" aria-label="Acerca de Pisto">
      <MarvsSignature full />
    </footer>

    <ProfileSheet
      :open="sheet === 'profile'"
      :profile="profile"
      @update:open="(open) => show('profile', open)"
      @saved="onSaved"
    />
    <PasswordSheet
      :open="sheet === 'password'"
      @update:open="(open) => show('password', open)"
      @changed="toasts.info('Contraseña cambiada.')"
    />
  </section>
</template>

<style scoped>
.profile-head {
  display: flex;
  align-items: center;
  gap: 1rem;
  padding: 1.25rem 1rem;
}
.profile-head > p {
  display: grid;
  min-width: 0;
  overflow-wrap: anywhere;
}
.profile-head strong {
  font-size: 1.2rem;
  font-weight: 800;
}
.profile-mark {
  display: grid;
  flex: none;
  place-items: center;
  width: 64px;
  height: 64px;
  border-radius: 50%;
  background: var(--color-text);
  color: var(--color-bg);
  font-size: 1.6rem;
  font-weight: 800;
}
.settings-credit {
  padding-block: 1.5rem 1rem;
}
#apariencia {
  scroll-margin-top: 1rem;
}
</style>
