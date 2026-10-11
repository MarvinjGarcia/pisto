<script setup lang="ts">
import { Upload, Download, ShieldCheck, ArrowRight, Layers } from '@lucide/vue'
import { useWorkspace } from '../workspace'
const workspace = useWorkspace()
</script>
<template>
  <header class="page-head">
    <div>
      <h1>Tu pisto, a salvo</h1>
      <p class="muted">Guarda una copia de tus datos o recupera un respaldo anterior.</p>
    </div>
  </header>
  <span class="backup-scope"
    ><Layers :size="16" aria-hidden="true" />{{ workspace?.name }} ·
    {{ workspace?.base_currency }}</span
  >
  <div class="backup-action-grid">
    <article class="backup-action">
      <span class="backup-icon"><Upload :size="24" aria-hidden="true" /></span>
      <h2>Importar respaldo</h2>
      <p>
        Recupera tus cuentas y movimientos desde Pisto o Money Manager. Primero revisas los datos;
        después se crea un espacio independiente.
      </p>
      <span class="muted small">.pisto.json o .mmbackup · Hasta 8 MB</span>
      <RouterLink class="btn btn-primary" to="/dashboard/backups/import"
        >Elegir respaldo<ArrowRight :size="17" aria-hidden="true"
      /></RouterLink>
    </article>
    <article class="backup-action">
      <span class="backup-icon"><Download :size="24" aria-hidden="true" /></span>
      <h2>Exportar respaldo</h2>
      <p>
        Descarga una copia completa del espacio activo: cuentas, categorías y movimientos, incluidos
        archivados y anulaciones.
      </p>
      <span class="muted small">Archivo .pisto.json · Restaurable en Pisto</span>
      <RouterLink class="btn btn-outline" to="/dashboard/backups/export"
        >Preparar copia<ArrowRight :size="17" aria-hidden="true"
      /></RouterLink>
    </article>
  </div>
  <aside class="backup-privacy">
    <ShieldCheck :size="20" aria-hidden="true" /><span
      ><strong>Tus datos son privados.</strong> Los respaldos no incluyen contraseñas ni usuarios,
      pero contienen información financiera y no están cifrados. Guárdalos en un lugar seguro.</span
    >
  </aside>
</template>
