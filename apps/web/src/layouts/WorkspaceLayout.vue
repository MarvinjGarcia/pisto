<script setup lang="ts">
import { computed, onMounted, onUnmounted, provide, ref, watch, type Component } from 'vue'
import { Monitor, Moon, Plus, Search, Sun, LogOut } from '@lucide/vue'
import WorkspacePicker from '../components/layout/WorkspacePicker.vue'
import { useRoute, useRouter } from 'vue-router'
import { getIdentity, type Identity } from '../lib/api'
import { pendingWrites } from '../lib/pendingWrites'
import { profileKey, workspaceKey } from '../modules/finance/workspace'
import { useAuthStore } from '../stores/auth'
import { useThemeStore } from '../stores/theme'
import { useUiStore } from '../stores/ui'
import AppSidebar from '../components/layout/AppSidebar.vue'
import BottomBar from '../components/layout/BottomBar.vue'
import CommandPalette, { type PaletteItem } from '../components/layout/CommandPalette.vue'
import MoreSheet from '../components/layout/MoreSheet.vue'
import UserMenu from '../components/layout/UserMenu.vue'
import MovementSheet from '../components/MovementSheet.vue'
import PistoLogo from '../components/PistoLogo.vue'
import { allLinks } from './navigation'
import { workspaceManagerKey } from '../modules/finance/workspaces/manager'
import { useConfirm } from '../stores/confirm'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const theme = useThemeStore()
const ui = useUiStore()
theme.initialize()

const identity = ref<Identity | null>(null)
const selected = ref('')
const loading = ref(true)
const slowConnection = ref(false)
let connectionNotice: ReturnType<typeof setTimeout> | undefined
const error = ref('')
const signingOut = ref(false)
const abort = new AbortController()
const workspaceStorageKey = () =>
  `pisto.workspace.${identity.value?.user.id ?? auth.session?.user.id ?? ''}`
const confirm = useConfirm()
const formTouched = ref(false)
const workspaceBusy = ref(false)
watch(
  () => route.path,
  () => {
    formTouched.value = false
  },
)

const workspace = computed(
  () => identity.value?.workspaces.find((w) => w.id === selected.value) ?? null,
)
provide(workspaceKey, workspace)
const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const displayName = computed(() => identity.value?.profile?.display_name?.trim() ?? '')
const email = computed(() => identity.value?.user.email ?? auth.session?.user.email ?? '')
provide(
  profileKey,
  computed(() => ({ name: displayName.value, email: email.value })),
)

function remembered() {
  try {
    return localStorage.getItem(workspaceStorageKey()) ?? ''
  } catch {
    return ''
  }
}
async function select(id: string) {
  if (pendingWrites.value > 0) return
  if (
    id === selected.value ||
    workspaceBusy.value ||
    !identity.value?.workspaces.some((w) => w.id === id)
  )
    return
  if (
    (formTouched.value || ui.sheetOpen) &&
    !(await confirm({
      title: '¿Cambiar de espacio?',
      message: 'Los datos del formulario sin guardar se descartarán.',
      confirmLabel: 'Cambiar espacio',
    }))
  )
    return
  ui.closeMovementSheet()
  ui.sheetMovement = null
  formTouched.value = false
  selected.value = id
  try {
    localStorage.setItem(workspaceStorageKey(), id)
  } catch {
    /* Es solo una comodidad. */
  }
  const query: typeof route.query = { ...route.query, workspace: id }
  delete query.create
  await router.replace({ query })
}
async function refreshSpaces(preferred?: string) {
  const fresh = await getIdentity(abort.signal)
  identity.value = fresh
  selected.value =
    fresh.workspaces.find((w) => w.id === (preferred ?? selected.value))?.id ??
    fresh.workspaces[0]?.id ??
    ''
  formTouched.value = false
  try {
    localStorage.setItem(workspaceStorageKey(), selected.value)
  } catch {
    /* Convenience only. */
  }
  if (preferred) await router.replace({ query: { workspace: selected.value } })
}
provide(workspaceManagerKey, {
  spaces: computed(() => identity.value?.workspaces ?? []),
  active: computed(() => selected.value),
  select,
  refresh: refreshSpaces,
  busy: workspaceBusy,
})
async function pickSpace(id: string) {
  if (id === 'create' || id === 'manage') {
    if (workspaceBusy.value || pendingWrites.value > 0) return
    if (
      (formTouched.value || ui.sheetOpen) &&
      !(await confirm({
        title: '¿Salir del formulario?',
        message: 'Los datos sin guardar se descartarán.',
        confirmLabel: 'Continuar',
      }))
    )
      return
    ui.closeMovementSheet()
    formTouched.value = false
    await router.push({ path: '/dashboard/spaces', query: id === 'create' ? { create: '1' } : {} })
  } else await select(id)
}

async function load() {
  if (connectionNotice) clearTimeout(connectionNotice)
  slowConnection.value = false
  connectionNotice = setTimeout(() => (slowConnection.value = true), 5000)
  loading.value = true
  error.value = ''
  try {
    identity.value = await getIdentity(abort.signal)
    const spaces = identity.value.workspaces
    selected.value =
      spaces.find((w) => w.id === route.query.workspace)?.id ??
      spaces.find((w) => w.id === remembered())?.id ??
      spaces[0]?.id ??
      ''
    try {
      localStorage.setItem(workspaceStorageKey(), selected.value)
    } catch {
      /* Convenience only. */
    }
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar tus espacios.'
  } finally {
    clearTimeout(connectionNotice)
    loading.value = false
  }
}

