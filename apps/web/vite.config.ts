import { fileURLToPath, URL } from 'node:url'

import { defineConfig, type Plugin } from 'vite'
import vue from '@vitejs/plugin-vue'
import vueDevTools from 'vite-plugin-vue-devtools'

/**
 * Cada trazo de un icono trae una clave al azar para Vue. Un icono no cambia de trazos, así que no sirve de
 * nada, y lo que es al azar no se comprime: entre todos eran casi 3 KB.
 */
const plainIcons: Plugin = {
  name: 'pisto:plain-icons',
  apply: 'build',
  transform: {
    filter: { id: /@lucide\/vue\/dist\/esm\/icons\/[^/]+\.m?js$/ },
    handler: (code) => ({ code: code.replace(/,\s*key: "\w+"/g, ''), map: null }),
  },
}

// https://vite.dev/config/
export default defineConfig({
  plugins: [
    // Todo está escrito con `<script setup>`: el modo «options» de Vue no hace falta.
    vue({ features: { optionsAPI: false } }),
    vueDevTools(),
    plainIcons,
  ],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url)),
    },
  },
  build: {
    // Solo sirve para adelantar descargas en Safari de antes de 2023; sin él funciona igual.
    modulePreload: { polyfill: false },
    rolldownOptions: {
      output: {
        // Sueltos, los iconos y las piezas pequeñas eran decenas de archivos de menos de 1 KB: comprimen mal
        // y se piden uno a uno. Lo que usan varias pantallas va junto; cada una baja menos y en menos viajes.
        codeSplitting: {
          groups: [
            { name: 'icons', test: /@lucide/, minShareCount: 2, priority: 2 },
            {
              name: 'common',
              test: /\/src\/(lib|composables|stores|components)\//,
              minShareCount: 4,
            },
          ],
        },
      },
    },
  },
})
