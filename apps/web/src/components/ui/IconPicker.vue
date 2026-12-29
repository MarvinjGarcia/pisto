<script setup lang="ts">
import { computed, ref } from 'vue'
import { Search } from '@lucide/vue'
import { categoryIconCatalog, categoryIconGroups } from '../../lib/categoryIcons'
import { foldText } from '../../lib/search'

// El catálogo de iconos, por grupos y con búsqueda. Lo comparten la cuenta y la categoría.
const props = defineProps<{
  /** Para distinguir sus controles de los de otra hoja: «account-icon». */
  name: string
  label: string
  color: string
  placeholder: string
  disabled?: boolean
}>()
const emit = defineEmits<{ pick: [id: string] }>()
const model = defineModel<string>({ required: true })

const search = ref('')
const matches = computed(() => {
  const query = foldText(search.value.trim())
  return categoryIconCatalog.filter(
    (item) => !query || foldText(`${item.label} ${item.group} ${item.keywords}`).includes(query),
  )
})
const sections = computed(() =>
  search.value.trim()
    ? [{ title: '', icons: matches.value }]
    : categoryIconGroups.map((group) => ({
        title: group,
        icons: categoryIconCatalog.filter((item) => item.group === group),
      })),
)
</script>

<template>
  <div class="field" :style="{ '--dot': props.color }">
    <div class="search-field">
      <Search :size="18" aria-hidden="true" />
      <label class="visually-hidden" :for="`${name}-search`">Buscar un icono</label>
      <input
        :id="`${name}-search`"
        v-model="search"
        type="search"
        :placeholder="placeholder"
        autocomplete="off"
        :disabled="disabled"
        @keydown.enter.prevent
      />
    </div>
    <fieldset class="icon-picker" :disabled="disabled">
      <legend class="visually-hidden">{{ label }}</legend>
      <p v-if="!matches.length" class="muted small" role="status">
        No hay iconos para «{{ search.trim() }}».
      </p>
      <template v-for="section in sections" :key="section.title">
        <h3 v-if="section.title && section.icons.length" class="icon-group">{{ section.title }}</h3>
        <div class="icon-grid">
          <label
            v-for="item in section.icons"
            :key="item.id"
            class="icon-option"
            :class="{ 'is-selected': model === item.id }"
            :title="item.label"
          >
            <input
              v-model="model"
              type="radio"
              class="visually-hidden"
              :name="name"
              :value="item.id"
              :aria-label="item.label"
              @change="emit('pick', item.id)"
            />
            <component :is="item.component" :size="22" aria-hidden="true" />
          </label>
        </div>
      </template>
    </fieldset>
  </div>
</template>
