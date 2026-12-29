import { computed, ref } from 'vue'
import { defineStore } from 'pinia'
import type { Session } from '@supabase/auth-js'
import { requireSupabase, supabase } from '../lib/supabase'

export const useAuthStore = defineStore('auth', () => {
  const session = ref<Session | null>(null)
  const ready = ref(false)
  let initialization: Promise<void> | undefined
  const signedIn = computed(() => session.value !== null)

  function initialize() {
    initialization ??= (async () => {
      if (supabase) {
        supabase.auth.onAuthStateChange((_event, value) => {
          session.value = value
        })
        const { data, error } = await supabase.auth.getSession()
        if (error) throw error
        session.value = data.session
      }
      ready.value = true
    })()
    return initialization
  }

  async function signIn(email: string, password: string) {
    const { data, error } = await requireSupabase().auth.signInWithPassword({ email, password })
    if (error) throw error
    session.value = data.session
  }

  async function signUp(email: string, password: string) {
    const { data, error } = await requireSupabase().auth.signUp({
      email,
      password,
      options: { emailRedirectTo: `${window.location.origin}/login` },
    })
    if (error) throw error
    session.value = data.session
    return !!data.session
  }

  /** Envía el enlace de recuperación; abre `/restablecer` con una sesión temporal de Supabase. */
  async function sendPasswordReset(email: string) {
    const { error } = await requireSupabase().auth.resetPasswordForEmail(email, {
      redirectTo: `${window.location.origin}/restablecer`,
    })
    if (error) throw error
  }

  async function updatePassword(password: string) {
    const { error } = await requireSupabase().auth.updateUser({ password })
    if (error) throw error
  }

  /** Con la sesión abierta: comprueba la actual antes de cambiarla. */
  async function changePassword(current: string, next: string) {
    await signIn(session.value?.user.email ?? '', current)
    await updatePassword(next)
  }

  /** Cierra la cuenta en los otros teléfonos y navegadores; aquí sigue abierta. */
  async function signOutOthers() {
    const { error } = await requireSupabase().auth.signOut({ scope: 'others' })
    if (error) throw error
  }

  async function signOut() {
    const { error } = await requireSupabase().auth.signOut({ scope: 'local' })
    if (error) throw error
    session.value = null
  }

  return {
    session,
    ready,
    signedIn,
    initialize,
    signIn,
    signUp,
    sendPasswordReset,
    updatePassword,
    changePassword,
    signOutOthers,
    signOut,
  }
})