/** Vuelve a leer el perfil sin pantalla de carga (p. ej. tras cambiar el nombre visible). */
async function refreshProfile() {
  try {
    const fresh = await getIdentity(abort.signal)
    if (identity.value) identity.value = { ...identity.value, profile: fresh.profile }
  } catch {
    /* Se conserva lo que ya se ve. */
  }
}
watch(() => ui.profileVersion, refreshProfile)

async function signOut() {
  if (signingOut.value) return
  signingOut.value = true
  try {
    await auth.signOut()
    await router.replace('/login')
  } catch {
    error.value = 'No pudimos cerrar sesión. Intenta nuevamente.'
  } finally {
    signingOut.value = false
  }
}

const paletteItems = computed<PaletteItem[]>(() => {
  const items: PaletteItem[] = []
  if (canWrite.value)
    items.push({
      id: 'new',
      label: 'Nuevo movimiento',
      group: 'Acciones',
      icon: Plus as Component,
      keywords: 'registrar gasto ingreso transferencia agregar',
      run: () => ui.openMovementSheet(),
    })
  for (const link of allLinks)
    items.push({
      id: link.to,
      label: link.label,
      group: 'Ir a',
      icon: link.icon,
      keywords: link.keywords,
      run: () => void router.push(link.to),
    })
  for (const [value, label, icon] of [
    ['light', 'Tema claro', Sun],
    ['dark', 'Tema oscuro', Moon],
    ['system', 'Tema del sistema', Monitor],
  ] as const)
    items.push({
      id: `theme-${value}`,
      label,
      group: 'Apariencia',
      icon,
      keywords: 'tema modo apariencia',
      run: () => (theme.preference = value),
    })
  for (const space of identity.value?.workspaces ?? [])
    if ((identity.value?.workspaces.length ?? 0) > 1 && space.id !== selected.value)
      items.push({
        id: `space-${space.id}`,
        label: `Cambiar a ${space.name}`,
        group: 'Espacios',
        keywords: 'espacio cuenta',
        run: () => void select(space.id),
      })
  items.push({
    id: 'signout',
    label: 'Cerrar sesión',
    group: 'Cuenta',
    icon: LogOut,
    keywords: 'salir',
    run: () => void signOut(),
  })
  return items
})

function onKey(event: KeyboardEvent) {
  if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') {
    event.preventDefault()
    ui.paletteOpen = !ui.paletteOpen
  }
}
onMounted(() => {
  void load()
  window.addEventListener('keydown', onKey)
})
onUnmounted(() => {
  clearTimeout(connectionNotice)
  abort.abort()
  window.removeEventListener('keydown', onKey)
})
</script>

<template>
  <p v-if="loading" class="boot" role="status">
    {{
      slowConnection
        ? 'Estamos conectando con el servidor. Puede tardar hasta un minuto y medio.'
        : 'Cargando tus espacios…'
    }}
  </p>
  <div v-else-if="error" class="boot boot-error" role="alert">
    <p>{{ error }}</p>
    <button class="btn btn-primary" @click="load">Reintentar</button>
  </div>
  <div v-else class="shell" :class="{ 'is-collapsed': ui.sidebarCollapsed }">
    <a class="skip-link" href="#contenido">Saltar al contenido</a>
    <AppSidebar
      :collapsed="ui.sidebarCollapsed"
      :can-write="canWrite"
      @toggle="ui.toggleSidebar()"
      @new-movement="ui.openMovementSheet()"
    />
    <div class="shell-main">
      <header class="topbar">
        <RouterLink class="brand topbar-brand" to="/dashboard" aria-label="Pisto, inicio">
          <PistoLogo />
        </RouterLink>
        <div class="topbar-space">
          <WorkspacePicker
            :spaces="identity?.workspaces ?? []"
            :selected="selected"
            :disabled="workspaceBusy || pendingWrites > 0"
            @select="pickSpace"
          />
          <span v-if="workspace?.role === 'viewer'" class="pill">Solo lectura</span>
        </div>
        <span class="spacer" />
        <button
          type="button"
          class="search-trigger"
          aria-label="Buscar o ir a…"
          aria-haspopup="dialog"
          @click="ui.paletteOpen = true"
        >
          <Search :size="18" aria-hidden="true" />
          <span class="search-text">Buscar o ir a…</span>
          <kbd class="search-keys" aria-hidden="true">Ctrl K</kbd>
        </button>
        <UserMenu
          :name="displayName"
          :email="email"
          :workspaces="[]"
          :selected="selected"
          :signing-out="signingOut"
          @select="select"
          @sign-out="signOut"
        />
      </header>
      <main id="contenido" class="content" tabindex="-1" @input="formTouched = true">
        <RouterView
          v-if="workspace || route.name === 'spaces'"
          :key="workspace?.id ?? 'spaces'"
          v-slot="{ Component }"
        >
          <Transition name="page" mode="out-in">
            <component :is="Component" :key="route.path" />
          </Transition>
        </RouterView>
        <section v-else class="empty-space">
          <h1>Sin espacios</h1>
          <p class="muted">Todavía no tienes un espacio financiero asignado.</p>
          <RouterLink class="btn btn-primary" to="/dashboard/spaces">Crear espacio</RouterLink>
        </section>
      </main>
    </div>
    <BottomBar
      :can-write="canWrite"
      @new-movement="ui.openMovementSheet()"
      @more="ui.moreOpen = true"
    />
    <MoreSheet :open="ui.moreOpen" @update:open="(value) => (ui.moreOpen = value)" />
    <CommandPalette
      :open="ui.paletteOpen"
      :items="paletteItems"
      @update:open="(value) => (ui.paletteOpen = value)"
    />
    <MovementSheet v-if="workspace && canWrite" :key="workspace.id" :workspace="workspace" />
  </div>
</template>
