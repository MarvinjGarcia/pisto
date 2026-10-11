<script setup lang="ts">
import { Archive, Upload, Download } from '@lucide/vue'
</script>
<template>
  <section class="page backups-page">
    <nav class="backup-navigation" aria-label="Respaldos">
      <RouterLink to="/dashboard/backups"
        ><Archive :size="16" aria-hidden="true" />Respaldos</RouterLink
      >
      <RouterLink to="/dashboard/backups/import"
        ><Upload :size="16" aria-hidden="true" />Importar</RouterLink
      >
      <RouterLink to="/dashboard/backups/export"
        ><Download :size="16" aria-hidden="true" />Exportar</RouterLink
      >
    </nav>
    <RouterView />
  </section>
</template>

<style>
.backups-page {
  max-width: 960px;
  margin-inline: auto;
}
.backup-navigation {
  display: flex;
  gap: 0.25rem;
  padding: 0.3rem;
  border: 1px solid var(--color-border);
  background: var(--color-surface);
  border-radius: var(--radius-md);
  width: fit-content;
  margin-bottom: 1.75rem;
}
.backup-navigation a {
  display: flex;
  align-items: center;
  gap: 0.45rem;
  padding: 0.6rem 0.85rem;
  font-size: 0.875rem;
  font-weight: 600;
  text-decoration: none;
  color: var(--color-muted);
  border-radius: var(--radius-sm);
}
.backup-navigation a:hover {
  background: var(--color-surface-muted);
  color: var(--color-text);
}
.backup-navigation .router-link-exact-active {
  background: var(--color-active);
  color: var(--color-accent);
}
.backup-action-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 1rem;
  margin-block: 1.5rem;
}
.backup-action {
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 1rem;
  padding: 1.5rem;
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  background: var(--color-surface);
}
.backup-action h2 {
  font-size: 1.15rem;
  margin: 0;
}
.backup-action p {
  color: var(--color-muted);
  line-height: 1.6;
  margin: 0;
}
.backup-action .btn {
  margin-top: auto;
}
.backup-icon {
  display: grid;
  place-items: center;
  width: 48px;
  height: 48px;
  border-radius: var(--radius-md);
  color: var(--color-accent);
  background: var(--color-active);
}
.backup-privacy {
  display: flex;
  align-items: flex-start;
  gap: 0.75rem;
  padding: 1rem 1.25rem;
  border-radius: var(--radius-md);
  background: var(--color-surface-muted);
  color: var(--color-muted);
  font-size: 0.875rem;
  line-height: 1.6;
}
.backup-privacy svg {
  flex-shrink: 0;
  margin-top: 0.2rem;
}
.backup-export-panel {
  max-width: 680px;
  display: grid;
  gap: 1.25rem;
  padding: 1.5rem;
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  background: var(--color-surface);
}
.backup-export-panel p {
  margin: 0;
  line-height: 1.6;
  color: var(--color-muted);
}
.backup-scope {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.5rem 0.75rem;
  background: var(--color-surface-muted);
  border-radius: var(--radius-sm);
  font-size: 0.875rem;
}
@media (max-width: 599px) {
  .backup-action-grid {
    grid-template-columns: 1fr;
  }
  .backup-action,
  .backup-export-panel {
    padding: 1.25rem;
  }
  .backup-navigation {
    width: 100%;
  }
  .backup-navigation a {
    flex: 1;
    justify-content: center;
    padding-inline: 0.4rem;
  }
}
</style>
