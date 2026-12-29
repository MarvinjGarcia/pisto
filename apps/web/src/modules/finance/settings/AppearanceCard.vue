<script setup lang="ts">
import { computed, type Component } from 'vue'
import { Ban, CalendarDays, Flag, PartyPopper, Sun, TreePine } from '@lucide/vue'
import { seasons, themes, type AccentColors } from '../../../assets/themes.generated'
import { dayAndMonth, seasonEnds } from '../../../lib/seasons'
import { useThemeStore, type ThemePreference } from '../../../stores/theme'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import ThemePreview from './ThemePreview.vue'

// Tema, modo y temporada, con las mismas opciones y palabras que la app. Se aplica al elegir y se
// guarda en este navegador: no hay nada que confirmar.
const theme = useThemeStore()
const mode = computed(() => (theme.dark ? 'dark' : 'light'))
const modes: readonly { value: ThemePreference; label: string }[] = [
  { value: 'system', label: 'Sistema' },
  { value: 'light', label: 'Claro' },
  { value: 'dark', label: 'Oscuro' },
]

/** Cada tema como se vería al elegirlo: en el modo actual y con la temporada puesta. */
const previews = computed(() =>
  themes.map((option) => ({
    ...option,
    colors: { ...option[mode.value], ...theme.season?.[mode.value] },
  })),
)

const shortNames: Record<string, string> = { patrio: 'Patrio', verano: 'Verano' }
const icons: Record<string, Component> = { patrio: Flag, navidad: TreePine, verano: Sun }
interface SeasonOption {
  value: string
  label: string
  /** El nombre completo, para quien lo escucha. */
  spoken: string
  icon: Component
  colors?: AccentColors
  detail?: string
}
const today = computed(() => {
  if (theme.seasonPreference !== 'auto') return 'Cada una en su fecha'
  const season = theme.seasonToday
  return season
    ? `Hoy: ${season.name}, hasta el ${dayAndMonth(seasonEnds(season, theme.today))}`
    : 'Hoy no toca ninguna'
})
const seasonOptions = computed<SeasonOption[]>(() => [
  {
    value: 'auto',
    label: 'Automática',
    spoken: 'Temporada automática',
    icon: CalendarDays,
    colors: theme.seasonToday?.[mode.value],
    detail: today.value,
  },
  ...seasons.map((season) => ({
    value: season.id,
    label: shortNames[season.id] ?? season.name,
    spoken: `Temporada ${season.name}`,
    icon: icons[season.id] ?? PartyPopper,
    colors: season[mode.value],
  })),
  { value: 'none', label: 'Ninguna', spoken: 'Sin temporada', icon: Ban },
])
const note = computed(() => {
  if (theme.seasonPreference === 'auto') return ''
  return theme.season
    ? 'Se queda puesta todo el año.'
    : 'No se pondrá ninguna, ni siquiera en su fecha.'
})
</script>

<template>
  <section class="list-group appearance" aria-labelledby="appearance-title">
    <h2 id="appearance-title">Apariencia</h2>
    <div class="card look-card">
      <fieldset class="look">
        <legend>Tema</legend>
        <div class="theme-options">
          <label
            v-for="option in previews"
            :key="option.id"
            class="theme-option"
            :class="{ 'is-selected': theme.palette === option.id }"
          >
            <input
              v-model="theme.palette"
              type="radio"
              class="visually-hidden"
              name="palette"
              :value="option.id"
              :aria-label="`Tema ${option.name}`"
              :aria-describedby="`theme-${option.id}`"
            />
            <ThemePreview :colors="option.colors" />
            <span class="look-name">{{ option.name }}</span>
            <span :id="`theme-${option.id}`" class="visually-hidden">{{ option.description }}</span>
          </label>
        </div>
        <SegmentedControl v-model="theme.preference" name="mode" label="Modo" :options="modes" />
      </fieldset>

      <fieldset class="look">
        <legend>Temporada</legend>
        <div class="season-options">
          <label
            v-for="option in seasonOptions"
            :key="option.value"
            class="season-option"
            :class="{ 'is-selected': theme.seasonPreference === option.value }"
          >
            <input
              v-model="theme.seasonPreference"
              type="radio"
              class="visually-hidden"
              name="season"
              :value="option.value"
              :aria-label="option.spoken"
              :aria-describedby="option.detail ? 'season-today' : undefined"
            />
            <span
              class="season-mark"
              :style="{ background: option.colors?.action, color: option.colors?.onAction }"
              aria-hidden="true"
            >
              <component :is="option.icon" :size="18" />
            </span>
            <span class="season-text">
              <span class="look-name">{{ option.label }}</span>
              <span v-if="option.detail" id="season-today" class="muted small">{{
                option.detail
              }}</span>
            </span>
          </label>
        </div>
        <p class="muted small" role="status">{{ note }}</p>
      </fieldset>
    </div>
  </section>
</template>

<style scoped>
.look-card {
  display: grid;
  gap: 1.5rem;
}
.look {
  display: grid;
  gap: 0.75rem;
  min-width: 0;
  margin: 0;
  padding: 0;
  border: 0;
}
.look legend {
  margin-bottom: 0.6rem;
  padding: 0;
  font-weight: 700;
}
.look > p:empty {
  display: none;
}
.theme-options {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 0.6rem;
}
.theme-option {
  display: grid;
  gap: 0.4rem;
  text-align: center;
  cursor: pointer;
}
.theme-option :deep(.theme-preview) {
  outline: 2px solid transparent;
  outline-offset: 3px;
  transition: outline-color var(--motion-standard) var(--ease-standard);
}
.theme-option:hover :deep(.theme-preview) {
  outline-color: var(--color-input-border);
}
.theme-option.is-selected :deep(.theme-preview) {
  outline-color: var(--color-text);
}
.look-name {
  font-weight: 600;
}
.is-selected .look-name {
  font-weight: 800;
}
.season-options {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.5rem;
}
.season-option {
  display: flex;
  align-items: center;
  gap: 0.65rem;
  min-height: 56px;
  padding: 0.6rem;
  border-radius: 16px;
  box-shadow: inset 0 0 0 1px var(--color-border);
  cursor: pointer;
  transition: box-shadow var(--motion-standard) var(--ease-standard);
}
.season-option:first-child {
  grid-column: 1 / -1;
}
.season-option:hover {
  box-shadow: inset 0 0 0 1px var(--color-input-border);
}
.season-option.is-selected {
  box-shadow: inset 0 0 0 2px var(--color-text);
}
.season-mark {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 36px;
  height: 36px;
  border-radius: 11px;
  background: var(--color-surface-muted);
  color: var(--color-text);
}
.season-text {
  display: grid;
  min-width: 0;
}
.theme-option:has(input:focus-visible),
.season-option:has(input:focus-visible) {
  outline: 3px solid var(--color-text);
  outline-offset: 4px;
  border-radius: 20px;
}
@media (max-width: 359px) {
  .season-options {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>
