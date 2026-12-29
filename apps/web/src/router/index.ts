import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '../stores/auth'

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes: [
    {
      path: '/',
      name: 'home',
      component: () => import('../views/HomeView.vue'),
    },
    {
      path: '/login',
      name: 'login',
      component: () => import('../views/LoginView.vue'),
    },
    {
      path: '/oauth/consent',
      name: 'oauth-consent',
      component: () => import('../views/OAuthConsentView.vue'),
      meta: { requiresAuth: true },
    },
    {
      // Destino del enlace del correo de recuperación: trae una sesión temporal.
      path: '/restablecer',
      name: 'reset-password',
      component: () => import('../views/ResetPasswordView.vue'),
    },
    {
      path: '/dashboard',
      component: () => import('../layouts/WorkspaceLayout.vue'),
      meta: { requiresAuth: true },
      children: [
        {
          // Anidadas: al traer uno, «Respaldos» sigue marcado en el menú.
          path: 'backups',
          children: [
            {
              path: '',
              name: 'backups',
              component: () => import('../modules/finance/backups/BackupsView.vue'),
            },
            {
              path: 'import',
              name: 'backup-import',
              component: () => import('../modules/finance/backups/ImportView.vue'),
            },
          ],
        },
        // Direcciones de antes, por si alguien las guardó.
        { path: 'backups/export', redirect: '/dashboard/backups' },
        {
          path: 'spaces',
          name: 'spaces',
          component: () => import('../modules/finance/workspaces/WorkspacesView.vue'),
        },
        {
          path: 'statistics',
          name: 'statistics',
          component: () => import('../modules/finance/statistics/StatisticsView.vue'),
        },
        {
          path: 'settings',
          name: 'settings',
          component: () => import('../modules/finance/settings/SettingsView.vue'),
        },
        { path: 'imports', redirect: '/dashboard/backups/import' },
        { path: '', name: 'dashboard', component: () => import('../views/DashboardView.vue') },
        {
          path: 'accounts/:id?',
          name: 'accounts',
          component: () => import('../modules/finance/accounts/AccountsView.vue'),
        },
        {
          path: 'categories/:id?',
          name: 'categories',
          component: () => import('../modules/finance/categories/CategoriesView.vue'),
        },
        {
          path: 'pending',
          name: 'pending',
          component: () => import('../modules/finance/inbox/PendingView.vue'),
        },
        {
          path: 'transactions',
          name: 'transactions',
          component: () => import('../modules/finance/transactions/TransactionsView.vue'),
        },
      ],
    },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ],
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  try {
    await auth.initialize()
  } catch {
    return to.path === '/login' || to.path === '/restablecer' ? true : '/login'
  }
  if (to.meta.requiresAuth && !auth.signedIn)
    return { path: '/login', query: { redirect: to.fullPath } }
  if (to.path === '/login' && auth.signedIn) return '/dashboard'
})

export default router
