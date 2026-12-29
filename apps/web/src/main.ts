import { createApp } from 'vue'
import { createPinia } from 'pinia'

import '@fontsource-variable/gabarito/wght.css'
import App from './App.vue'
import router from './router'
import { useThemeStore } from './stores/theme'
import './assets/main.css'

const app = createApp(App)

app.use(createPinia())
app.use(router)
// Antes de pintar: así la temporada y su logo salen desde el primer cuadro.
useThemeStore().initialize()

app.mount('#app')
